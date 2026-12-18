---
name: ovnfs
description: Working in ovnfs copy-on-write checkouts, which back every worktree in this environment. Use when isolating changes (EnterWorktree, subagents with isolation "worktree"), reviewing what a checkout changed, merging a checkout back into its source folder, resolving apply conflicts, or cleaning up checkouts and snapshots.
---

# ovnfs checkouts

A checkout is a copy-on-write view of a folder at `<mount>/<name>` (`ovnfs status` prints the mount). The source
folder's files are not changed until `ovnfs apply` or `ovnfs land`. Run `ovnfs source <name>` to locate it.

## Isolate

- Call EnterWorktree, or give a subagent `isolation: "worktree"`. The WorktreeCreate hook opens `<mount>/cc-<name>`
  and the session continues there. Never run `git worktree add`.
- `ovnfs ls .` lists related checkouts and their session IDs. `ovnfs ls NAME` lists snapshots.
- Nested worktrees default to `independent` (`--base`): the parent's original capture, not its later edits.
  `OVNFS_CLAUDE_NESTED=inherited` forks the current files; `clean` uses the parent's Git HEAD.
  Choose the mode before starting Claude. Never assume a subagent sees the parent's latest changes.
- For disposable checks use `ovnfs run -- COMMAND`, `ovnfs run --rev HEAD -- COMMAND` for a clean commit,
  or `ovnfs run --rev HEAD --take : -- COMMAND` from the source repository for staged files only.
  Use `ovnfs grep PATTERN NAME` or `ovnfs glob PATTERN NAME` to search a checkout, and `ovnfs stats` for daemon costs.

## Review

- `ovnfs diff <name>` lists changed source paths; `ovnfs diff <name> -p` prints a unified diff.
- Show the user the diff before merging.

## Merge

- For uncommitted edits, preview `ovnfs apply <name> --dry-run`. After approval run `ovnfs apply <name> --atomic`.
  If conflicts are reported, run `ovnfs pull <name>`, resolve and test inside the checkout, then review again.
- For commits, check the checkout's status and log, preview `ovnfs land <name> --dry-run`, then after approval
  run `ovnfs land <name>`. If the branch moved, preview `ovnfs land <name> --rebase --dry-run` and get approval
  before landing with `--rebase`. Do not use `--markers` or discard unlanded commits.
- An inherited checkout can merge the parent's changes too. Get approval for the full diff, not just
  `ovnfs diff <name> <parent-snapshot> -p`. If only your edits are wanted, port them to an independent checkout.

## Leave

- After applying: ExitWorktree with `discard_changes: true`. The WorktreeRemove hook removes the checkout; changes
  that were not applied are kept as a snapshot labelled `claude-remove`.
- Restore a snapshot: `ovnfs new --from <snapshot>`. After approval use `ovnfs drop <snapshot> --if-unused`.
  If dependencies remain, keep the snapshot. Leave scheduled purges to the daemon.
- When the session ends, the SessionEnd hook removes the subagent checkouts it opened that have no changes. Checkouts
  with changes stay open until they are applied or removed.
