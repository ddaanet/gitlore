# Memory redirect — decisions D10, D68

The launcher shim that points Claude Code's auto-memory at the repo's `memory/`
store, and the two places it can be installed from. Part of the install and
launch mechanism in [installation.md](installation.md).

- **D10** — the memory redirect is a launch-time `--settings` shim, not project
  settings
- **D68** — the shim injects only the memory submodule's own path; a refusal is
  one stderr line, then claude launches unredirected

---

## Memory Redirect Launcher

Claude Code's native auto-memory writes to
`~/.claude/projects/<sanitized-cwd>/memory/` unless `autoMemoryDirectory` is set
in an honored settings tier. Project settings honor only an absolute value,
fixed at launch, so the redirect is injected at launch through the `--settings`
flag (D10). The launcher is a thin `claude` shim that injects it transparently —
the user keeps typing `claude`, and memory lands in the submodule.

**One shim, two placements.** The shim body is identical in both modes; only how
it lands on `PATH` differs. It is `#!/usr/bin/env sh`:

```sh
#!/usr/bin/env sh
# export PATH without my own directory; real = the next `claude` on it, or
# exit 127 (see "Real-claude resolution" below)

# already injected upstream? pass through (anti-double-inject)
[ -n "$GITLORE_LAUNCHED" ] && exec "$real" "$@"

# a verb that opens no session: exec "$real" "$@" (see "Verbs passed through" below)

# Remote Control (remote-control|rc|remote|sync|bridge): rc=$1, or exec "$real"
# "$@" when the user passes a --settings of their own

# in a gitlore-enabled repo? cheap git checks first, so jq only runs for actual gitlore repos
root=$(git rev-parse --show-toplevel 2>/dev/null)
[ -n "$root" ] || exec "$real" "$@"                               # not in a repo → passthrough
mempath=$(git config --file "$root/.gitmodules" submodule.gitlore-memory.path)
[ -n "$mempath" ] || exec "$real" "$@"                            # no gitlore submodule → passthrough
[ "$(jq -r '.gitlore.enabled // false' "$root/.claude/settings.json" 2>/dev/null)" = true ] \
  || exec "$real" "$@"                                            # submodule present but disabled → passthrough

# containment (see "Memory-path containment" below; full text in
# scripts/install/launcher-shim): control characters, then lexical, then
# physical, then the gitlink — any failure prints one line and execs "$real" "$@"

# in the settings too: a background session's environment is the daemon's
json=$(jq -nc --arg p "$root/$mempath" '{autoMemoryDirectory:$p,env:{GITLORE_LAUNCHED:"1"}}')
# Remote Control: $json goes to a file, then set -- "$rc" --settings "$file" "$@"
# every other launch: set -- --settings "$json" "$@"
export GITLORE_LAUNCHED=1
exec "$real" "$@"
```

- **Real-claude resolution.** The shim removes every entry that is its own
  directory from `PATH`, exports the rest as it was, and runs the next `claude`
  on it, redirected or not. That is normally Claude Code's own version-selector
  launcher (`~/.local/bin/claude`), so version selection is preserved. Each
  entry is compared in physical form, since a raw comparison misses a `//` or a
  symlink. A second copy, or another `claude` wrapper, is run in its turn and
  cannot find this copy again, so the chain ends. An empty entry never means the
  launch directory, which a checkout controls. Residual: copies up to 0.16.2 run
  the next `claude` on the full `PATH`, so two of them ahead of the real one
  loop forever, wherever a current copy sits.
- **Nested launches.** A session and everything below it inherits the `PATH`
  without the shim, so a `claude` run there reaches the shim only if a shell rc
  or direnv puts it back. Below an unredirected launch (a verb that opens no
  session, a session outside a gitlore repo) the sentinel is unset, so
  `SessionStart` warns. Below a redirected one the sentinel is inherited,
  foreground or background: no redirect even with the shim on `PATH`, and no
  warning.
- **`GITLORE_LAUNCHED` sentinel.** Set before exec, for two uses: (a) with both
  placements on `PATH`, the first copy runs the second, which sees the sentinel
  and passes through; (b) lets `SessionStart` detect a plain `claude` launch
  (sentinel unset) and warn loudly instead of silently stranding memory. It is
  also set through `env` in the injected settings, because a background session
  takes its environment from the daemon, and a daemon started by `respawn` or
  `attach` from a plain terminal has no sentinel. The session's `--settings`
  persists across a respawn, so the sentinel travels with the redirect it
  reports (run on CC 2.1.335).
