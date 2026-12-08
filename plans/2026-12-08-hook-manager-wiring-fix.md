# Hook-manager wiring fix — 2026-12-08

Fixes the two defects in `plans/2026-12-08-hook-manager-stdin-probe.md`.
Decisions taken with my human partner on 2026-12-08:

- No lefthook or overcommit install exists anywhere, so neither fix migrates a
  config that already carries `# gitlore: managed`.
- Direct and husky wiring save git's stdin at the top of an existing hook so
  both the user's body and the gitlore line read it. Rejected: leaving the
  user's file alone and documenting the limitation.
- Tests that run real lefthook and overcommit are mandatory in every run: a
  missing tool fails the suite with its install remedy, never skips. Rejected:
  skipping when a tool is absent; skipping in `just test` but requiring it in
  `just precommit`. The alternative my human partner named to mandatory tests is
  dropping explicit lefthook and overcommit support.

## Contracts

1. `scripts/hook-manager/wire-lefthook.sh` — both branches (yq, python) write
   `use_stdin: true` beside `run` on `pre-push.commands.gitlore`.
2. `scripts/hook-manager/wire-overcommit.sh` — both branches name the hook
   `Gitlore` (overcommit makes the name a Ruby constant).
3. `wire-direct.sh` and `wire-husky.sh` — when appending to a hook file, also
   insert a POSIX `sh` block right after a first-line `#!` (at the top when
   there is none), carrying the `# gitlore: managed` marker, which saves stdin
   to a `mktemp` file, opens it on fd 0 and on a spare fd, and removes the file;
   the appended exec line takes its stdin from the spare fd. No temp file
   survives the hook. A stub gitlore creates whole needs no block. D25's refusal
   on an existing `exec` stands. The two scripts share the block text rather
   than spelling it twice, if a shared location fits their existing layout.
4. Tests — real pushes in temp fixtures through each wiring, the wrapper at
   `$(git rev-parse --git-common-dir)/gitlore-pre-push` replaced by a stub that
   records its stdin: lefthook and overcommit deliver git's ref line; direct and
   husky deliver it to both a stdin-draining user body (`while read` loop) and
   the gitlore line. Each would fail on today's scripts. A missing `lefthook` or
   `overcommit` fails the test with its install command.
5. `justfile` — `PLUGIN_DEV_GATE_TOOLS` gains `lefthook version` and
   `overcommit --version`; `tools/test-macos.sh` borrows both back onto `PATH`.
6. Docs — `docs/references/installation.md` per-manager wiring text (lefthook
   `use_stdin`, overcommit `Gitlore` and its argv being remote name and url, the
   direct and husky stdin block), the two decisions as D100 and D101 in the form
   the decisions index and its nodes use, `docs/references/testing.md` and any
   contributor prerequisites list for the new required tools.

Out of scope: upgrading a direct or husky hook already carrying the appended
gitlore line without the stdin block.
