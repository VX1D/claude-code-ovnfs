#!/usr/bin/env bash
set -uo pipefail
source "$(dirname "$0")/lib.sh"

in=$(cat)
session=$(jq -r '.session_id // empty' <<<"$in")
cwd=$(jq -r '.cwd // empty' <<<"$in")
[[ -n $session && -n $cwd ]] || exit 0
owned=$(session_checkouts "$session" --no-diff) || exit 1
while IFS=$'\t' read -r name id touched path purge; do
  [[ -n $id && -z $purge && "$cwd/" != "$path/"* ]] || continue
  remove_checkout "$name" "$id" "$touched" || echo "ovnfs: kept $name for review" >&2
done <<< "$owned"
