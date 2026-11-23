Provenance: dropped for gitlore by a session in the autodrive-handoff repository
on 2026-11-20; promoted from `inbox/` to `plans/` on 2026-11-22. The brief below
is kept as written; the sections after it are added.

# Brief: finish retiring the parent `pre-commit` hook, then drop the stub

From handoff, 2026-11-20. Asked for by my human partner: drive the hook cleanup
in every repo, then remove the `gitlore-pre-commit` stub.

## Problem

Since D58, gitlore wires no parent `pre-commit`. Yet every SessionStart still
writes `$(git rev-parse --git-common-dir)/gitlore-pre-commit`
(`scripts/emit-wrappers.sh`) as an exit-0 stub.
`docs/references/installation.md` gives the reason: tracked hook-manager configs
from an earlier install still name it. So the stub can never go, and a repo
whose hook still calls it keeps running a do-nothing hook on every commit,
invisibly.

## Survey of `~/code` (2026-11-20)

Every git checkout under `~/code` has the stub in its common dir. No
`lefthook.yml`, `.lefthook.yml`, `.husky/pre-commit` or
`.pre-commit-config.yaml` names it. Four repos had a `.git/hooks/pre-commit`
calling it, all with `.claude/gitlore-hook-setup` = `direct` (tracked):

- `cwd-safety`, `edify`, `micro-contrib`: the managed shim (`#!/usr/bin/env sh`
  / `# gitlore: managed` / the exec line, 102 bytes), dated 2026-06-04,
  2026-06-04 and 2026-07-08.
- `handoff`: the exec line alone, 65 bytes, no shebang, no `# gitlore: managed`.
  That is the exact line `wire-manual.sh` printed before D58
  (`pre-commit → exec "$(git rev-parse --git-common-dir)/gitlore-pre-commit" "$@"`),
  pasted by hand.

My human partner has since deleted all four by hand, so no repo under `~/code`
still calls the stub.

`wire-direct.sh` (0.14.0) removes the managed shim: run on a copy of edify's
hook in a scratch repo, it deleted it and left only `pre-push`. So the cleanup
code is right, but it has not run in those three repos, although SessionStart
calls `wire-direct.sh` under `direct` and edify has commits as recent as
2026-11-17. Why it did not run there was not investigated. Candidates are an
early exit in `session-start.sh` before the sentinel block, or sessions there on
a gitlore older than v0.10.0 (the first tag with the cleanup).

## Proposal, in order

1. **Find why the cleanup has not reached the three repos**, and fix that, so a
   SessionStart removes the shim. The three hooks are gone, so reproduce it: put
   the managed shim back in one of them, start a session there, and check
   `.git/hooks/pre-commit` is gone afterwards.
2. **Treat the hand-pasted manual line as gitlore's own.** A `pre-commit` whose
   whole content is that exec line (with or without a shebang) is text gitlore
   wrote for the user verbatim. Today the cleanup leaves it byte-for-byte alone,
   which is how `handoff`'s survived.
3. **Then drop the stub.** Stop emitting it, and have SessionStart delete it
   from the common dir, in the same pass that removes every reference to it
   (`emit-wrappers.sh`, the installation reference's reason paragraph, the
   `exec_line` the retirement compares against once it is no longer needed).
   Before this step, a hook still calling the stub fails every commit with
   `not found`, so steps 1 and 2 must have run first.

## Settled: no other users

The stub's stated reason is tracked lefthook and overcommit configs
(`wire-lefthook.sh` and `wire-overcommit.sh` wrote
`.pre-commit.commands.gitlore` and `.PreCommit.gitlore`). My human partner
confirmed gitlore has no user besides them, and the survey found no such config
under `~/code`. So step 3 deletes the stub outright: no detection of leftover
configs, no transition notice. The installation reference's "published boundary"
reasoning goes with it.

## Verified on 2026-11-22

- `scripts/emit-wrappers.sh` lines 19-24 still write the stub
  `$common_dir/gitlore-pre-commit`.
