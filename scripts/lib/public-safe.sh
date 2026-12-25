#!/usr/bin/env bash
# public-safe.sh — the rules that keep this repository free of secrets and personal data,
# and keep one person its author. Sourced by tests/test-public-safe.sh and by .githooks/.
# The rules are patterns, so no personal detail is written here.
# Bash 3.2 is enough.

# The only author. GitHub's noreply address carries a number, never a real address.
PS_AUTHOR_NAME="V01DL1NG"
PS_NOREPLY_RE='^[0-9]+\+V01DL1NG@users\.noreply\.github\.com$'

# Files that must never be tracked: keys, tokens, logins, this machine's own settings
PS_SENSITIVE_PATH_RE='(^|/)(\.env(\..*)?|.*\.(pem|p12|pfx|key|keychain|keychain-db|kdbx|ovpn|gpg|asc)|id_(rsa|dsa|ecdsa|ed25519)(\.pub)?|credentials(\.json)?(\..*)?|.*_token\.json|\.netrc|\.npmrc|\.pypirc|known_hosts|authorized_keys|ssh_config|gitconfig|statusline-config\.json|AGENTS\.md|CLAUDE\.md)$|^(\.claude|\.harness|\.superpowers|\.secrets|snapshots)/|^dock/(personal|work)\.txt$'

# Text that must not appear in a tracked file
PS_PRIVATE_KEY_RE='-----BEGIN [A-Z ]*PRIVATE KEY-----|ssh-(rsa|ed25519|ecdsa)[a-z0-9-]* AAAA[0-9A-Za-z+/]{20,}'
PS_SECRET_ASSIGN_RE='(api[_-]?key|secret|passw(or)?d|token)[[:space:]]*[=:][[:space:]]*["'"'"'][A-Za-z0-9/+_=.-]{16,}["'"'"']'

# Addresses that are fine to show: documentation examples and GitHub itself
PS_EMAIL_RE='[A-Za-z0-9._%+-]+@[A-Za-z0-9][A-Za-z0-9.-]*\.[a-z]{2,}'
PS_EMAIL_OK_RE='@(example\.(com|org|invalid)|company\.com|personal\.com|github\.com|users\.noreply\.github\.com)$'

# Home folders: only made-up names
PS_HOME_RE='/(Users|home)/[A-Za-z0-9_][A-Za-z0-9._-]*'
PS_HOME_OK_RE='^/(Users|home)/(me|you|user|username|demo|example|runner|test|someone|name|calls|ignore)$'

# IPv4: loopback and the documentation example only
PS_IP_RE='[0-9]{1,3}(\.[0-9]{1,3}){3}'   # no \b: git grep -E on macOS does not know it
PS_IP_OK_RE='^(127\.0\.0\.1|0\.0\.0\.0|255\.255\.255\.[0-9]+|192\.168\.1\.100)$'

# The only place this repository may be pushed to (https or ssh)
PS_REMOTE_RE='^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)V01DL1NG/dotfiles(\.git)?$'

# Files that decide what is protected: a change to them gets read before it is merged
PS_GUARD_FILES_RE='^(\.github/|\.githooks/|scripts/(lib/public-safe|apply-rulesets|install-git-hooks|pr-merge)\.sh$|tests/test-(public-safe|workflows|git-hooks|apply-rulesets|pr-merge)\.sh$|\.gitignore$)'

# Words to keep out of the repository that only you know: one per line in a file outside
# it. Put your family name, your machine's account name, your own address' local part.
PS_DENYLIST="${DOTFILES_PUBLIC_DENYLIST:-$HOME/.config/dotfiles/public-denylist}"

# ps_staged_paths_ok: the staged file names (stdin or git index) against the sensitive list
ps_bad_paths() { # <file list on stdin>: prints the ones that must not be tracked
  grep -E "$PS_SENSITIVE_PATH_RE" || true
}

# ps_author_ok: the identity git would commit with
ps_author_ok() { # prints the problem, if any
  local ident name email
  ident="$(git var GIT_AUTHOR_IDENT 2>/dev/null)" || { echo "no author identity is set"; return 1; }
  name="${ident%% <*}"; email="${ident#*<}"; email="${email%%>*}"
  [ "$name" = "$PS_AUTHOR_NAME" ] || { echo "the author name is '$name', not $PS_AUTHOR_NAME"; return 1; }
  grep -Eq "$PS_NOREPLY_RE" <<<"$email" || { echo "the author address is not the GitHub noreply address"; return 1; }
  return 0
}
