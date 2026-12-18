#!/usr/bin/env bash
# Run with bash tests/hooks.sh against a local ovnfs daemon.
set -euo pipefail
hooks=$(cd "$(dirname "$0")/../hooks" && pwd)
export OVNFS_BIN=${OVNFS_BIN:-ovnfs} OVNFS_CLAUDE_ISOLATE=1
export OVNFS_STATE=${OVNFS_STATE:-$("$OVNFS_BIN" --json status | jq -er .state)}
root=$(mktemp -d "$HOME/cc-test.XXXXXXXX")
export XDG_STATE_HOME=$root/state
session=${root##*/}
source_dir=$root/source
mkdir "$source_dir"
ln -s "$source_dir" "$root/link"
echo original > "$source_dir/a"
cleanup() {
  local name id
  while IFS=$'\t' read -r name id; do
    "$OVNFS_BIN" rm "$name" --if-id "$id" >/dev/null
  done < <("$OVNFS_BIN" --json ls "$source_dir" | jq -r --arg src "$source_dir" '
    .checkouts[]? | select(.source == $src) | [.name,.id] | @tsv')
  rm -rf "$root"
}
trap cleanup EXIT

create() {
  jq -nc --arg cwd "$1" --arg name "$session-$2" --arg session_id "$session" \
    '{cwd:$cwd,name:$name,session_id:$session_id}' | OVNFS_CLAUDE_NESTED=inherited "$hooks/worktree-create.sh"
}
expect() {
  local result
  result=$("$hooks/$2" <<< "$3")
  if [[ $1 == allow && -z $result ]]; then return; fi
  if [[ $1 == deny && -n $result ]] && jq -e '.hookSpecificOutput.permissionDecision == "deny"' <<< "$result" >/dev/null; then
    [[ $result == *"${4:-}"* ]] && return
  fi
  echo "Expected $1 ${4:-} for $3, got: $result" >&2
  exit 1
}
guard() {
  expect "$1" pre-bash.sh "$(jq -nc --arg command "$2" '{tool_input:{command:$command}}')" "${3:-}"
}

guard deny 'git -C "folder with spaces" worktree add test' EnterWorktree
guard deny '(ovnfs apply foo)' --atomic
guard deny 'cd repo && ovnfs land foo --markers' 'without --markers'
guard deny 'ovnfs drop s1' --if-unused
guard allow 'ovnfs drop s1 --if-unused'
guard allow 'ovnfs apply foo --dry-run'
guard allow 'echo "x; ovnfs apply foo; y"'
guard allow 'git status'

p=$(create "$source_dir" parent)
for path in "$root/link/a" "$root/./source/a" "$root/link/new/file" "$source_dir/../source/a"; do
  expect deny pre-edit.sh "$(jq -nc --arg cwd "$p" --arg path "$path" '{cwd:$cwd,tool_input:{file_path:$path}}')" "$p/"
done
expect deny pre-edit.sh "$(jq -nc --arg cwd "$p" --arg path "$root/link/new.ipynb" '{cwd:$cwd,tool_input:{notebook_path:$path}}')"
expect allow pre-edit.sh "$(jq -nc --arg cwd "$p" '{cwd:$cwd,tool_input:{file_path:"./a"}}')"
clean=$(create "$p" clean)
echo child > "$clean/a"
guard allow "ovnfs apply ${clean##*/} --atomic"
guard allow "ovnfs land ${clean##*/}"
echo parent > "$p/a"
dirty=$(create "$p" dirty)
echo changed > "$dirty/a"
guard allow "ovnfs apply ${dirty##*/} --atomic"
guard allow "ovnfs land ${dirty##*/}"
echo collision > "$source_dir/a"
echo new > "$clean/b"
if "$OVNFS_BIN" apply "${clean##*/}" --atomic; then exit 1; fi
[[ $(cat "$source_dir/a") == collision && ! -e $source_dir/b ]]

idle=$(create "$source_dir" idle)
active=$(create "$source_dir" active)
foreign=$(session="$session-other" create "$source_dir" foreign)
scheduled=$(create "$source_dir" scheduled)
echo applied > "$scheduled/other"
"$OVNFS_BIN" apply "${scheduled##*/}" --atomic
jq -nc --arg session_id "$session" --arg cwd "$active" '{session_id:$session_id,cwd:$cwd}' |
  "$hooks/session-end.sh"
paths=$("$OVNFS_BIN" --json ls "$source_dir" | jq -r '.checkouts[].path')
for path in "$active" "$foreign" "$scheduled" "$clean" "$dirty" "$p"; do
  grep -Fxq "$path" <<< "$paths"
done
if grep -Fxq "$idle" <<< "$paths"; then exit 1; fi

remove() {
  jq -nc --arg session_id "$session" --arg worktree_path "$1" \
    '{session_id:$session_id,worktree_path:$worktree_path}' | "$hooks/worktree-remove.sh"
}
remove "$foreign"
[[ $("$OVNFS_BIN" source "${foreign##*/}") == "$source_dir" ]]
remove "$clean"
snap=$("$OVNFS_BIN" --json ls "${clean##*/}" | jq -er '.snapshots[] | select(.label == "claude-remove") | .id')
restored=$("$OVNFS_BIN" new --from "$snap" --name "${clean##*/}")
[[ $(cat "$restored/a") == child && $(cat "$restored/b") == new ]]
"$OVNFS_BIN" rm "${restored##*/}"
"$OVNFS_BIN" drop "$snap" --if-unused
echo 'PASS: guards, native atomic merge, session cleanup and snapshot recovery'
