# Hook-manager wiring — decision D25

The per-hook-manager `pre-push` wiring that step 13 of the install command
applies, the sentinel that records it, and what `SessionStart` does with that
sentinel. The install command itself, and why `SessionStart` runs nothing from
the sentinel (D45), are in [installation.md](installation.md); the wrapper the
wiring names is in [hook-wrappers.md](hook-wrappers.md).

- **D25** — direct wiring refuses rather than appends after an existing `exec`

---

## Hook Manager Support

**Sentinel file:** `.claude/gitlore-hook-setup` — tracked. Contains the hook
setup command or keyword (`lefthook install`, `npm install`,
`overcommit --install`, `direct`, or `manual`). `SessionStart` reads it on a
clone or a new machine: it re-runs the direct wiring for `direct`, and for a
hook-manager installer it prints the command for the user to run, never handing
the line to a shell (D45).

The detection script outputs structured results. Each hook manager has an
idempotent wiring step (uses marker comment `# gitlore: managed` to detect and
skip duplicates) and a sentinel command stored in `.claude/gitlore-hook-setup`
and read by SessionStart on clone or plugin reinstall.

**Detection precedence** (first match wins; multiple detections produce a
warning listing all found managers):

1. `.lefthook.yml` or `lefthook.yml` → Lefthook
2. `.husky/` directory → Husky (v7+)
3. `.overcommit.yml` or `.git/hooks/overcommit-hook` → Overcommit
4. Otherwise → None (direct)

The `direct` case is the default whenever no recognized manager is present —
whether the repo has a hand-rolled `.git/hooks/pre-push` (the direct installer
appends, coexisting) or no hooks at all. The shared `.git/hooks` dir exists in
every git repo, so direct wiring always works, and defaulting bare repos to it
makes the double-commit guarantee (FR8) active out of the box rather than
waiting on a manual copy-paste step. `manual` is **not auto-detected**: it stays
a valid sentinel a user can set by hand, and is emitted for the ambiguous
multi-manager case.

**Wiring** covers `pre-push` only: a memory commit is the agent's own act, so a
parent commit has no gitlore hook (D58). Every manager reaches the wrapper
through `$(git rev-parse --git-common-dir)/gitlore-pre-push` rather than a
literal path (D11), so what differs per manager is only how that command is
spelled and whether a shell expands it. The common dir holds no `pre-commit`
wrapper: every `SessionStart` deletes the exit-0 `gitlore-pre-commit` stub an
earlier install left there, once no `pre-commit` hook names it. The direct
wiring removes the `pre-commit` shim it once wrote, removes a `pre-commit` whose
whole content is the exec line the manual wiring once printed for pasting (an
optional first-line `#!` shebang, that line, an optional final newline, nothing
else), or strips the appended gitlore block from a hand-rolled one, leaving any
other `pre-commit` hook byte-for-byte alone.

*Lefthook* (`lefthook install`) — a `gitlore` command under `pre-push` in
`lefthook.yml`, `run: '$(git rev-parse --git-common-dir)/gitlore-pre-push'`.
Lefthook runs `run` through a shell, so the substitution expands at hook time.

*Husky* (`npm install`) — a guarded
`exec "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"` appended to
`.husky/pre-push`, created if missing. Husky runs the script via `sh`, so the
substitution expands. `npm install` wires husky v8 and v9 through the repo's
`prepare` script, which husky's own setup writes and which gitlore neither
checks nor sets; `npx husky` prints usage and wires nothing on v8. A sentinel
that still holds `npx husky` is recognized and gets the same `npm install`
advice.

*Overcommit* (`overcommit --install`) — a custom `gitlore` hook under `PrePush`
in `.overcommit.yml`. Overcommit's `command:` is an array exec'd
**directly, with no shell**, so the wrapper has to be reached through an
explicit one:

```yaml
command: ['sh','-c','exec "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"','gitlore']
```

The trailing `'gitlore'` sets `$0`, and overcommit appends the applicable files
as `$@`.

*None, i.e. direct* (sentinel `direct`, a keyword SessionStart interprets rather
than runs) — a shell stub at `git rev-parse --git-path hooks/pre-push` that
execs the wrapper. The hooks path is resolved with `--git-path`, not a literal
`.git/hooks/…`, so the `[ -f ]` test and the `cat >` survive the SessionStart
re-run in a linked worktree.

*Multiple managers, or a hand-set sentinel* (`manual`, also a keyword) — print a
copy-paste snippet and modify nothing. Reached only when detection is ambiguous
or a user sets the sentinel themselves.

**Sentinel handling in SessionStart:**

- `direct` → re-run the direct-wiring installer.
- `manual` → run nothing and print nothing, on either channel: it is the switch
  that stops the notices below (D45).
- An empty first line → run nothing; report on `systemMessage` that the sentinel
  records no wiring and that setting its first line to `manual` stops the
  notice.
- `lefthook install`, `npm install`, `overcommit --install` → run nothing; at
  every session start report on `systemMessage` the exact command for the user
  to run, the sentinel path, and that setting the sentinel's first line to
  `manual` stops the notice (D45). No check whether the hooks are wired. A
  legacy `npx husky` gets the notice advising `npm install`.
- Any other value → run nothing; report on `systemMessage` that the sentinel
  names an unrecognized command, that it was not run, that `SessionStart` runs
  no command from the file, and that setting its first line to `manual` stops
  the notice. It does not tell the user to run the line, which the clone chose
  (D45).

Idempotency: every wiring modification uses a detection marker
(`# gitlore: managed` or the format-appropriate equivalent). Re-applying is a
no-op.

## Decision — D25

Why direct wiring refuses rather than appends after an existing `exec`.

**D25 — Direct wiring refuses rather than appends after an existing `exec`**

`wire-direct.sh` appends its managed block to an existing `.git/hooks/<hook>`
file. `exec` replaces the process, so a pre-existing hook body that already ends
in `exec …` (e.g. `exec just precommit`) makes the appended gitlore block
unreachable dead code — the commit/push succeeds, the project's own gate runs,
and gitlore's sync silently never fires. No warning at install time or commit
time.

Detection is a heuristic, not a shell parse: any non-comment line whose first
token is `exec`. A false positive (an `exec` inside a string or a conditional
branch that never runs) costs a refused install, not a silent miss — the safer
direction, since the installer cannot assume it may rewrite or replace the
project's own hook body to interpose safely.

Resolution: refuse rather than append — print the conflicting file and the line
to interpose manually to stderr, exit 1. Consistent with `wire-lefthook.sh`'s
existing exit-1-when-unsafe precedent; both `scripts/install/run.sh` and the
`SessionStart` `direct` arm call `wire-direct.sh` unguarded under
`set -euo pipefail`, so the refusal aborts the caller instead of leaving a
half-wired repo. Considered and rejected: silently interposing the gitlore line
before the detected `exec` — the inserted line would itself need to avoid `exec`
(or it would swallow the *original* hook's tail instead), which means rewriting
the existing hook body's control flow rather than just appending, a rewrite too
surprising to do unprompted.
