# Agent instructions

@.claude/token-efficient.md

gitlore is a Claude Code plugin that makes Claude's auto-memory versioned,
shared and git-backed. `docs/design.md` is the living design doc and the
memory of the design — read it before touching anything structural, and
record decisions there rather than in a memory file. It is a hub: its
Architecture sections summarize, its Design Decisions section holds one
conclusion line per decision and every rejected alternative by name, except a
delegated cluster whose node opens with them, and the linked `docs/references/`
node holds the mechanism and the argument. Read the Design Decisions section
whole before weighing a new decision, and the opening of a node it delegates to.
Never make a claim about how something behaves from the hub — make it from the
node, and for a bug report from the script the node names.

## Working with my human partner

- A defect you have verified is not made someone else's call by who authored it.
  Flagging is not the cautious option when the fix is cheap and removes nothing.
- Match plan length to the work — a full spec is for real design decisions.

## Memory and commits

- `memory/` moves in lockstep with the parent: committed through the
  `gitlore:commit` skill, which runs `gitlore-commit` with the approved summary
  on stdin, before the root commit, which then records the gitlink the script
  staged; pushed alongside every parent push. Lockstep is `live` vs
  `origin/live` — the memory tree's `main` may legitimately sit ahead.
- A memory approval summary takes no conventional-commit prefix. Its format,
  one `== <store> ==` section per changed store, is in
  `skills/commit/SKILL.md`; get the user's approval of the summary, then pass it
  on `gitlore-commit`'s stdin through a quoted heredoc.

## Writing

- State current truth in the present tense. Don't frame text as a correction of
  a previous version — git history is the changelog. Commit messages excepted.
- `docs/design.md` follows the five-section living-doc structure.
- `docs/` holds what is true now — the living design and reference
  material. `plans/` at the repo root holds plans, specs and briefs, and
  the records and reports a `TODO.md` entry points at. A brief arriving
  from a session in *another* repository goes in `inbox/`, never the repo
  root, where it reads as a tracked project document.

## Testing

- Test the invocation path, not just the code: assert discovery and `[ -x ]`,
  and that `just test` actually reaches the suite. Green means nothing until you
  know what ran.
- `just format-docs` (first step of `precommit`) hard-wraps `docs/` and `plans/`
  with the rumdl pinned in `uv.lock`; `uv sync` once materializes `.venv/bin`,
  which `.envrc` puts on `PATH` — with PyYAML, so the scripts that parse YAML
  (`check-memory-hygiene.py`, `check-frontmatter.sh`) do not depend on the
  system python. A pin mismatch stops the recipe rather than
  wrapping.
- `just precommit` is the gate before every commit. One invocation (lint, the
  unit suite, the integration suite) runs ~9 minutes, past the Bash tool's
  10-minute foreground wait, so from an agent run it with
  `run_in_background: true` — a background task has no duration cap and runs
  across turns in the main session; the completion notification carries the
  verdict, and `CLAUDE_CODE_DISABLE_BG_SHELL_PRESSURE_REAP=1` in
  `.claude/settings.local.json` is what keeps it from being reaped mid-run.
  A subagent receives that notification too; one that idles on a watcher of
  its own has the verdict readable from the gates — `lint`, `test-unit`,
  `test-integration` and `check-distribution` each write one under
  `$(git rev-parse --git-path plugin-dev/gates)`, which resolves per worktree.
  A gate file holds a content hash of that recipe's declared inputs, so it is
  valid when re-hashing them reproduces it; mtime settles nothing, and an input
  edited mid-run leaves no pass recorded, saying so on stderr. `format-docs`,
  `check-refs`, `check-size`, `check-memory-hygiene.py`, `check-docs-links.py`
  and `check-version` run uncached and write no gate file, so four fresh gates
  are not a green `precommit`. Neither `ps` nor stdout settles a run either: a
  fresh Bash call
  cannot see another background task's processes, and `plugin-dev/run-bats.sh`
  buffers the whole suite into a log file.
  Only if the run dies, fall back to `just lint`, `just check-distribution`,
  `just test-integration` and `just test-unit` as separate sequential calls;
  each records its own sentinel — a killed run keeps whatever recipes
  finished, so only the missing ones need re-running. `just evals`
  drives the real claude CLI and costs time and money — run it explicitly, not
  as part of a release. `just release` depends on `prerelease`, which is just
  `precommit`. Mechanism in `docs/references/testing.md`.
- A changed script is exercised through bats fixtures in temp directories, by
  the main thread and by every dispatched agent, whose brief says so. The
  checkout's `memory/` is the live store and its tiers are shared with other
  repositories, so a `bin/gitlore-*` entry point, a `scripts/*.sh` or a hook
  run here from a working copy writes real data.
- macOS is a target: bash 3.2 and BSD `sed`/`mktemp`/`grep`/`find`/`stat`.
  `tests/helpers/bsd-stubs.bash` shadows a tool with its BSD-strict contract so
  a GNU-ism fails on Linux; `tests/bsd_portability.bats` holds the lock-ins.
- The gates run bats through the toolkit's `plugin-dev/run-bats.sh`, not bare
  `bats`: it shows only `not ok` blocks plus a pass/fail count, and keeps the
  full TAP stream in a tmp file it names when the run fails. Don't pipe raw
  `bats` output through `tail` — a run is hundreds of lines and a truncated
  tail can crop the one `not ok` line that matters. Invoke `bats` directly
  only when deliberately inspecting the full stream (e.g. debugging the
  wrapper itself).

@memory/ddaanet/shared-claude.md