- **Verbs passed through.** `claude plugin test` refuses any option before
  `plugin`, and the background-session verbs (`attach`, `logs`, `stop`, `kill`,
  `rm`, `respawn`, `daemon`) are dispatched in full only as the first argument
  (CC 2.1.334). None opens a session in the launch directory for the user
  (`plugin eval` runs its own test children), so the shim execs the real
  `claude` with the arguments unchanged and `GITLORE_LAUNCHED` unset, since the
  sentinel says a launch was redirected. The match is on the whole first
  argument, so a prompt that opens with such a word is injected, and so is a
  verb behind an option. A verb not in the list is injected: one that must come
  first then refuses the leading `--settings`, or has its name read as a prompt,
  until it is added. A list of session launches would strand memory instead.
  `agents` stays injected, because it applies `--settings` to the sessions it
  dispatches.
- **Remote Control takes a file after the verb.** `claude remote-control` and
  its aliases `rc`, `remote`, `sync` and `bridge` refuse an option before the
  verb and an inline JSON value after it, so the shim writes the same JSON to
  `gitlore-launch-settings.json` in the worktree's own git directory and passes
  `--settings <file>` right after the verb. The server records the file's path
  and content hash at start, and a session refuses to start when they differ.
  Both are therefore the same on every launch from one worktree, and the file is
  put in place by a rename, so a second launch leaves a running server's
  sessions able to start. A write that fails is one `gitlore:` line on stderr
  and an unredirected launch. A `--settings` the user passes goes through
  unchanged with no redirect and the sentinel unset, so `SessionStart` warns.
  Costs of any `--settings` there: sessions started from a claude.ai project
  lose auto-compact and the auto-mode default, and a session in a picked
  sub-folder is refused when the shared folder has deny rules, ask rules or
  sandbox settings to pass on. That refusal advises moving the file's content to
  `~/.claude/settings.json`, which would redirect every project's memory here:
  don't. Residual: `--spawn=worktree` sessions get the launch worktree's memory
  path, and the sentinel with it, so `SessionStart` gives no launcher warning.
  Run on CC 2.1.335: a session started from claude.ai saved its memory to the
  repo and had the sentinel. The file check and the costs are read in its help
  text and bundle.
- **Path built with `jq`.** Handles spaces/quoting safely; computed at runtime
  so committed shims stay portable across clones. `--settings` loads an
  *additional* settings tier (`flagSettings`), so only `autoMemoryDirectory` and
  the sentinel's `env` entry are overridden; all other settings still resolve
  from their normal tiers.
