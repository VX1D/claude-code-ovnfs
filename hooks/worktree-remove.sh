#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/lib.sh"

in=$(cat)
path=$(jq -er '.worktree_path | select(length > 0)' <<<"$in")
session=$(jq -er '.session_id | select(length > 0)' <<<"$in")
owned=$(session_checkouts "$session")
while IFS=$'\t' read -r name id touched candidate purge; do
  [[ $candidate == "$path" ]] || continue
  # A conflicting preview exits 1. Other failures must leave the checkout open.
  flags=()
  rc=0
  preview=$("$OVNFS" --json apply "$name" --dry-run) || rc=$?
  if (( rc != 0 )); then
    (( rc == 1 )) && jq -e '.conflicts | length > 0' <<< "$preview" >/dev/null || exit "$rc"
  fi
  if ! jq -e '.applied == [] and .merged == [] and .conflicts == []' <<< "$preview" >/dev/null; then
    "$OVNFS" snap "$name" -m claude-remove --wait >&2
    flags+=(--sticky-snapshots)
  fi
  remove_checkout "$name" "$id" "$touched" "${flags[@]}"
  break
done <<< "$owned"
