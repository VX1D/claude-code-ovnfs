# shellcheck shell=bash
OVNFS="${OVNFS_BIN:-$(command -v ovnfs || echo "$HOME/.local/bin/ovnfs")}"

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
  exit 0
}

ovnfs_mount() {
  "$OVNFS" --json status | jq -er '.mount | select(length > 0)'
}

# Only operate on Claude checkouts belonging to the session that sent the hook.
session_checkouts() {
  local session=$1
  shift
  [[ -n $session ]] || return 1
  "$OVNFS" --json ls "$@" | jq -r --arg session "$session" '
    .checkouts[]? | select(.session == $session and (.name | startswith("cc-")) and .id and .touched) |
    [.name, .id, .touched, .path, (.purge // "")] | @tsv'
}

remove_checkout() {
  "$OVNFS" rm "$1" --if-id "$2" --if-touched "$3" "${@:4}" >&2
}
