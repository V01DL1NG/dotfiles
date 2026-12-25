#!/usr/bin/env bash
# Tests for scripts/apply-rulesets.sh. gh is a stand-in: nothing is sent to GitHub.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/apply-rulesets.sh"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
eq() { # <name> <got> <wanted>
  if [ "$2" = "$3" ]; then echo "  ✓ $1"; PASS=$((PASS + 1))
  else echo "  ✗ $1: got '$2', wanted '$3'"; FAIL=$((FAIL + 1)); fi
}
mkdir "$TMP/bin"
# records each call; a call that reads a body (--input -) also keeps the body;
# a read of the rulesets answers with $EXISTING_ID (empty: none exists)
cat > "$TMP/bin/gh" <<'STUB'
#!/bin/sh
echo "$*" >> "$LOG"
case "$*" in
  *"--input -"*) n=$(wc -l < "$LOG" | tr -d ' '); cat > "$LOG.body.$n" ;;
  "api repos/o/n/rulesets --jq"*) [ -z "$EXISTING_ID" ] || echo "$EXISTING_ID" ;;
esac
exit 0
STUB
chmod +x "$TMP/bin/gh"
run() { : > "$TMP/log"; rm -f "$TMP"/log.body.*
  OUT="$(env LOG="$TMP/log" EXISTING_ID="${EXISTING_ID:-}" PATH="$TMP/bin:$PATH" bash "$SCRIPT" "$@" 2>&1)"; RC=$?; }
calls() { grep -c -- "$1" "$TMP/log"; }

echo "── dry run"
run --dry-run --repo o/n
eq "sends nothing" "$(wc -c < "$TMP/log" | tr -d ' ')" 0
eq "prints the ruleset, the settings and the Actions rules" "$(grep -c -E '"protect-main"|"allow_squash_merge"|default_workflow_permissions' <<<"$OUT")" 3

echo "── apply"
EXISTING_ID= run --repo o/n
eq "creates the ruleset when there is none" "$(calls 'api -X POST repos/o/n/rulesets')$(calls 'api -X PUT repos/o/n/rulesets/')" 10
eq "then sets the repository" "$(calls 'api -X PATCH repos/o/n --input -')" 1
eq "then locks down Actions: token, allowed actions, outside contributors" \
  "$(calls 'api -X PUT repos/o/n/actions/permissions/workflow')$(calls 'api -X PUT repos/o/n/actions/permissions --input -')$(calls 'selected-actions')$(calls 'fork-pr-contributor-approval')" 1111
EXISTING_ID=42 run --repo o/n
eq "replaces the ruleset it finds, not a second one" "$(calls 'api -X PUT repos/o/n/rulesets/42')$(calls 'api -X POST')" 10

echo "── what is sent"
RS="$TMP/ruleset.json"; grep -l 'protect-main' "$TMP"/log.body.* 2>/dev/null | head -1 | xargs -I{} cp {} "$RS"
eq "the ruleset is valid JSON" "$(python3 -c 'import json,sys; json.load(open(sys.argv[1])); print("ok")' "$RS" 2>&1)" ok
py() { python3 -c "import json,sys; d=json.load(open('$RS')); $1"; }
eq "nobody can bypass it" "$(py 'print(len(d["bypass_actors"]))')" 0
eq "it is active on the default branch" "$(py 'print(d["enforcement"], d["conditions"]["ref_name"]["include"][0])')" "active ~DEFAULT_BRANCH"
eq "no delete, no force-push, linear history" "$(py 'print(",".join(sorted(r["type"] for r in d["rules"] if r["type"] in ("deletion","non_fast_forward","required_linear_history"))))')" "deletion,non_fast_forward,required_linear_history"
eq "a pull request, squash only" "$(py 'p=[r for r in d["rules"] if r["type"]=="pull_request"][0]["parameters"]; print(p["allowed_merge_methods"], p["required_approving_review_count"])')" "['squash'] 0"
eq "the test check must pass" "$(py 'c=[r for r in d["rules"] if r["type"]=="required_status_checks"][0]["parameters"]["required_status_checks"]; print(c[0]["context"])')" test

echo "── mistakes"
run --nonsense;      eq "an unknown option is refused" "$RC" 1
run --repo;          eq "--repo without a name is refused" "$RC" 1

echo ""
echo "  passed: $PASS  failed: $FAIL"
[ "$FAIL" -eq 0 ]
