# Agent-wired pre-push hook — 2026-12-09

Replaces the per-manager wiring scripts with a contract the install command
gives the agent and a verifier that proves the result. Decisions taken with my
human partner on 2026-12-09:

- Drop all hook-manager wiring: `scripts/hook-manager/` (detect, wire-direct,
  wire-husky, wire-lefthook, wire-overcommit, wire-manual),
  `scripts/lib/hook-append.sh`, and decisions D25, D100, D101, D102.
- The install agent wires the user's hook system itself, from a contract: the
  gate command and what it expects on stdin.
- One verifier, `gitlore-verify-hook`, checks the outcome of a real push. It
  replaces D25's refusal, which had to anticipate every body shape (`exec`,
  `exit`, functions, conditionals) and could not.
- No `wire-direct` replacement for a repo with no hook: the agent writes that
  hook and the verifier checks it.

Why: the `exec` heuristic drew a new finding every review round
(`exec 9>lock && exec npm test`, a trailing `exit 0`, an `exec` inside a
function, `npx lint-staged && exec npm test`), and the failure is silent: the
push passes and memory never publishes. A verifier tests what a push does, for
every shape. Rejected: wrapping an existing body in a subshell
(`( body ) || exit $?`), which rewrites the user's control flow and changes the
meaning of an `exit 0` that meant "skip the rest".

## Contract the agent receives

- **Gate command:** `"$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"`,
  the wrapper `SessionStart` writes (`docs/references/hook-wrappers.md`). Verify
  at step 2 that the wrapper forwards both arguments.
- **Stdin:** git's pre-push ref lines, unread by anything before the gate runs
  and passed to the gate whole. A user body that reads stdin saves it first; the
  agent decides how.
- **Reachability:** the gate runs on every push; no `exit` or `exec` in the
  user's body precedes it on any path.
- **Done:** `gitlore-verify-hook` exits 0. The agent loops until it does.

## Steps

Each step is one commit, gated by `just precommit`, then a
`/code-review medium`. Step 1 is red/green; 1 and 2 add, 3 to 5 delete.

1. **Verifier.** `scripts/git-hooks/pre-push` honours
   `GITLORE_VERIFY_HOOK=<file>` before doing anything else: it copies its stdin
   and argv to the file and exits 0. `bin/gitlore-verify-hook` creates a temp
   bare remote, pushes a throwaway ref of HEAD from the current repo through
   whatever hooks the repo really runs, with the variable set, deletes the temp
   remote, and asserts the file holds the pushed ref line. Exit 0 and a one-line
   list of what passed, or non-zero naming which of "hook never ran", "gitlore
   line not reached", "stdin empty" failed. Bats fixtures in temp dirs: no hook;
   wired direct hook; body with an `exit 0` before the line; body that drains
   stdin; body that execs; a `core.hooksPath` hook; a linked worktree. The
   user's own hooks run for real during the probe push; the install text says
   so.
2. **Install command.** `commands/install.md` step 3 replaces the wiring step
   with the contract above, and `scripts/install/run.sh` stops detecting, wiring
   and writing the sentinel. Update `docs/references/installation.md` step 13.
3. **SessionStart.** Remove the `.claude/gitlore-hook-setup` block in
   `scripts/cc-hooks/session-start.sh` and its tests. Open: whether a fresh
   clone with an untracked hook gets any notice. Default none;
   `/gitlore:install` re-run is the repair. Revisit when a recorded case shows a
   clone unwired.
4. **Delete.** `scripts/hook-manager/`, `scripts/lib/hook-append.sh`,
   `tests/hook_manager_*.bats`, the sentinel-reading tests, the lefthook and
   overcommit tool setup behind D101, the `python3`/PyYAML notes in `justfile`
   and `pyproject.toml` and the `pyyaml` dev dependency if nothing else uses it
   (grep first), the `wire-direct` mention in `scripts/emit-wrappers.sh` and
   `docs/references/memory-commit-ownership.md`. File-size caps and `check-refs`
   settle the rest.
5. **Docs.** Delete `docs/references/hook-managers.md`. `docs/decisions.md`
   supersedes D25, D100, D101, D102 with one new decision (agent-wired hook,
   verified by outcome) listing the rejected alternatives by name: per-manager
   wiring scripts, refusing by `exec` heuristic, a subshell wrap of the body.
   Update `docs/design.md` and, under `docs/references/`, `configuration.md`,
   `session.md`, `workflows.md`, `testing.md`, `commit-gate.md` and
   `installation.md`.

## Existing installs

Nothing migrates. The wrapper is unchanged, so wired hooks keep working;
`# gitlore: managed` lines and a tracked `.claude/gitlore-hook-setup` sit inert.

## Open

- A stale sentinel in a user's repo: `SessionStart` ignores it after step 3.
  Left in place; no cleanup unless a case shows confusion.
- Release: the change is release-worthy; it rides `edify:release`, not a bare
  push.
