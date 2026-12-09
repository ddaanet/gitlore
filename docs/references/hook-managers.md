# Hook-manager wiring — decisions D25, D100, D102

The per-hook-manager `pre-push` wiring that step 13 of the install command
applies, the sentinel that records it, and what `SessionStart` does with that
sentinel. The install command itself, and why `SessionStart` runs nothing from
the sentinel (D45), are in [installation.md](installation.md); the wrapper the
wiring names is in [hook-wrappers.md](hook-wrappers.md).

- **D25** — direct and husky wiring refuse rather than append after an existing
  `exec`
- **D100** — direct and husky wiring save git's stdin at the top of an existing
  hook, so the user's body and the gitlore line both read it
- **D102** — lefthook and overcommit wiring merge their YAML config with python3
  and PyYAML, the only merge path

*Rejected:* leaving a user's hook alone and documenting that a body reading
stdin drains it · holding the saved stdin on a spare fd · mikefarah/yq as a
preferred YAML merger ahead of PyYAML.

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
`lefthook.yml`, `run: '$(git rev-parse --git-common-dir)/gitlore-pre-push'` with
`use_stdin: true`, without which lefthook hands the command no stdin and the
wrapper sees no pushed refs. Lefthook runs `run` through a shell, so the
substitution expands at hook time.

*Husky* (`npm install`) — a guarded
`exec "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"` appended to
`.husky/pre-push`, with the stdin block below; a missing file is created as the
bare stub. A body that already holds an `exec` line is refused, as in direct
wiring (D25). Husky runs the script via `sh`, so the substitution expands.
`npm install` wires husky v8 and v9 through the repo's `prepare` script, which
husky's own setup writes and which gitlore neither checks nor sets; `npx husky`
prints usage and wires nothing on v8. A sentinel that still holds `npx husky` is
recognized and gets the same `npm install` advice.

*Overcommit* (`overcommit --install`) — a custom `Gitlore` hook under `PrePush`
in `.overcommit.yml`: overcommit makes a hook name a Ruby constant, and
`gitlore` is not one, which fails every push. Overcommit's `command:` is an
array exec'd **directly, with no shell**, so the wrapper has to be reached
through an explicit one:

```yaml
command: ['sh','-c','exec "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"','gitlore']
```

The trailing `'gitlore'` sets `$0`; for `PrePush` overcommit appends the remote
name and url as `$@` and writes git's ref lines to the command's stdin.

Both YAML managers' configs are merged in place by python3 with PyYAML 5.1 or
later, the first with `dump`'s `sort_keys` (D102): `safe_load`, set the gitlore
entry, `dump`, then append the marker. The dump drops the file's own YAML
comments and keeps the key order; a key written with no value merges as an empty
mapping. The probe imports yaml and dumps with `sort_keys=False`, so a missing
or older PyYAML makes the script exit 1 naming it before the config is opened
for writing, which truncates it. `run.sh` makes the same check before its first
write, so an install on a lefthook or overcommit repo refuses with nothing
written rather than stopping half-done at the wiring step. A config already
carrying the marker skips the check there and in the script, so re-running
install on a wired repo needs no PyYAML.

*None, i.e. direct* (sentinel `direct`, a keyword SessionStart interprets rather
than runs) — a shell stub at `git rev-parse --git-path hooks/pre-push` that
execs the wrapper, or, when that hook exists, the exec line appended to it with
the stdin block below. The hooks path is resolved with `--git-path`, not a
literal `.git/hooks/…`, so the `[ -f ]` test and the `cat >` survive the
SessionStart re-run in a linked worktree.

*The stdin block* (direct and husky, D100) — inserted after an existing hook's
first-line `#!`, or at its top when there is none, from
`scripts/lib/hook-append.sh`. In POSIX `sh` it copies stdin to a `mktemp` file
whose path it keeps in `$gitlore_stdin`, sets an EXIT trap that removes it, and
reopens it on fd 0 for the user's body. The appended line reopens the file on
stdin, removes it and execs the wrapper, so the wrapper reads git's ref lines
from the start whatever fds the body opened or closed (`exec 9>lockfile` for a
`flock`), and no temp file survives a push the body accepts or rejects. Not
covered: a body that changes `$gitlore_stdin`, deletes the file, or replaces the
EXIT trap and then exits.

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

