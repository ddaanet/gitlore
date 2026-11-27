# Release reviews of dev at 08ddcb0b, 2026-11-27

This is step 3 of `edify:release`, over `main...dev` at `08ddcb0b`, after the
/simplify commit. Twelve reviews ran:

- Fable `/code-review high` in five slices: resolve, install, vibe, prose and
  tests. The tests slice was stopped by my human partner and wrote no file.
- Codex astra adversarial review in the same five slices.
- `plugin-dev:plugin-validator`.
- `plugin-dev:skill-reviewer`.

Severities below are the triage's, not the reviewers'. The raw Fable files
(`.claude/review-08ddcb0b-*.md`) and the Codex outputs (`.claude/codex-*.out`)
are deleted, the fixes having landed.

A Fable reviewer patched `scripts/commit-memory.sh` in place, through a
symlinked probe harness, from 12:29 to 12:36 CET. It was restored from HEAD.
`git -C memory reflog` shows nothing landed.

## Accepted, high and medium, by fix partition

**A. Vibe install** (`scripts/vibe/install.sh`, `tests/vibe_install.bats`,
`README.md`):

- A1, high. A failed clone, fetch or checkout in `resolve_installed_plugin` is
  ignored, because the command substitution drops `set -e`. The run then wires
  the repo to a missing plugin and exits 0, and it overwrites a working
  `gitlore.hooksDir` (Fable vibe 1).
- A2, high. A bootstrap without `--tag` clones the default branch, not the
  newest `dist-v*` tag that D91 states. The test fixture hides this (Fable vibe
  2, Codex vibe, validator, Fable prose 3).
- A3, medium. `install.sh` is mode 100644 although README says to run it
  directly (Fable vibe 3, validator).
- A4, medium. The hook `command` is a shell line and a TOML string, and the path
  goes into it unquoted and unescaped, so a spaced path breaks all five hooks
  (Fable vibe 4, Codex vibe).
- A5, medium. The update test can pass as a no-op when the cloned origin has no
  identity. Its commit and tag are not checked (Codex tests).
- A6, medium. README tells the user to run `/reload-plugins` after an update,
  while the notice and D95 say to relaunch with `vibe -c`. README also says the
  AGENTS.md block sits "at the top", but it is appended at the end (Fable prose
  5 and 6).

**B. Vibe hooks** (`scripts/vibe-hooks/*`, `tests/vibe_hooks.bats`,
`tests/vibe_hook_adapters.bats`, `tests/helpers/vibe.bash`):

- B1, medium. `_vibe_wired_gate` leaves `CLAUDE_PROJECT_DIR` set, so a Vibe
  session nested in Claude Code acts on the CC repo (Fable vibe 6, validator,
  Fable prose 4).
- B2, medium. The three index adapters skip the wired-repo gate and do not climb
  from a subdirectory. They act in unpinned repos under `--user` wiring, and
  they go silent from a subdirectory launch (Codex vibe, Fable vibe 7 and 11).
- B3, medium. The plugin-upgrade marker escapes into the parent gitdir when the
  memory submodule is not checked out (Fable vibe 8).

**C. D88 bookkeeping race** (`scripts/lib/resolve-commit-takes.sh`,
`tests/commit_memory_take_staged.bats`):

- C1, medium. The bookkeeping commit is built from a HEAD snapshot, but
  `read-tree HEAD` and `commit` read HEAD again. A concurrent commit's lines are
  dropped in that commit. They are re-added unnamed by the approved commit, and
  they stay dropped if the run stops in between. This is the high already on
  file from 2026-11-24 (Codex resolve, Fable resolve 1).

**D. cwd dependence and commit skill** (`scripts/resolve.sh`,
`scripts/push-memory.sh`, `scripts/merge-memory.sh`, their suites,
`skills/commit/SKILL.md`):

- D1, medium. `gitlore-resolve`, `gitlore-push` and `gitlore-merge` read
  `.gitmodules` from the cwd. From a subdirectory or a linked worktree they
  print a false "not installed", "nothing to publish" or integrity error. The
  commit path calls `gitlore_cd_launch_repo` and they do not (skill-reviewer
  2-4, Fable resolve 2 and 3).
- D2, medium. The commit skill has no route for `gitlore-compose` failing
  (skill-reviewer 5).

**E. Install text** (`scripts/install/run.sh`, `tests/install_run.bats`,
`docs/references/memory-remote.md`, `docs/references/installation.md`,
`docs/references/memory-commit-ownership.md`):

- E1, medium. The sandbox re-run line that `run.sh` prints drops the mode and
  the url, so a re-run of a local or url install creates a GitHub remote
  (skill-reviewer 1, Fable prose 10).
- E2, medium. Two nodes say nothing rewrites `.gitmodules` after install, but an
  install re-run now repairs a placeholder url under a real origin (Fable
  install 5).
- E3, medium. The stub-retirement node promises "the stub stays while a hook
  names it", but the guard reads only `hooks/pre-commit`. The premise "no other
  users" (plans/2026-11-20-retire-pre-commit-stub.md) stands, so the fix states
  the bound in the node and leaves the code as it is (Fable install 1).

## Held for my human partner (design forks)

