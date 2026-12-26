# gitlore

A plugin for Claude Code and Mistral Vibe that makes Claude's auto-memory
versioned, shared, and git-backed.

## Install

Add the marketplace, install the plugin, then run the per-repo setup:

    /plugin marketplace add ddaanet/claude-plugins
    /plugin install gitlore@ddaanet

Then, in your project repo with Claude Code running:

    /gitlore:install

You'll be asked for a memory subpath (default `memory`). A memory remote is
created only if the parent repo has a remote, and that step uses `gh` when
available.

After `/gitlore:install`, the launcher in `.gitlore/bin/claude` is activated
automatically: direnv is approved if available, otherwise a global shim is installed
under `~/.gitlore/bin/` and install prints the one-line `PATH` addition to add to
your shell rc. Either way, Claude Code's auto-memory redirects into the submodule on
the next session.

Install also wires the repository's `pre-push` hook to run gitlore's gate, which
publishes memory with each parent push:

    "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"

Each clone needs that wiring: re-run `/gitlore:install` in a new one.
`gitlore-verify-hook` checks it by pushing a throwaway ref to a temporary
remote: the hook must run, reach the gate, and give it the pushed ref line on
stdin.

## Mistral Vibe

The skills also run under [Mistral Vibe](https://mistral.ai) as a native plugin.
From the root of the project to wire, run the install script by its path in a
gitlore checkout:

    /path/to/gitlore/scripts/vibe/install.sh

installs the plugin at `~/.vibe/plugins/gitlore` (`$VIBE_HOME` is honored) as a
clone of the newest `dist-vX.Y.Z` release snapshot, and wires the current
repository for Vibe sessions: the memory store path in one line that
replaces itself at the end of `AGENTS.md`, the sandbox-mask excludes, the
gitlore hook directory, and a managed hook block in `.vibe/hooks.toml` —
per-tool-call index sync and composition for memory-file edits, and a
once-per-episode upgrade notice when the installed snapshot changes
mid-session. Add `--user` to wire the hooks
machine-wide into `$VIBE_HOME/hooks.toml` instead of in this repository; an
install leaves the other scope's block as it is. Update with
`/path/to/gitlore/scripts/vibe/install.sh --tag dist-vX.Y.Z`; relaunch a live
session with `vibe -c` afterwards, which resumes it. On a clone made without
`--recurse-submodules` the install refuses until
`git submodule update --init` has checked the memory store out.

The Vibe install does not wire the parent's `pre-push` hook. In each clone, from
the repository root, write the gate wrapper:

    bash ~/.vibe/plugins/gitlore/scripts/emit-wrappers.sh

Then add the gate command to the `pre-push` hook (with a shebang and the execute
bit, if the hook is new):

    "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"

The gate must be reached on every push, with git's stdin whole, and its failure
must fail the hook. If anything else runs in the hook, save stdin to a file and
redirect it into each command. If the hook lives outside the repository (a global
`core.hooksPath`), the line runs for every repository on the machine and fails
pushes where the wrapper is absent. Check with
`bash ~/.vibe/plugins/gitlore/bin/gitlore-verify-hook`.

Vibe has no session start and no launcher, so there post-batch index
composition and the worktree-drift guard have no subject. Vibe
preloads no memory index: the first `/gitlore:recall` in a session reads it.
No wiring briefs a Vibe subagent with the store path: a dispatch travels as
`agents.spawn`, which hooks observe but cannot rewrite, and the child is its own
session that reads the repository's `AGENTS.md` itself — the
store line in `AGENTS.md` is the channel that reaches it, and a dispatch brief
needing recall carries the line. Everything else behaves as documented above.

## Requirements

- `bash` ≥ 3.2 for the shipped scripts.
- `git` 2.29 or later (`fetch --no-write-fetch-head`).
- `jq`

## Development

The [design document](https://github.com/ddaanet/gitlore/blob/main/docs/design.md)
and its nodes hold the design, including the test suite and the commit gate
for working on gitlore itself.

## Status

Usable and dogfooded daily on the author's own repositories.

## Tiers

A **tier** is a memory store shared across repos — a submodule mounted inside
this repo's memory submodule. Facts that hold for every project in an org live
there once instead of being duplicated per repo.

    /gitlore:add-tier

Mounts an existing tier, or creates one. A mounted tier is dormant until it is
listed in `memory/.gitlore-tiers` — one name per line, file order is precedence.
Listing it composes its pointer lines into the root index.

The command runs `gitlore-add-tier`, which clones the tier over the network,
lists it last in `memory/.gitlore-tiers`, composes the root index and reports its
size. On a clean memory store it commits the mount itself; when the store holds
uncommitted work, the mount stays staged for the next memory commit.

A memory commit writes no index. If an edit leaves the composed index stale it
stops and names `gitlore-compose`, which writes the composed tier indexes into
the memory store and prints a `composed <file>` line for each one it wrote.

## Publishing and taking

    /gitlore:push

Publishes committed memory and every mounted tier to their own remotes, with no
parent push. Memory `live` advances locally on every memory commit and reaches
its remote when a `git push` of the parent runs the pre-push hook; use this to
publish without one. There is no approval step: the commit gate already approved this content.
The same hook refuses to push a branch or tag whose memory commit is not on
memory's remote `live`, so no clone receives a memory pointer it cannot fetch.

    /gitlore:merge

The other half — takes what each mounted tier's remote holds, then what memory's
own does, and publishes nothing of this repo's. A tier stays at the commit the
memory tree records for it and nothing advances it on its own, so facts another
repo published sit on the tier's remote until this runs. Either command hands a
divergence to `/gitlore:resolve` and resumes once the merge has landed.

## Writing and curating memory

Writing a fact under `memory/` triggers the `memory-writing` skill: whether
the learning deserves a memory at all, what the body says to a reader who was
not there, which tier it lands in, and whether its index line carries the
string a future session will arrive holding.

    /gitlore:index-audit

Claude Code preloads the root index by default, cut at 200 lines or 25,000
characters, and says in the session's context when only part of it was loaded;
where it preloads nothing, the first recall reads the index whole. Either way
its size is paid once per session, and a cut loses the repo's own lines, which
sit last. Run the audit when a gitlore size notice names it, when a session
reports only part of `MEMORY.md` loaded, or for a curation pass: it measures the
index, walks the levers that buy real headroom — relocate, retire, merge for
routing — and dispatches two adversarial auditors against the diff so a trim
cannot quietly lose the tokens recall depends on.

## Recalling a fact

    /gitlore:recall

No session preloads the facts the root index points at, and Claude Code with
`CLAUDE_MEMORY_STORES` set, like Mistral Vibe, preloads no index either. Recall
fetches specific bodies into context on demand: Claude decides from the index
in context, or reads it once on its first recall when none is, selects from it
and reads the bodies itself, in one batch.
It is a skill, so it fires without being asked at moments Claude crosses in its
own work — before starting a task, writing a plan, implementing, writing tests,
reviewing or dispatching; typing the command is for when you want a topic
looked up directly.

## When memory diverges

    /gitlore:resolve

Repairs a memory store or tier that has drifted from its authoritative `live`.
You rarely need to type it: a memory commit that forks from local `live` exits
0 and names `/gitlore:merge` and `/gitlore:push`, and whichever of those
reconciles the fork, or meets a remote that moved, prints a prepared-merge
directive that Claude acts on by itself. A sub-agent
with fresh context synthesizes the merge, and Claude reviews its summary before
the merge is committed. You are not asked: both sides already passed an approval
of their own.

Run it yourself in the cases where nothing is left to trigger on:

- `git push` from a plain terminal — the directive went to your shell, not to a
  Claude session.
- A new or compacted session, where the directive is no longer in context.
- No divergence at all: run standalone it is a health check that reports each
  store ahead of or behind its remote, or without one, and publishes nothing;
  publishing is `/gitlore:push`.

Two repairs have no sub-agent and run a command printed with its absolute paths,
to be run as printed. `/gitlore:resolve` prints the first; session start prints
the second while a memory merge is prepared:

- `revert-pin <tier>` — when memory records a tier at a commit no repository
  holds and the checkout that had it is gone. It reverts the memory commit that
  recorded the pin, keeping it in history, and lists every path that commit
  changed. Run `/gitlore:push` afterwards to publish the revert. Over uncommitted
  memory changes the printed commands set them aside first and end with
  `restore-aside <tag>`, which brings them back and, when some do not come back
  as they were, lists what is left to do.
- `abort-merge` — abandons a merge that is prepared but has not landed, restoring
  memory to the commit the merge started from. It discards the merge's staged
  result, so use it only when you want that merge dropped; the next
  `/gitlore:merge` or `/gitlore:push` prepares it again if the divergence is
  still there.

The same reconcile and the same command apply to every mounted tier, not just
the project's own memory.