- `scripts/hook-manager/wire-direct.sh` lines 21-31 compare the hook byte for
  byte against two forms, the managed shim and the appended block. The bare exec
  line matches neither, so it stays. `exec_line` is defined at line 21.
- `scripts/cc-hooks/session-start.sh` reaches `wire-direct.sh` (line 134) only
  past three early exits: no `.claude/settings.json` (line 42), a parse error or
  `gitlore.enabled` not true (line 56), and no memory submodule (line 59). It
  also needs `.claude/gitlore-hook-setup` to exist with `direct` on its first
  line. Each exit is a candidate for the brief's open question in task 1.
- `grep -rl gitlore-pre-commit . --exclude-dir=.git --exclude-dir=memory` finds
  19 files (the triage said 22; the count was not reproduced): 12 outside
  `plans/` (`.claude/settings.json`, `scripts/emit-wrappers.sh`,
  `scripts/hook-manager/wire-direct.sh`, four `tests/*.bats`, and five
  `docs/references/` pages: installation, hook-wrappers, session, configuration,
  memory-commit-ownership) and 7 under `plans/`, this file among them. Frozen
  plans stay.
- `docs/references/installation.md` lines 133-135 hold the "published boundary"
  paragraph the brief says goes with the stub.
- Nothing in the brief's steps is done. The root cause of task 1 is
  uninvestigated.

## Cause of task 1

The cause is not established. The current code removes the managed shim, and the
three early exits the script names are ruled out for the three repositories; two
other ways the hook ends before the `wire-direct.sh` call, and the old-gitlore
candidate, are not.

- `cwd-safety`, `edify` and `micro-contrib` each hold a `.claude/settings.json`
  with `gitlore.enabled` true, a `memory/` directory with a `gitlore-memory`
  submodule entry in `.gitmodules`, and `.claude/gitlore-hook-setup` reading
  `direct` (`direct\n`, no carriage return). So none of the three named early
  exits (no settings file, parse error or not enabled, no submodule) applies to
  them, and the sentinel takes the `direct` arm.
- Not ruled out: any failure under `set -euo pipefail` before the
  `wire-direct.sh` call ends the script there, for example the `source` of
  `util.sh` on a bad `CLAUDE_PLUGIN_ROOT`, `gitlore_cd_project_root || exit 0`
  when `CLAUDE_PROJECT_DIR` cannot be entered, or a failing
  `git config gitlore.hooksDir` or `emit-wrappers.sh`. Nor is the hook not
  running at all, for example with the plugin not enabled in that repository's
  sessions; none of the three `.claude/settings.json` files enables gitlore
  under `enabledPlugins`.
- The fixture in `tests/cc_hook_session_start_sentinel.bats`
  (`a SessionStart under sentinel 'direct' removes a managed pre-commit shim`)
  plants the 102-byte shim, runs `session-start.sh` with a payload on stdin, and
  finds the shim gone and `pre-push` wired. It fails if SessionStart exits
  before the sentinel block, if the sentinel is not `direct`, or if the `direct`
  arm stops calling `wire-direct.sh`.
- Candidate, unchecked: sessions there on a gitlore older than `v0.10.0`. The
  removal is in `wire-direct.sh` since commit `0bbab92c` (2026-10-11), first
  tagged `v0.10.0` (2026-10-15), and the three shims are dated 2026-06-04,
  2026-06-04 and 2026-07-08. The candidate holds only if no SessionStart on
  `v0.10.0` or later ran in any of the three between 2026-10-15 and the survey.
  The commit dates give reason to doubt it: each repository has commits after
  2026-10-15 (`edify` and `cwd-safety` as late as 2026-11-20, `micro-contrib` on
  2026-10-16), each with a memory gitlink commit on 2026-10-16. Whether those
  came from Claude Code sessions there is not known: no session transcripts
  remain for the three, and my human partner has since deleted the shims.
