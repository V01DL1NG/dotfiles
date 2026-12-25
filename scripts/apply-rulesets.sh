#!/usr/bin/env bash
# apply-rulesets.sh — set this repository's rules on GitHub, the same way every time.
#
# Usage:
#   scripts/apply-rulesets.sh --dry-run [--repo owner/name]   print what would be sent
#   scripts/apply-rulesets.sh [--repo owner/name]             apply (needs gh, signed in as the owner)
#
# What it sets:
#   ruleset "protect-main" on the default branch (active, nobody bypasses it):
#     no deleting the branch, no force-push, a straight history,
#     changes only through a pull request (squash merge, no approval needed: one author),
#     and the "test" check (.github/workflows/test.yml) must pass
#   repository: squash merges only, merged branches deleted,
#     secret scanning and push protection on (free on a public repository)
#   Actions: the default token is read-only, workflows cannot approve pull requests,
#     only GitHub's own actions may run, and a workflow from any outside contributor's
#     pull request waits for your approval
#
# It only changes what it names, and can be run again: an existing "protect-main" is
# replaced, not duplicated. Rulesets on a private repository need a paid plan.
# Bash 3.2 is enough.
set -euo pipefail

RULESET_NAME="protect-main"
CHECK_NAME="test"
repo="" dry=0

die() { echo "apply-rulesets: $1" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry=1; shift ;;
    --repo)    [ $# -ge 2 ] || die "--repo needs owner/name"; repo="$2"; shift 2 ;;
    -h|--help) sed -n '2,20p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)         die "unknown option: $1" ;;
  esac
done

ruleset_json() {
  cat <<JSON
{
  "name": "$RULESET_NAME",
  "target": "branch",
  "enforcement": "active",
  "bypass_actors": [],
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "required_linear_history" },
    { "type": "pull_request", "parameters": {
        "required_approving_review_count": 0,
        "dismiss_stale_reviews_on_push": false,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false,
        "allowed_merge_methods": ["squash"] } },
    { "type": "required_status_checks", "parameters": {
        "strict_required_status_checks_policy": false,
        "required_status_checks": [ { "context": "$CHECK_NAME" } ] } }
  ]
}
JSON
}

repo_json() {
  cat <<'JSON'
{
  "allow_squash_merge": true,
  "allow_merge_commit": false,
  "allow_rebase_merge": false,
  "delete_branch_on_merge": true,
  "squash_merge_commit_title": "PR_TITLE",
  "squash_merge_commit_message": "PR_BODY",
  "security_and_analysis": {
    "secret_scanning": { "status": "enabled" },
    "secret_scanning_push_protection": { "status": "enabled" }
  }
}
JSON
}

actions_workflow_json='{"default_workflow_permissions":"read","can_approve_pull_request_reviews":false}'
actions_allowed_json='{"enabled":true,"allowed_actions":"selected"}'
actions_selected_json='{"github_owned_allowed":true,"verified_allowed":false,"patterns_allowed":[]}'
actions_fork_json='{"approval_policy":"all_external_contributors"}'

if [ "$dry" -eq 1 ]; then
  echo "repository: ${repo:-<the current one>}"
  echo "--- ruleset (created, or replaced when one named $RULESET_NAME exists)"
  ruleset_json
  echo "--- repository settings"
  repo_json
  echo "--- Actions settings"
  printf '%s\n' "$actions_workflow_json" "$actions_allowed_json" "$actions_selected_json" "$actions_fork_json"
  echo "(dry run: nothing was sent)"
  exit 0
fi

command -v gh >/dev/null 2>&1 || die "gh is needed (brew install gh, then gh auth login)"
[ -n "$repo" ] || repo="$(gh repo view --json nameWithOwner --jq .nameWithOwner)" || die "could not tell which repository this is; use --repo owner/name"

echo "Repository: $repo"
id="$(gh api "repos/$repo/rulesets" --jq ".[] | select(.name==\"$RULESET_NAME\") | .id" 2>/dev/null | head -n 1)" \
  || die "could not read the rulesets (a private repository needs a paid plan; a public one does not)"

if [ -n "$id" ]; then
  ruleset_json | gh api -X PUT "repos/$repo/rulesets/$id" --input - >/dev/null
  echo "Ruleset $RULESET_NAME replaced (id $id)."
else
  ruleset_json | gh api -X POST "repos/$repo/rulesets" --input - >/dev/null
  echo "Ruleset $RULESET_NAME created."
fi

repo_json | gh api -X PATCH "repos/$repo" --input - >/dev/null
echo "Repository settings applied."

printf '%s' "$actions_workflow_json" | gh api -X PUT "repos/$repo/actions/permissions/workflow" --input - >/dev/null
printf '%s' "$actions_allowed_json"  | gh api -X PUT "repos/$repo/actions/permissions" --input - >/dev/null
printf '%s' "$actions_selected_json" | gh api -X PUT "repos/$repo/actions/permissions/selected-actions" --input - >/dev/null
echo "Actions: read-only token, GitHub's own actions only."
# newer than the rest: if GitHub refuses it, say where to switch it on by hand
if printf '%s' "$actions_fork_json" | gh api -X PUT "repos/$repo/actions/permissions/fork-pr-contributor-approval" --input - >/dev/null 2>&1; then
  echo "Actions: workflows from outside contributors wait for your approval."
else
  echo "Not set by the API. Switch it on by hand: Settings > Actions > General >"
  echo "  Fork pull request workflows > Require approval for all external contributors."
fi
echo "Check it: gh api repos/$repo/rulesets --jq '.[].name'"
