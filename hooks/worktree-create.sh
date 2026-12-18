#!/usr/bin/env bash
# WorktreeCreate: an ovnfs checkout instead of `git worktree add`.
# stdin: {"session_id", "cwd", "name"}; stdout: the checkout path, nothing else.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

err="$(mktemp)"
trap 'rm -f "$err"' EXIT

in="$(cat)"
cwd="$(jq -r '.cwd // empty' <<<"$in")"
name="$(jq -r '.name // empty' <<<"$in")"
session="$(jq -er '.session_id | select(length > 0)' <<<"$in")"
[ -n "$cwd" ] || { echo "ovnfs: no cwd" >&2; exit 1; }
src="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null || echo "$cwd")"
slug="$(printf 'cc-%s' "${name:-wt}" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9._-' '-' | tr -s '-' | cut -c1-58)"
slug="${slug%-}"

mount=$(ovnfs_mount)
args=("$src")
if [[ $src == "$mount/"* ]]; then
  parent=${src#"$mount"/}
  parent=${parent%%/*}
  case "${OVNFS_CLAUDE_NESTED:-independent}" in
    independent) args=(--base "$parent") ;;
    inherited) args=("$mount/$parent") ;;
    clean) args=("$mount/$parent" --rev HEAD) ;;
    *) echo "ovnfs: OVNFS_CLAUDE_NESTED must be independent, inherited or clean" >&2; exit 1 ;;
  esac
fi

try="$slug"
for _ in 1 2 3 4 5; do
  if PI_SESSION_ID="$session" "$OVNFS" --color never new "${args[@]}" --name="$try" 2>"$err"; then
    [[ ! -s $err ]] || cat "$err" >&2
    exit 0
  fi
  grep -q '^exists' "$err" || { cat "$err" >&2; exit 1; }
  try="$slug-$(head -c3 /dev/urandom | od -An -tx1 | tr -d ' \n')"
done
echo "ovnfs: no free name for $slug" >&2
exit 1
