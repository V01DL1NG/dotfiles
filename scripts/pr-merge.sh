#!/usr/bin/env bash
# pr-merge.sh — merge a pull request only when it is safe to.
#
# Usage: scripts/pr-merge.sh <number> [--wait] [--yes]
#   --wait   wait for the checks to finish instead of refusing while they run
#   --yes    skip the plain "merge?" question (never the one for the files below)
#
# It refuses unless the pull request is open, not a draft, free of conflicts, and every
# check has passed. It merges exactly the commit you were shown (--match-head-commit), so
# a push that lands in between is not merged unseen. A pull request that touches the files
# that decide what is protected (.github/, .githooks/, the safety scripts and tests) makes
# you type its number first: read it with  gh pr diff <number>.
# Bash 3.2 is enough; python3 reads the answer of gh.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/public-safe.sh
. "$ROOT/scripts/lib/public-safe.sh"
die() { echo "pr-merge: $1" >&2; exit 1; }

n="" wait=0 yes=0
for arg in "$@"; do
  case "$arg" in
    --wait) wait=1 ;;
    --yes)  yes=1 ;;
    -h|--help) sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    ''|*[!0-9]*) die "unknown argument: $arg (usage: pr-merge.sh <number> [--wait] [--yes])" ;;
    *) [ -z "$n" ] || die "one pull request at a time"; n="$arg" ;;
  esac
done
[ -n "$n" ] || die "which pull request? usage: pr-merge.sh <number> [--wait] [--yes]"
command -v gh >/dev/null 2>&1 || die "gh is needed (brew install gh, then gh auth login)"

FIELDS=number,title,state,isDraft,headRefOid,mergeable,additions,deletions,files,statusCheckRollup
read_pr() { gh pr view "$n" --json "$FIELDS"; }
# prints one line per fact: state=… draft=… sha=… mergeable=… title=… +=… -=…, file=<path>…,
# checks=<passed>/<total>, running=<count>, failed=<names>
facts() {
  python3 -I -c '
import json, sys
d = json.load(sys.stdin)
checks = d.get("statusCheckRollup") or []
done = [c for c in checks if c.get("status", "COMPLETED") == "COMPLETED"]
ok = [c for c in done if (c.get("conclusion") or "").upper() in ("SUCCESS", "NEUTRAL", "SKIPPED")]
bad = [c.get("name", "?") for c in done if c not in ok]
print("state=%s" % d["state"])
print("draft=%s" % str(d["isDraft"]).lower())
print("sha=%s" % d["headRefOid"])
print("mergeable=%s" % d["mergeable"])
print("title=%s" % d["title"].replace("\n", " "))
print("adds=%s" % d["additions"])
print("dels=%s" % d["deletions"])
print("checks=%d/%d" % (len(ok), len(checks)))
print("running=%d" % (len(checks) - len(done)))
print("failed=%s" % ",".join(bad))
for f in d.get("files") or []:
    print("file=%s" % f["path"])
'
}
get() { grep "^$1=" <<<"$F" | head -n 1 | cut -d= -f2-; }

F="$(read_pr | facts)" || die "could not read pull request #$n"
if [ "$wait" -eq 1 ] && [ "$(get running)" != 0 ]; then
  echo "Waiting for the checks of #$n …"
  gh pr checks "$n" --watch >/dev/null 2>&1 || true
  F="$(read_pr | facts)" || die "could not read pull request #$n"
fi

title="$(get title)"; sha="$(get sha)"
files="$(grep '^file=' <<<"$F" | cut -d= -f2-)"
nfiles="$(grep -c . <<<"$files" || true)"
echo "#$n  $title"
echo "    $nfiles files, +$(get adds) −$(get dels), commit ${sha:0:7}, checks passed: $(get checks)"

[ "$(get state)" = OPEN ]            || die "#$n is $(get state), not open."
[ "$(get draft)" = false ]           || die "#$n is a draft."
[ "$(get mergeable)" = MERGEABLE ]   || die "#$n is $(get mergeable | tr 'A-Z' 'a-z'): resolve that first."
[ "$(get running)" = 0 ]             || die "checks are still running. Try again, or use --wait."
[ -z "$(get failed)" ]               || die "checks failed: $(get failed)."
[ "$(get checks | cut -d/ -f2)" -gt 0 ] || die "no checks have run on #$n. Nothing proves it is safe."

guarded="$(grep -E "$PS_GUARD_FILES_RE" <<<"$files" || true)"
if [ -n "$guarded" ]; then
  echo ""
  echo "This pull request changes files that decide what the repository protects:"
  sed 's/^/    /' <<<"$guarded"
  echo "Read the change first:  gh pr diff $n"
  printf 'Type the number %s to merge it anyway: ' "$n"
  typed=""; read -r typed || true
  [ "$typed" = "$n" ] || die "not merged."
elif [ "$yes" -eq 0 ]; then
  printf 'Merge #%s (squash) into the default branch? [y/N] ' "$n"
  answer=""; read -r answer || true
  case "$answer" in y|Y|yes) ;; *) die "not merged." ;; esac
fi

gh pr merge "$n" --squash --match-head-commit "$sha"
echo "Merged #$n."