- **Memory-path containment.** `mempath` and `gitlore.enabled` both come from
  files the checkout controls, and the redirect gives `mempath` the standing of
  a value the user typed — and Claude Code auto-allows writes under
  `autoMemoryDirectory`, so a memory directory of `.claude` would let a session
  rewrite its own hooks unprompted. The shim therefore injects only the memory
  submodule's own path: strictly inside the repo, outside its control
  directories — `.git`, `.gitlore`, and `.claude` except `.claude/memory`, the
  documented alternative layout (design.md, Memory Submodule).
  `git config --file` returns a `.gitmodules` path verbatim — `../x`, `a/../..`
  and `/etc/x` alike; git's own `..` rejection applies when it adds a submodule,
  not on a read. Claude Code then takes any absolute path, normalizes its `..`
  away, and neither resolves symlinks nor compares it with the project (read in
  the CC 2.1.310 resolver). The checks run cheapest first. A path with a control
  character is refused without being shown, since the refusal line reaches the
  terminal; every other refusal prints the path with `printf '%s'`. Then
  lexical, because before `git submodule update --init` the memory directory
  does not exist and the shim still injects it: an absolute `mempath` is
  refused, and so is any `..` or `.` *component* — matched as `/../` or `/./` in
  `/$mempath/`, so a name such as `my..memory` passes — and any `.git` or
  `.gitlore` component, and any `.claude` component not followed directly by
  `memory` — so `.claude/memory` passes while `.claude` itself and
  `.claude/skills`, `commands`, `agents` or `hooks`, which Claude Code loads, do
  not. All compared case-insensitively, because macOS filesystems are. Then
  physical: the nearest existing directory on the memory path (the memory
  directory itself once initialised) is resolved with `cd … && pwd -P` and must
  sit under the physical root; that resolved directory plus the part of the path
  not created yet must not be the root itself and must pass the same
  control-directory rule. That catches a symlinked memory directory and a
  symlinked parent that a not-yet-created memory directory would land under. A
  symlink met on the way up that names no directory is refused outright. Last,
  the one git call: `git ls-files -s` on the literal path must return only
  mode-160000 gitlink entries for exactly `mempath` — one, or one per stage
  while a parent merge leaves the gitlink unmerged, which is when the user
  launches claude to resolve it. A fresh clone has the gitlink before the
  submodule is initialised, so the uninitialised case still injects, while a
  plain directory, a non-normalized spelling (`./memory`, `memory/`) and any
  path git refuses to index are refused, as is a path holding `"` or `\`, which
  git C-quotes in that output whatever `core.quotePath` says. A refusal is the
  one non-silent passthrough: one `gitlore:` line on stderr names the path and
  the reason, then the real `claude` runs with the original arguments, no
  `--settings` and `GITLORE_LAUNCHED` unset — so the `SessionStart` guard also
  reports the unredirected launch. With both placements on `PATH`, each prints
  the line.

**Placement A — repo-local, direnv (default).** `/gitlore:install` emits two
**committed** files: `.gitlore/bin/claude` (the shim) and `.envrc`. The `.envrc`
puts `.gitlore/bin` at the **front** of `$PATH` so the shim shadows the real
`claude`, which is what direnv's `PATH_add .gitlore/bin` does. A fresh `.envrc`
gets `source_up_if_exists` as its first line so parent-directory configs are
inherited. With an existing `.envrc`, direnv evaluates top-to-bottom and each
`PATH_add` prepends, so the *last* one wins the front slot — gitlore's line is
inserted after any pre-existing `PATH_add` (idempotent no-op if already
present). After a one-time `direnv allow` the shim is on `PATH` inside the repo
tree only, subdirectories included, and both files travel with the repo. The
path is namespaced under `.gitlore/bin/` to avoid colliding with a project's own
`bin/`.

**Placement B — global shim, no-direnv fallback (automatic).** When direnv is
not found during install, `run.sh` runs `scripts/install/global-shim.sh`, which
drops the *same shim* at `~/.gitlore/bin/claude` and **prints** (does not
auto-append) the one `PATH` line for the user's shell rc (e.g.
`set -gx PATH ~/.gitlore/bin $PATH` for fish). Per-repo installs never touch it
otherwise. The gitlore-repo detection is generic, so this one shim
auto-activates in any gitlore repo and no-ops everywhere else. It covers users
without direnv, and launches from outside an allowed directory.

**Refreshing a placed shim.** Both placements are copies of
`scripts/install/launcher-shim`, and nothing rewrites them on a plugin update or
at session start, so an old copy keeps the residual above. Re-running
`/gitlore:install` from the main worktree root is the refresh path: the install
is idempotent, `emit-launcher.sh` overwrites `.gitlore/bin/claude` and stages it
for the user to commit, and on a machine without direnv `global-shim.sh`
overwrites `~/.gitlore/bin/claude`. A global shim on a machine that has since
gained direnv is not rewritten by the install;
`CLAUDE_PLUGIN_ROOT=<plugin dir> bash <plugin dir>/scripts/install/global-shim.sh`
rewrites it directly.

**D10 — Memory redirect via a launch-time `--settings` shim, not project
settings**

Verified against CC 2.1.310, an absolute `autoMemoryDirectory` in
`.claude/settings.json` or `.claude/settings.local.json` is honored; a relative
value (`mem`, `./mem`) is silently discarded, with no diagnostic, and memory
lands in the default `~/.claude/projects/<sanitized-cwd>/memory/` dir. The value
is fixed at launch: one written during a session (by a `SessionStart` hook, say)
redirects the next launch, not that session. CC applies no containment to a
project-set path and auto-allows writes there; the trust dialog is the boundary,
as for project hooks.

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
Launcher). This keeps the value proposition intact — the user invokes Claude
Code normally and uses its *native* auto-memory; only the storage directory is
redirected, with no cowork semantics.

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
launches unredirected. The mechanism is the *Memory-path containment* bullet
above, and the shim body is `scripts/install/launcher-shim`.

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

**Merging the user's `--settings` into Remote Control's file.** Keeps the
redirect, but the shim would have to parse Remote Control's options and read the
user's file.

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