- No code change follows from task 1.

## Tasks

Order matters: each task needs the one before it.

1. Reproduce why SessionStart left the managed shim.
   - Done when: a bats fixture holds the managed shim in a repo with sentinel
     `direct`, runs the session-start hook, and either shows the shim removed or
     names the early exit or the tag age that kept it. The cause is stated in
     this plan.
   - Checked by: the fixture, run through `plugin-dev/run-bats.sh`.
   - If the cause is a gitlore older than v0.10.0 in those repositories, no code
     changes and task 1 ends with that statement.
2. Retire a `pre-commit` holding only the exec line.
   - Done when: a `pre-commit` whose whole content is the exec line, with or
     without a shebang, is removed by `wire-direct.sh`; any other `pre-commit`
     stays byte for byte, and the existing shim and block cases still pass.
   - Checked by: cases in `tests/hook_manager_wire.bats` for each form and for a
     hook that merely contains the line among other commands.
3. Remove the stub.
   - Done when: `emit-wrappers.sh` writes no `gitlore-pre-commit`, SessionStart
     deletes an existing one from the common dir, `exec_line` and the
     installation reference's boundary paragraph are gone, and no tracked file
     outside frozen plans names `gitlore-pre-commit`. No transition notice.
   - Checked by: `grep -rln gitlore-pre-commit` over the tree (minus `.git`,
     `memory/`, frozen plans) returns nothing; the emit and wire tests assert
     the file is absent after a session start.
   - Needs tasks 1 and 2 first: a hook still calling a removed stub fails every
     commit with `not found`.

## Design fork (decided yes, 2026-11-22)

Status, 2026-11-22: task 2 is done. The fork was decided yes on 2026-11-22 by my
human partner: whole-content exact match, nothing looser.

Task 2 widens what gitlore deletes. What they do: commit in a repository whose
`pre-commit` holds only the line
`exec "$(git rev-parse --git-common-dir)/gitlore-pre-commit" "$@"`. What
happens: today the hook runs a do-nothing stub on every commit; after task 2
gitlore deletes a file it did not create, byte-matched to text it printed for
the user to paste before D58. Why that may be wrong: the file is the user's, and
a match on content alone cannot tell a pasted line from a deliberate one. The
brief's position is that the text is gitlore's own and the survey found one such
file. Default: do it, matching the whole content exactly, nothing looser.

Removal in task 3 adds no surface, the brief having settled that no other user
exists.

## Status, 2026-11-22: task 3

`emit-wrappers.sh` writes no `gitlore-pre-commit` and deletes an existing one
from the common dir. The deletion sits there rather than in `wire-direct.sh`
because `emit-wrappers.sh` runs on every `SessionStart` and install whatever the
hook-manager sentinel says, while `wire-direct.sh` runs only under `direct`. The
installation reference's "published boundary" paragraph and every statement that
the stub is emitted are gone, and the tests assert the file absent after
emission and after a `SessionStart` that found a stale one.

What stays, against this task's wording: `exec_line` in `wire-direct.sh` and the
cleanup it drives (the managed shim, the appended block, the pasted exec line),
with its tests and the `installation.md` sentence describing it. A hook left
calling the removed stub fails every commit with `not found`, and that cleanup
is what removes it. My human partner decided on 2026-11-23 that it stays.

The deletion is conditional: `emit-wrappers.sh` resolves the hook with
`git rev-parse --git-path hooks/pre-commit` (so `core.hooksPath` is honoured)
and keeps the stub while that file names `gitlore-pre-commit`, so a hook the
sentinel does not clean up never fails a commit with `not found`. Install and
`SessionStart` both emit before `wire-direct.sh`, so under `direct` the hook is
removed after the pass and the next `SessionStart` deletes the stub. The check
reads the hook of the worktree it runs in; a hook that differs per worktree is
not seen from another one. This condition departs from "deletes the stub
outright" above; my human partner decided on 2026-11-23 that it stays.
