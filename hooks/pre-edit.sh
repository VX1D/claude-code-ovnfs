#!/usr/bin/env bash
# PreToolUse (Edit|Write|NotebookEdit): edits go through an ovnfs checkout.
# Outside a checkout, an edit inside the session's repository is denied until EnterWorktree runs.
# Inside a checkout, an edit aimed at the checkout's source folder is denied with the path to use.
set -uo pipefail
source "$(dirname "$0")/lib.sh"

[ "${OVNFS_CLAUDE_ISOLATE:-1}" != 0 ] || exit 0

{
  IFS= read -r -d '' cwd && IFS= read -r -d '' file
} < <(jq -j '(.cwd // ""), "\u0000", (.tool_input.file_path // .tool_input.notebook_path // ""), "\u0000"') || exit 0
[[ -n $cwd && -n $file ]] || exit 0
[[ $file == /* ]] || file="$cwd/$file"
# Resolve existing symlinks even when Write creates missing directories.
{
  IFS= read -r -d '' cwd && IFS= read -r -d '' file
} < <(realpath -mz -- "$cwd" "$file") || exit 1
mount="$(ovnfs_mount)"
[ -n "$mount" ] || exit 0

case "$cwd/" in
  "$mount"/*)
    name="${cwd#"$mount"/}"
    name="${name%%/*}"
    src="$("$OVNFS" source "$name" 2>/dev/null)" || exit 0
    [ -n "$src" ] || exit 0
    case "$file/" in
      "$src"/*) deny "This session works in the ovnfs checkout $mount/$name of $src. Edit $mount/$name${file#"$src"} instead; merge through ovnfs apply --atomic or land." ;;
    esac
    ;;
  *)
    top="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)" || exit 0
    case "$file/" in
      "$top"/*) deny "Changes to $top go through an ovnfs checkout: call EnterWorktree first, then edit the file inside the checkout. If the user explicitly asked to edit in place, tell them to start the session with OVNFS_CLAUDE_ISOLATE=0." ;;
    esac
    ;;
esac
exit 0
