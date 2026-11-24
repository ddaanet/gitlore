Provenance: dropped for gitlore by a session in the autodrive-handoff repository
on 2026-11-05; promoted from `inbox/` to `plans/` on 2026-11-22. The brief below
is kept as written; the sections after it are added.

## Brief: sandbox masks committed into a memory store

2026-11-05. From a session in the handoff repo (`ddaanet/autodrive-handoff`),
with gitlore 0.11.0 installed. Nothing in this repo was edited. Whether and how
to guard against this is this repo's call.

### Decisions

- In handoff, the masks were removed by a `gitlore-commit` run outside the
  command sandbox (handoff's memory commit `43755b5`), and the root recorded the
  new gitlink. There is nothing left to repair there.
- This brief reports a defect and a suspected cause. It prescribes no fix.

### Constraints

- What happened: handoff's memory commit `63c6344` (2026-11-05 16:44 +0100, an
  approved-summary commit of one new fact, its index line and a tier gitlink)
  also added 12 zero-byte files with blob `e69de29`: `.claude/agents`,
  `.claude/commands`, `.claude/hooks`, `.claude/launch.json`, `.claude/loop.md`,
  `.claude/output-styles`, `.claude/routines`, `.claude/scheduled_tasks.json`,
  `.claude/settings.json`, `.claude/skills`, `.claude/workflows`, `.mcp.json`.
  None of them was in the approved summary.
- These are the Claude Code command sandbox's masks: they exist on disk only
  during a sandboxed call (see the `sandbox-lies:sandbox-lies` skill,
  `references/masks-and-gates.md`). Outside the sandbox they are absent, so
  after the commit every unsandboxed `git status` showed all 12 as deleted, and
  the parent repo showed `memory` as modified.
- Observed consequence: the vendored toolkit's `update.sh` refuses on
  `git diff --quiet HEAD`, so `just update-plugin-dev` failed with
  `error: uncommitted changes`. Any clean-tree gate in the parent fails the same
  way.
- Suspected cause, inferred and not reproduced: the commit ran from a sandboxed
  Bash call, and a whole-store stage swept the masks in. gitlore 0.11.0 stages
  stores with `git add -A` in `scripts/lib/continuation.sh` (lines 115, 156,
  172) and `scripts/lib/resolve-sync-tiers.sh:41`. Which path `63c6344` went
  through, and whether `gitlore-commit` itself stages broadly, was not checked.
- The store's `.gitignore`, if any, did not exclude these paths.

### Rejected approaches

- Deleting the masks inside a sandboxed call: they reappear in the next
  sandboxed call, and the standing rule is never to delete or commit them.

### Additional context

To reproduce: from a repo with gitlore installed, write a memory fact and run
`gitlore-commit` in a sandboxed Bash call, then run
`git -C memory show --stat HEAD` outside the sandbox. If the masks are staged,
any zero-byte or char-device entry at the store root or under `.claude/` shows
up in the commit.

What a fix has to keep: the approved-summary commit must still take the tier
gitlink and the index lines it carries today.

### Status of the brief's claims (2026-11-22)

- The line numbers in "Constraints" are stale: the `add -A` calls in
  `scripts/lib/continuation.sh` are now at lines 102, 136 and 157, and the one
  in `scripts/lib/resolve-sync-tiers.sh` at line 48. Not in the brief: the root
  commit's own stage, `gitlore_commit_root` in
  `scripts/lib/resolve-sync-memory.sh` line 96, runs `add -A -- .` with tier
  excludes. That is the path an approved-summary commit takes, and it is the
  leading suspect.
- Still unconfirmed: which path `63c6344` took, and whether `gitlore-commit`
  stages broadly. The cause remains inferred, not reproduced.

### Verified on 2026-11-22

- `grep -n 'add -A' scripts/lib/continuation.sh scripts/lib/resolve-sync-tiers.sh scripts/lib/resolve-sync-memory.sh`
  shows the four sites above plus line 96.
- `grep -rn mask scripts` finds no mask filter anywhere in the scripts.
- Nothing was run from this checkout: its `memory/` is the live store.

### Tasks

Order matters: task 1 before any fix.

1. Reproduce in a bats fixture.
   - Done when: a test builds a temp memory store, creates zero-byte `.claude/*`
     entries and `.mcp.json` in it as the sandbox does (a regular empty file,
     and a character device if the fixture can make one), runs the
     approved-summary commit path through `gitlore-commit`, and asserts which
     entries `git show --stat HEAD` holds. The test names the call site that
     staged them (`gitlore_commit_root`, the continuation, or the tier sync).
   - Checked by: the test fails (red) against today's tree for the named path.
2. Keep the commit's own content.
   - Done when: the approved-summary commit still takes the tier gitlink and the
     index lines it carries today, asserted in the same fixture.
   - Checked by: the fixture's commit holds the gitlink and the index lines and
     no zero-byte entry.
3. Make the reproduced path stop staging masks.
   - Done when: the task 1 test is green and a sandboxed `gitlore-commit` leaves
     the memory tree's `git show --stat HEAD` without any zero-byte or
     char-device entry that was not in the approved summary.
   - Checked by: the task 1 and task 2 tests, `just precommit`.

### Status (2026-11-22)

