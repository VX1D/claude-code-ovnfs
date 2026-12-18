#!/usr/bin/env bash
# SessionStart: tells Claude that worktrees are ovnfs checkouts and how to work with them.
# Prints nothing when the ovnfs daemon is not reachable.
set -uo pipefail
source "$(dirname "$0")/lib.sh"

mount="$(ovnfs_mount)"
[ -n "$mount" ] || exit 0

isolate=""
if [ "${OVNFS_CLAUDE_ISOLATE:-1}" != 0 ]; then
  isolate="- Edits to files of a git repository are only allowed inside an ovnfs checkout (a hook enforces this): before changing files, call EnterWorktree. Read-only work needs no worktree.
"
fi

context="ovnfs is available. Worktrees here are ovnfs copy-on-write checkouts under $mount/: EnterWorktree, subagents with isolation \"worktree\" and \`claude --worktree\` all create one. They open without copying the folder, git repository or not.
${isolate}- Never run \`git worktree add\`; use EnterWorktree.
- Nested checkout mode: ${OVNFS_CLAUDE_NESTED:-independent}. Independent starts at the parent's original baseline, inherited includes its edits, clean uses its Git HEAD. Check \`ovnfs ls .\` before assuming edits are visible.
- Drop snapshots only with \`ovnfs drop SNAP --if-unused\` after approval.
- Review the full \`ovnfs diff <name> -p\` (name = the folder under $mount/). Inherited mode can merge the parent's edits too; get approval for the entire diff.
- Preview edits with \`ovnfs apply <name> --dry-run\` or commits with \`ovnfs land <name> --dry-run\`. Only after approval run \`ovnfs apply <name> --atomic\` for edits or \`ovnfs land <name>\` for commits.
- On apply conflicts, run \`ovnfs pull <name>\`, resolve and test inside the checkout, then review again. Never use land --markers.
- After applying, leave with ExitWorktree and discard_changes: true. Changes that were not applied are kept as a snapshot when the checkout is removed.
- The ovnfs skill has the details."

jq -n --arg c "$context" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'
