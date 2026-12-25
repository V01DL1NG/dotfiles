#!/usr/bin/env bash
# ssh-export.sh — export chosen SSH keys into one passphrase-encrypted archive
#
# Run by hand only; no installer calls it. Nothing is sent over the network.
# Keys are never copied unencrypted: tar pipes straight into gpg.
set -euo pipefail
umask 077
# an exported CDPATH would make cd print or pick other folders
unset CDPATH

SSH_DIR="$HOME/.ssh"

usage() {
  cat <<'TXT'
Usage: ssh-export.sh -o OUTPUT KEY...

  -o OUTPUT   encrypted archive to create. It must not exist yet and must be
              outside any Git repository.
  KEY         a key file path, or a file name in ~/.ssh. KEY.pub is added when
              it exists, unless it is a symlink. Naming a .pub file exports
              only that file.

Use "--" before a key whose name starts with "-".

Decrypt into a new, empty folder:
  gpg -d OUTPUT | tar -xf - -C FOLDER
TXT
}

die()       { echo "ssh-export: $*" >&2; exit 1; }
bad_usage() { echo "ssh-export: $*" >&2; usage >&2; exit 2; }

list_keys() {
  local pub base found=false
  for pub in "$SSH_DIR"/*.pub; do
    base="${pub%.pub}"
    [ -f "$base" ] || continue
    if ! $found; then echo "Keys in $SSH_DIR:"; found=true; fi
    echo "  $(basename -- "$base")"
  done
}

# ── Arguments ─────────────────────────────────────────────────────────────────
if [ $# -eq 0 ]; then
  usage
  list_keys
  exit 2
fi

out=""
requested=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -o)        [ $# -ge 2 ] || bad_usage "-o needs a file name"; out="$2"; shift 2 ;;
    --)        shift; while [ $# -gt 0 ]; do requested+=("$1"); shift; done ;;
    -*)        bad_usage "unknown option: $1" ;;
    *)         requested+=("$1"); shift ;;
  esac
done
[ -n "$out" ] || bad_usage "no output file; use -o OUTPUT"
[ ${#requested[@]} -gt 0 ] || bad_usage "no key named"

command -v gpg >/dev/null 2>&1 || die "gpg not found — install it with: brew install gnupg"

# ── Keys: everything is checked before anything is created ────────────────────
dirs=()
names=()

add_file() {
  local path="$1" dir name lower i
  [ ! -L "$path" ] || die "$path is a symlink; name the real file"
  [ -f "$path" ]   || die "$path is not a regular file"
  [ -r "$path" ]   || die "$path cannot be read"
  dir="$(cd -P -- "$(dirname -- "$path")" && pwd)"
  name="$(basename -- "$path")"
  lower="$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"
  i=0
  while [ "$i" -lt "${#names[@]}" ]; do
    # macOS disks ignore case by default, so unpacking would keep only one
    if [ "$(printf '%s' "${names[$i]}" | tr '[:upper:]' '[:lower:]')" = "$lower" ]; then
      [ "${dirs[$i]}/${names[$i]}" = "$dir/$name" ] && return 0   # named twice
      die "two different files are named $name (ignoring case); export them separately"
    fi
    i=$((i + 1))
  done
  dirs+=("$dir")
  names+=("$name")
}

for key in "${requested[@]}"; do
  path="$key"
  case "$key" in
    */*) ;;
    *) if [ ! -e "$key" ] && [ ! -L "$key" ]; then path="$SSH_DIR/$key"; fi ;;
  esac
  if [ ! -e "$path" ] && [ ! -L "$path" ]; then die "no such key: $key"; fi
  add_file "$path"
  case "$path" in
    *.pub) ;;
    *) if [ -L "$path.pub" ]; then
         echo "ssh-export: skipped $path.pub: it is a symlink" >&2
       elif [ -e "$path.pub" ]; then
         add_file "$path.pub"
       fi ;;
  esac
done

# ── Output ────────────────────────────────────────────────────────────────────
case "$out" in */) die "output must be a file name, not a folder: $out" ;; esac
if [ -e "$out" ] || [ -L "$out" ]; then die "$out already exists; it will not be overwritten"; fi
out_parent="$(dirname -- "$out")"
[ -d "$out_parent" ] || die "folder does not exist: $out_parent"
out_dir="$(cd -P -- "$out_parent" && pwd)"
out="${out_dir%/}/$(basename -- "$out")"

dir="$out_dir"
while :; do
  if [ -e "${dir%/}/.git" ] || [ -L "${dir%/}/.git" ]; then
    die "$out is inside the Git repository at $dir; choose a folder outside it"
  fi
  [ "$dir" = "/" ] && break
  dir="$(dirname -- "$dir")"
done

# ── Export ────────────────────────────────────────────────────────────────────
tar_args=()
echo "Exporting:"
i=0
while [ "$i" -lt "${#names[@]}" ]; do
  echo "  ${dirs[$i]}/${names[$i]}"
  tar_args+=(-C "${dirs[$i]}" "./${names[$i]}")
  i=$((i + 1))
done

# gpg's passphrase prompt needs to know which terminal to use
if [ -t 0 ]; then GPG_TTY="$(tty)"; export GPG_TTY; fi

# Write under a hidden partial name, so the real name only ever holds a
# complete archive, even if the run is killed
partial="$(mktemp "$out_dir/.$(basename -- "$out").partial.XXXXXX")" \
  || die "cannot create a file in $out_dir"
trap 'rm -f -- "$partial"' EXIT
trap 'exit 130' INT TERM HUP

if ! COPYFILE_DISABLE=1 tar -cf - "${tar_args[@]}" \
  | gpg --symmetric --cipher-algo AES256 --no-symkey-cache --output - >| "$partial"; then
  die "export failed; no archive was kept"
fi

# mv -n never overwrites a file, but it moves into a folder, or a link to one,
# that took the name meanwhile. So check the result, and then keep nothing.
mv -n -- "$partial" "$out" 2>/dev/null || true
if [ -e "$partial" ] || [ -L "$out" ] || [ ! -f "$out" ]; then
  rm -f -- "$out/$(basename -- "$partial")"
  die "could not create $out (did something else take the name?); no archive was kept"
fi

echo ""
echo "Created $out"
echo "Decrypt into a new, empty folder:"
printf '  gpg -d %q | tar -xf - -C FOLDER\n' "$out"
