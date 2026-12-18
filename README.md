# claude-code-ovnfs

A Claude Code plugin that makes [ovnfs](https://github.com/stencil-hq/ovnfs) copy-on-write checkouts the way Claude
isolates work. Every worktree Claude Code creates (`EnterWorktree`, subagents with `isolation: "worktree"`,
`claude --worktree`) is an ovnfs checkout. Claude reviews with `ovnfs diff` and, after approval, applies edits with `ovnfs apply --atomic`
or transfers commits with `ovnfs land`.

## Requirements

- Claude Code 2.1.300 or newer
- ovnfs 0.13.2 or newer (both CLI and running daemon)
- `bash`, `git`, `jq`, `realpath` with `-m` and `-z` (GNU coreutils)

The hooks run `$OVNFS_BIN`, else `ovnfs` from `PATH`, else `~/.local/bin/ovnfs`.

## Installation

```bash
claude plugin marketplace add VX1D/claude-code-ovnfs
claude plugin install ovnfs@claude-code-ovnfs
```

Remove any `WorktreeCreate` / `WorktreeRemove` hooks of your own from `settings.json` first: two creation hooks would
open two worktrees.

## What it does

| hook | behaviour |
|---|---|
| `WorktreeCreate` | opens an ovnfs checkout `<mount>/cc-<name>` of the repository's top level (any folder works, git or not) |
| `WorktreeRemove` | removes the checkout; changes its source folder does not have yet are kept as a snapshot labelled `claude-remove` |
| `SessionStart` | when the ovnfs daemon is reachable, tells Claude that worktrees are ovnfs checkouts and how to review and merge them |
| `PreToolUse` on `Edit`, `Write`, `NotebookEdit` | requires a checkout for repository edits and blocks edits to its source, including files with conflict markers. Resolve conflicts in the checkout. |
| `PreToolUse` on `Bash` | blocks `git worktree add`, non-atomic file merges, `land --markers` and `drop` without `--if-unused`. ovnfs handles merge conflicts. |
| `SessionEnd` | removes unused session checkouts, leaves scheduled removals to ovnfs and keeps pending work for review |

The `ovnfs` skill gives Claude the full procedure: isolate, review, merge, resolve conflicts, leave.

A typical session: you ask for a change, Claude calls `EnterWorktree` and edits `<mount>/cc-<name>`, shows
`ovnfs diff <name> -p`, previews with `ovnfs apply <name> --dry-run`, and after your approval runs
`ovnfs apply <name> --atomic`. On a conflict, pull with `ovnfs pull <name>`, resolve in the checkout and review again.
For commits, preview with `ovnfs land <name> --dry-run`, then approve `ovnfs land <name>`.

Nested checkouts now start from the parent's original baseline (`--base`), not its later edits or commits.
To continue from the parent's current files, start Claude with `OVNFS_CLAUDE_NESTED=inherited`.
An inherited checkout can merge the parent's edits too. Review the full diff before approving the merge.
`clean` starts at the parent's Git HEAD without uncommitted changes and requires a Git commit.
All three modes target the original folder.

## Configuration

| variable | effect |
|---|---|
| `OVNFS_CLAUDE_ISOLATE=0` | edits in place: no edit guard and no isolation instruction; worktrees are still ovnfs checkouts |
| `OVNFS_CLAUDE_NESTED` | `independent` (default), `inherited` or `clean`; top-level worktrees always start from the current folder |
| `OVNFS_BIN` | path of the `ovnfs` binary |

## Checkout names

`cc-<name>`, where `<name>` is the worktree name lowercased, other characters replaced by `-`, repeated `-`
collapsed, at most 58 characters. A taken name gets a random suffix (`cc-feature-1a2b3c`).

## Cleanup

`ovnfs ls .` shows the Claude session ID for each new checkout. Session end leaves checkouts with a scheduled
purge to ovnfs (default delay 24 hours); explicit worktree removal still cleans up immediately.
Use `ovnfs drop SNAP --if-unused` to release a reviewed snapshot. The Bash guard rejects plain `drop`.

Cleanup uses the session ID in ovnfs, not a local list. Session end removes only `cc-` checkouts with
an empty diff, excluding the current checkout and scheduled purges. Removal checks the checkout ID and
last modification time. If ovnfs refuses removal because a commit exists only in the checkout, review
it with `git log` there and land it before removing the checkout.

## Limitations

- The Bash guard handles direct commands, not arbitrary scripts or shell expansion. Use literal checkout names.

- File changes made through Bash (`>>`, `sed -i`, …) are not intercepted; outside a checkout they reach the source
  folder. The `SessionStart` instruction asks Claude to enter a worktree before changing files, which it does in
  practice, but it is not enforced.
- Claude Code does not run plugin `WorktreeCreate` hooks for `claude --worktree --tmux`. For that combination, put the
  two worktree hooks in `settings.json` instead, pointing at `hooks/worktree-create.sh` and `hooks/worktree-remove.sh`.

## License

MIT