- Q1. A default-scope Vibe install in repo B deletes the user-wide block that
  repo A wired with `--user` runs on. D93's "remove the other scope on every
  run" fails across repos. Vibe 3.0.1 keeps the project entry and files
  "Duplicate hook name" for the user one, so both scopes coexisting is harmless
  (Fable vibe 5 and 14, validator, Codex vibe). Default: an install leaves the
  other scope's block alone, D93 is amended, and the precedence claim is
  corrected.
- Q2. Under Vibe the resolve skill dispatches `gitlore:memory-merger` through
  `Task`. Neither the agent profile nor the tool exists there, so a prepared
  merge can only be resolved from a Claude Code session. The ledger also omits
  that commands are not loaded under Vibe (Fable prose 1 and 9, Codex prose).
  Default: the ledger and the resolve skill state the gap. Under Vibe the agent
  reports the prepared merge and says to resolve it from Claude Code. No Vibe
  agent profile for now.
- Q3. A Vibe install on a clone with `memory/` unmaterialized reports success
  (Fable prose 2, Fable vibe 8, Codex prose). Default: refuse, with
  init-submodule.sh's wording, and correct the ledger line.

## Declined as low

- Fable vibe 9, 10, 12, 13 (fixed with A6), 14 (with Q1), 15, 16, 17.
- Fable install 2 (tier path `.`), 3 (`[[ ]]` under bash 3.2), 4, 6 (D89 hides
  new files under a tracked dot-directory; a node sentence, my human partner's
  call).
- Fable resolve 4.
- Fable prose 7 and 8.
- Skill-reviewer 6-13.
- Validator lows: `icon` field, root manifest version, SKILL.md near the cap,
  memory-merger frontmatter, LICENSE.

## Fable tests slice, triaged after the others

The stopped reviewer was resumed and filed `.claude/review-08ddcb0b-tests.md`.

**F. Test isolation** (`tests/helpers/setup.bash`, `tests/add_tier.bats`,
`tests/commit_memory_sandbox_masks.bats`, `tests/vibe_hook_adapters.bats`):

- F1, high. `setup_tmp_repo` leaves the global git config in effect. Under a
  global `core.hooksPath`, `resolve_merge_local.bats` overwrites and deletes the
  developer's `post-commit`, and the wire-direct tests append to their
  `pre-push` (tests 1).
- F2, medium. `add_tier.bats`, and one test in
  `commit_memory_sandbox_masks.bats`, run the real `gh` with the developer's
  credentials (tests 2).
- F3, medium. The `[ -x ]` test omits `subagent-store-line.sh` (tests 4). Tests
  3 and the rest of 4 are A2 and A3.

Declined as low: tests 5-11.

## Probes for Q1 and Q2 (Vibe 3.0.1, 2026-11-27)

Probe dirs: `/tmp/claude-1000/vibe-dupscope-probe`,
`/tmp/claude-1000/vibe-resume-probe`.

- Q1. The same hook name in both scopes fires once, from the project entry. The
  user entry is dropped with `Duplicate hook name: '<name>'` in the session
  export, nothing on stdout (`vibe/core/hooks/config.py:99-113`, project-first
  order in `vibe/core/config/harness_files/_harness_manager.py:130-135`). In an
  untrusted folder the project file is not loaded and the user entry runs.
  Differently named hooks in both scopes all fire. `install.sh` names each hook
  `gitlore:<hook>` in both scopes, so both blocks at once run each hook once.
- Q2. A spawned child can be resumed. The agents tool group is `agents.list`,
  `agents.spawn`, `agents.send_message`, `agents.interrupt`
  (`mistralai_vibe_local_harness/vibe/_subagents/_core_adapter.py:30-35`).
  `send_message({agent_path: "<name>", message})` starts a new turn in the same
  child session with its context kept; `spawn` returns `{"type":"success"}`
  without waiting, the parent waits with the `wait` tool, and a finished turn
  arrives as "Subagent <name> completed turn N.". Live: a token given at spawn
  was written by the child in its second turn, from a message without it.

## Step 5, round 1: /code-review medium over 08ddcb0b..8be7fe6c

Accepted, all in `scripts/lib/resolve-commit-takes.sh`: an empty or failed
bookkeeping message committed a subjectless commit (`commit-tree -m ""` accepts
it); an unborn memory HEAD aborted the approved commit silently; every
`update-ref` failure, a held `HEAD.lock` included, read as "memory moved".

Held as low by default, for my human partner: `gitlore_cd_launch_repo` honours a
`CLAUDE_PROJECT_DIR` that a Vibe session started from a Claude Code shell
inherits, so push, merge and resolve act on the CC repo. Honouring it only when
the cwd is inside it would change the CC behaviour after a `cd` out of the
project.

Declined as low: the bookkeeping commit bypassing memory's commit hooks; a
failed `ls-remote` read as "no release tag"; the stale `_shim.sh` header; the
TODO entry over its cap (trimmed).

## Step 5, round 2: /code-review medium over 8be7fe6c..c7b2e07a

Accepted: a lock a concurrent commit holds while renaming its ref aborted the
approved commit; the bookkeeping `update-ref` now retries a lock error on
`gitlore_git`'s schedule. Round 1's empty-message guard is reverted:
`gitlore_bookkeeping_message` always prints its subject, so the guard could not
fire and its `|| exit 1` let a body failure abort the commit.

Declined as low: an unborn HEAD and a corrupt one both read as nothing to
record; the unborn-HEAD test calls the function rather than the commit script.

## Step 5, round 3: /code-review medium over c7b2e07a..1a169467

Six lows, all declined; the loop ends.
