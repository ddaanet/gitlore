# Memory redirect rationale — decisions D10, D68

Why the launcher shim exists and what it refuses, and every alternative ruled
out. The shim body, its placements and the *Memory Redirect Launcher* and
*Memory-path containment* sections these texts cite are in
[memory-redirect.md](memory-redirect.md).

- **D10** — the redirect is a launch-time `--settings` shim, not a project
  setting; a verb that opens no session passes through, Remote Control gets the
  settings as a file after its verb, and a launch given the user's own
  `--settings` passes through unredirected, because only the last counts
- **D68** — the shim injects only the memory submodule's own path, refusing
  cheapest first: a control character (the path unshown); an absolute path; a
  `..` or `.` component; a `.git` or `.gitlore` component, or a `.claude`
  component not followed directly by `memory`, all case-insensitive; a nearest
  existing ancestor that does not resolve under the physical root, or whose
  resolved path plus the part not yet created is the root or breaks the same
  control-directory rule; a path the index does not hold only as mode-160000
  entries, at any stage. A refusal is one stderr line, then claude launches
  unredirected

*Rejected:* `autoMemoryDirectory` in project settings · the same key in global
`~/.claude/settings.json` · `CLAUDE_COWORK_MEMORY_PATH_OVERRIDE` via `.envrc` ·
an explicit `gitlore` launch command instead of shadowing `claude` · a
lookup-only strip · header recognition · a forward-only search · injecting after
the subcommand · Remote Control's settings file in a temp directory or
`~/.gitlore/` · merging the user's `--settings` into the redirect ·
canonicalizing the memory directory alone · a `*..*` glob for traversal · a
silent passthrough on refusal · patching a consumer's generated copy ·
containment under the root as the whole test · refusing every `.claude`
component · requiring exactly one index entry · reading the gitlink from `HEAD`
instead of the index.

---

**D10 — Memory redirect via a launch-time `--settings` shim, not project
settings**

Verified against CC 2.1.310, an absolute `autoMemoryDirectory` in
`.claude/settings.json` or `.claude/settings.local.json` is honored; a relative
value (`mem`, `./mem`) is silently discarded, with no diagnostic, and memory
lands in the default
`${CLAUDE_CONFIG_DIR:-~/.claude}/projects/<sanitized-cwd>/memory/` dir. The
value is fixed at launch: one written during a session (by a `SessionStart`
hook, say) redirects the next launch, not that session. CC applies no
containment to a project-set path and auto-allows writes there; the trust dialog
is the boundary, as for project hooks.

A checked-in `.claude/settings.json` cannot carry a path valid on every clone,
since only an absolute value works. The untracked `.claude/settings.local.json`
could, but gitlore would have to write it from `SessionStart` for a fresh clone
or new worktree, and that session stays unredirected until a restart; each
linked worktree needs its own file, and the containment check (D68) moves from
each launch to wherever gitlore writes it. A launch-time value is the only one
that redirects the session that sets it (Rejected Alternatives). The global
tiers (`userSettings`, `policySettings`) redirect every project; the per-launch
tier (`flagSettings`, via `--settings`) is the one that is both per-project and
in force from the first session. A thin `claude` shim injects
`--settings '{"autoMemoryDirectory":…}'` transparently (see Memory Redirect
Launcher in [memory-redirect.md](memory-redirect.md)). This keeps the value
proposition intact — the user invokes Claude Code normally and uses its *native*
auto-memory; only the storage directory is redirected, with no cowork semantics.

Because an unredirected launch strands memory silently, the `SessionStart`
launcher guard (sentinel `GITLORE_LAUNCHED`) detects one and warns.

**D68 — The shim injects only the memory submodule's own path**

`.gitmodules` and `gitlore.enabled` come from the checkout, and Claude Code
auto-allows writes under `autoMemoryDirectory`, so the shim redirects only to
the memory submodule and refuses, cheapest first: a control character, the path
unshown; an absolute path; a `..` or `.` component; a `.git` or `.gitlore`
component, or a `.claude` component not followed directly by `memory`, all
case-insensitive; a nearest existing ancestor that does not resolve under the
physical root, or whose resolved path plus the part not yet created is the root
or breaks the same control-directory rule; a path the index does not hold only
as mode-160000 entries, at any stage. A refusal is one stderr line, then claude
launches unredirected. The mechanism is the *Memory-path containment* bullet in
[memory-redirect.md](memory-redirect.md), and the shim body is
`scripts/install/launcher-shim`.