- Task 1 is reproduced in
  `plans/2026-11-05-sandbox-masks-committed-to-memory.bats.parked`, red against
  the current tree; it moves to `tests/commit_memory_sandbox_masks.bats` with
  the fix, since a red suite fails the gate. The commit skill runs
  `gitlore-commit` from inside the memory store, so the masks sit at the store
  root. A wrapper around `gitlore_commit_root` shows nothing mask-like staged
  when it is entered, after the tier sync and the take records ran, and the
  masks in the commit it makes: the stage at
  `scripts/lib/resolve-sync-memory.sh` `add -A -- .` is the site. The tier
  sync's `add -A` runs inside each tier, which root-level masks do not reach;
  the continuation is not on the commit path. A character-device mask is not
  reproduced: `mknod` needs root.
- Tasks 2 and 3 are stopped. Explicit-path staging, tried as `add -u` plus the
  untracked files the store's `MEMORY.md` links to, keeps the tier gitlink and
  the index lines and turns both new tests green, but drops untracked files no
  index line names, which the commit carries now: a new `.gitlore-tiers`
  manifest, and every suite fixture that writes an unindexed `memory/notes.md`.
  Against it, 32 existing tests across `commit_memory.bats`,
  `commit_memory_landing.bats`, `commit_memory_compose_pending.bats`,
  `commit_memory_cwd.bats`, `commit_tier_ahead_pin.bats` and
  `tier_lockstep.bats` fail; the six in `commit_memory_landing.bats` also
  because their git shadow matches `memory add -A` literally. The prototype was
  reverted. Fork A needs a rule for which untracked paths a memory commit takes.

- Proposed on 2026-11-22, not decided: each store's exclude file, the one
  `git -C <store> rev-parse --git-path info/exclude` names (under the parent's
  `.git/modules/`, since a store's `.git` is a gitlink file, and shared by its
  linked worktrees), ignores root dot-entries (`/.*`) except `.gitlore-tiers`,
  `.gitmodules`, `.gitignore` and `.gitattributes`, and the staging code stays
  as it is. Probed in a scratch repository: with that exclude, `git add -A -- .`
  takes `notes.md`, `.gitlore-tiers`, `.gitignore` and a nested dot-entry
  (`sub/.hidden`), and leaves `.claude/*`, `.mcp.json` and `.bashrc`. Its cost:
  a store takes no other new root dotfile without `git add -f`. Not probed: a
  mask left inside a tier, and whether the section check in
  `scripts/commit-memory.sh` stops counting ignored entries as root content.

### Design forks (awaiting my human partner)

- Fork A: how the fix is made. Explicit-path staging in the commit path, or a
  refusal of zero-byte and char-device entries at the store root and under
  `.claude/`. What they do: approve a one-fact memory commit from a sandboxed
  session. What happens: twelve empty files they never saw ride the commit and
  every clean-tree gate in the parent fails afterwards. Why wrong: the approved
  summary no longer describes the commit. Explicit staging narrows what is
  staged and adds no surface. A refusal is new surface, a new message and a new
  failure for a store that holds a legitimate empty file, so it is a fork.
  Default: explicit-path staging, no refusal.
- Fork B: nothing is decided about the continuation and tier-sync `add -A` sites
  until task 1 shows whether they stage masks. Do not change them first.

### Status (2026-11-22, decided and done)

- Decided by my human partner on 2026-11-22: the proposal is the fix, recorded
  as D89 in `docs/decisions.md` and argued in
  `docs/references/session-decisions.md`. Fork A is settled against both of its
  options; Fork B needs no decision, since the staging code is unchanged.
- Done: `scripts/lib/session-mask-exclude.sh` holds the stage, called by
  `scripts/cc-hooks/session-start.sh` after the tier stage. The parked test is
  `tests/commit_memory_sandbox_masks.bats`, its fixture now running a session
  start before the masks appear; green, holding the task 2 assertion (the tier
  gitlink and the index line in the commit). The stage itself is covered by
  `tests/cc_hook_session_start_mask_exclude.bats`.
- Probed in fixtures, each now a test in
  `tests/commit_memory_sandbox_masks.bats`:
  - Masks at a tier's root: with no exclude, the tier sync's `add -A` stages
    them into the tier's commit; with only masks in a tier, memory's status
    shows the tier modified and the commit refuses with
    `store 'ddaanet' has changes and no section`. With the exclude, neither.
  - The section check: with no exclude, masks at memory's root and a tier-only
    summary refuse with
    `the root store has changes beyond its tiers and no 'memory' section`. With
    the exclude, `status --porcelain` does not list them, the check does not
    count them, and the commit lands.
  - A store created mid-session has no exclude until the next session start:
    install and `add-tier` write none, so a commit in that same session run from
    a sandboxed call stages the masks as before the fix.

### Status (2026-11-22, install and add-tier)

- Install and `add-tier` write the block for the store they make:
  `scripts/install/init-submodule.sh` once the store's initial commit holds the
  migrated content, and `scripts/add-tier.sh` once `submodule add` has checked
  the tier out. Covered by the two mid-session tests in
  `tests/commit_memory_sandbox_masks.bats` and by the exclude tests in
  `tests/install_remote.bats` and `tests/add_tier.bats`.

### Status (2026-11-24, install re-run)

- A re-run of install over an already registered store writes the block:
  `scripts/install/init-submodule.sh` calls `gitlore_exclude_masks` after the
  checkout guard on every run, covering memory and its tiers, and a store whose
  exclude already holds the marker is left as it is. Covered by the re-run test
  in `tests/install_remote.bats`.