## Decisions — D25, D100, D102

Why direct and husky wiring refuse rather than append after an existing `exec`,
why an appended hook saves stdin first, and why YAML configs merge through
PyYAML alone.

**D25 — Direct and husky wiring refuse rather than append after an existing
`exec`**

`wire-direct.sh` appends its managed block to an existing `.git/hooks/<hook>`
file, and `wire-husky.sh` to an existing `.husky/pre-push`; both share the check
and the message in `scripts/lib/hook-append.sh`. `exec` replaces the process, so
a pre-existing hook body that already ends in `exec …` (e.g.
`exec just precommit`) makes the appended gitlore block unreachable dead code —
the commit/push succeeds, the project's own gate runs, and gitlore's sync
silently never fires. No warning at install time or commit time.

Detection is a heuristic, not a shell parse: any line whose first token is
`exec` and which names a command after its redirections. An `exec` made of
redirections alone (`exec 9>lock`, `exec </dev/tty`, `exec 1>&2`) changes the
shell's fds and returns, so the appended line still runs and the body is wired;
the lock idiom D100's stdin block is built to survive is one. The exemption
holds only while no command after a `;`, `&` or `|` on that line starts with
`exec` (`exec 9>lock && exec npm test` is refused), and a quoted redirect target
counts as one word, whatever separators it holds. A false positive (an `exec`
inside a string or a conditional branch that never runs, an unquoted redirect
target holding an escaped space) costs a refused install, not a silent miss —
the safer direction, since the installer cannot assume it may rewrite or replace
the project's own hook body to interpose safely.

Resolution: refuse rather than append — print the conflicting file and the line
to interpose manually to stderr, exit 1. Consistent with `wire-lefthook.sh`'s
existing exit-1-when-unsafe precedent; both `scripts/install/run.sh` and the
`SessionStart` `direct` arm call `wire-direct.sh` unguarded (`run.sh` does the
same for `wire-husky.sh`) under `set -euo pipefail`, so the refusal aborts the
caller instead of leaving a half-wired repo. Considered and rejected: silently
interposing the gitlore line before the detected `exec` — the inserted line
would itself need to avoid `exec` (or it would swallow the *original* hook's
tail instead), which means rewriting the existing hook body's control flow
rather than just appending, a rewrite too surprising to do unprompted.

**D100 — Direct and husky wiring save git's stdin at the top of an existing
hook**

Git hands `pre-push` its ref lines on stdin, and a user's hook body that reads
them (a `while read` loop) drains them before the appended gitlore line runs.
The wrapper then sees no pushed ref, and its pin and url checks skip without a
word. The inserted block keeps a copy for each reader, so the user's body runs
as before and the gitlore line gets the same lines. Leaving the user's file
alone and documenting the limitation was rejected: the failure is silent, and
the hooks that read stdin are the ones that care about what is pushed. A hook
already carrying the appended line without the block is not upgraded.

**D102 — Lefthook and overcommit wiring merge YAML through python3 and PyYAML
only**

A naive append of a second top-level key would be silently discarded by the
manager's YAML loader, so `wire-lefthook.sh` and `wire-overcommit.sh` parse and
rewrite the config. One merger, not a preferred one with a fallback: with a
second tool tried first, whichever is on the test machine's PATH is the only
branch the suite exercises, and testing both would make that tool a third
mandatory test dependency beside lefthook and overcommit (D101). PyYAML is
already a dev dependency for the hygiene gate, so the one path is the tested
one. For a user of either manager it is a runtime dependency, the one exception
to D22's bash, git and jq install surface; install checks for it, at 5.1 or
later, up front.

## Rejected alternatives

**Leaving a user's hook alone and documenting the stdin limitation.** The
drained check skips silently (D100).

**Holding the saved stdin on a spare fd.** A user's body may reopen or close any
fd (`exec 9>lockfile; flock 9`), and the gitlore line would then read whatever
the body left there, so the check skips silently again (D100). The block keeps
the temp file's path instead.

**mikefarah/yq as a preferred YAML merger ahead of PyYAML.** On a machine with
it on PATH the suite tests only the yq branch, on one without only the PyYAML
branch; covering both makes yq a mandatory test tool (D102).