## Rejected alternatives

**`autoMemoryDirectory` in `.claude/settings.json` or
`.claude/settings.local.json`.** A relative value is silently discarded, so the
shared file cannot carry it. The local file can carry an absolute one, but a
value written from `SessionStart` takes effect only on the next launch, leaving
the first session of every fresh clone or worktree unredirected (D10).

**`autoMemoryDirectory` in global `~/.claude/settings.json`.** Honoured, but
global: every project's auto-memory would redirect into one repo's submodule.

**`CLAUDE_COWORK_MEMORY_PATH_OVERRIDE` via `.envrc`.** Highest precedence and
per-project scopable, but it carries cowork semantics — it disables the native
memory-write auto-allow and can inject cowork guidelines into the system prompt.
`--settings` feeds the identical setting with none of that (D10).

**An explicit `gitlore` launch command instead of shadowing `claude`.** Breaks
the value proposition: users would have to remember a new command. The shim
keeps them typing `claude`.

**Injecting after the subcommand.** `claude plugin test --settings …` exits 1
with `unknown option`, so the moved flag breaks the same command.

**Stripping the shim's own directory for the lookup only.** With the full `PATH`
passed on, a second copy finds the first again and the launch never ends.

**Recognising a launcher by its header line, to skip it.** Another wrapper ahead
of the shim has no such header, so the two loop.

**Searching only after the shim's own last `PATH` entry.** Ends that chain, but
misses a real `claude` ahead of that entry: a nested fish shell that prepends
the shim's directory again, or a shim run by absolute path, exits 127.

**Remote Control's settings file in a temp directory or `~/.gitlore/`.** A
cleaned temp directory stops a long-running server from starting sessions, and a
home directory needs a name per worktree and a cleanup. The git directory is
already per worktree and goes away with it.

**Merging the user's `--settings` into the redirect.** Keeps the redirect, but
the shim would have to parse the launch's options and read the user's file or
JSON, and for Remote Control write it into the settings file. A launch with a
`--settings` of the user's own passes through instead.

**Containment by canonicalizing the memory directory alone.** `cd` fails before
the submodule is initialised, so the shim would either pass through — silently
disabling the redirect on every fresh clone — or skip the check. The lexical
checks hold without the directory, and the physical check runs on its nearest
existing ancestor.

**Containment under the root as the whole test.** Inside the repo is not
harmless: the root itself, `.git`, `.claude` and `.gitlore` all sit under it,
and auto-allowed writes there reach hooks and settings. The gitlink requirement
pins the path to the submodule, and the component checks cover the spellings git
would index.

**Refusing every `.claude` component.** Refuses the documented `.claude/memory`
layout. Writes auto-allowed under `.claude/memory/` reach nothing Claude Code
loads; only `.claude` itself and its other directories do.

**Requiring exactly one index entry.** Refuses the unmerged gitlink a parent
merge conflict leaves, one entry per stage, just when the user opens a session
to resolve it.

**Reading the gitlink from `HEAD` instead of the index.** A cloned repository
controls `HEAD` exactly as it controls the index: a clone's index is `HEAD`'s,
and after that only git commands the user runs write it, gitlore's included, a
conflicted merge included, whose incoming stage comes from a branch the user
chose to merge. So `HEAD` refuses nothing hostile the index admits, and it
refuses two legitimate states: the window between `/gitlore:install` and the
commit that records the gitlink, and a merge conflict whose gitlink only the
incoming side holds.

**A `*..*` glob for traversal.** Rejects legitimate names such as `my..memory`
and adds nothing the component match does not already catch.

**A silent passthrough on refusal.** The shim is quiet on the common misses, but
a refusal is not a miss: the user's memory goes unredirected because of what the
checkout says, and they should learn why.

**Patching a consumer's generated `.gitlore/bin/claude`.** It drifts from the
plugin's source and leaves every other consumer exposed; the fix lives in
`scripts/install/launcher-shim` and reaches consumers through a re-install.
