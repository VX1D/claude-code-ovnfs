#!/usr/bin/env bash
# PreToolUse: guard direct commands, not arbitrary scripts or shell expansion.
set -uo pipefail
IFS= read -r -d '' input || :
[[ $input == *ovnfs* || $input == *worktree* ]] || exit 0
source "${BASH_SOURCE[0]%/*}/lib.sh"

# Split command lists without treating separators inside quoted arguments as commands.
parts="(?:[^;&|()\n\"']+|\"[^\"]*\"|'[^']*')+"
while read -r bin args; do
  case ${bin##*/} in
    git)
      [[ $args =~ ^(-.*[[:space:]])?worktree[[:space:]]+add([[:space:]]|$) ]] &&
        deny 'Use EnterWorktree instead of git worktree add.'
      continue ;;
    ovnfs) ;;
    *) continue ;;
  esac
  read -ra words <<< "$args"
  set -- "${words[@]}"
  while [[ ${1:-} == -* ]]; do
    case $1 in --state|--mount|--color) shift ;; esac
    shift || break
  done
  sub=${1:-}
  case $sub in apply|land|drop) shift ;; *) continue ;; esac
  case " $* " in *' --help '*|*' -h '*|*' --dry-run '*) continue ;; esac
  case $sub in
    drop)
      [[ " $* " == *' --if-unused '* ]] || deny 'Use ovnfs drop SNAP --if-unused.'
      continue ;;
    apply)
      [[ " $* " == *' --branch '* || " $* " == *' --branch='* ]] && continue
      [[ " $* " == *' --atomic '* ]] || deny 'Use ovnfs apply CHECKOUT --atomic.' ;;
    land)
      [[ " $* " == *' --markers '* ]] && deny 'Run ovnfs land without --markers.' ;;
  esac
done < <(jq -r --arg parts "$parts" '.tool_input.command // "" | scan($parts)' <<< "$input")
exit 0
