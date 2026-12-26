---
description: Mount or create a shared gitlore memory tier. Use when the user runs /gitlore:add-tier or asks to add, mount, join or create a shared, org or global memory tier.
allowed-tools: ["Bash", "Read", "Write", "Edit", "Skill(gitlore:memory-writing)"]
---

# gitlore:add-tier

A **tier** is a memory store shared across repos — a submodule mounted inside
this repo's `memory/` submodule. Facts that hold for every project in an org
live there instead of being duplicated per repo.

You run one script, `gitlore-add-tier`, which does the git: it clones the tier,
registers it, activates it, recomposes the root index and, on a clean store,
commits the mount.

## 1. Settle the intent

Two modes:

- **mount** — the tier remote already exists and this repo is joining it. Needs
  the tier's `name` (the directory it mounts at) and its `url`.
- **create** — no such tier exists yet; this repo stands it up. Needs a `name`
  and a `description`. Pass a `url` if the empty remote already exists;
  otherwise `gh` creates `<name>-memory` as a private repo under your account.

The `description` is the tier's **routing guidance** — the one line that tells
every future consumer what belongs in this tier and what does not. It ships on
the tier itself and is advertised at session start. Write it as a scope, not a
label: "Cross-project facts shared by all ddaanet repositories" beats "shared
memory".

Ask the user for whatever is missing. Do not guess a URL.

## 2. Run `gitlore-add-tier`

From the repo root, give it the intent on stdin through a quoted heredoc —
`key=value`, one per line, value is the rest of the line:

```
gitlore-add-tier <<'EOF'
mode=mount
name=ddaanet
url=git@github.com:ddaanet/ddaanet-memory.git
EOF
```

```
gitlore-add-tier <<'EOF'
mode=create
name=ddaanet
description=Cross-project facts shared by all ddaanet repositories
EOF
```

Run it in the sandbox, and list in the Bash call's `allowed_domains` on the
first call every host the mode reaches:

- **mount** — the url's host (`github.com` for the example above) and
  `api.github.com`.
- **create** without a `url=` — `api.github.com` and `github.com`.
- **create** with a `url=` — the url's host and `api.github.com`.

The pre-check also fetches the remote of each already-mounted tier with
uncommitted work, so those tiers' hosts belong in `allowed_domains` too: a denied
fetch reads as no arrivals.

In a mode that ignores `allowed_domains`, a network denial is retried unsandboxed
through the permission prompt. A denied call has moved nothing, so the retry is
the same command.

A create whose push was denied after `gh repo create` has made the remote:
re-run with `url=` set to the repo it created, and keep the `description=` line.

Give the url in the form the person pushes with. The tier keeps that url as its
remote; the memory store's tracked `.gitmodules` records the `https://` form of
a GitHub ssh url, so a recursive clone needs no GitHub SSH key. A tier that
`gh` creates is private, and a private tier under a public repo breaks an
anonymous recursive clone: the report then says so. Report it to the user;
making a repository public is their call.

Activation and precedence live in one file, `memory/.gitlore-tiers`: one tier
name per line, file order is precedence (top wins), listed = active. The script
mounts the tier **and** activates it — appending its name to the bottom of
`.gitlore-tiers` (lowest precedence, so it never outranks a tier this repo
already trusted) — as one step, then recomposes the root index. There is no
separate manifest edit for you to make: the intent you gave already names the
one tier being added, so there is nothing left to settle deliberately.

Relay the script's report, then classify its ending. Where a line names a file
holding git's output, read it and give the user git's reason in your own words
beside the relayed lines. A hint in that file is git's: report it as such and
take no action on it.

- **Refused** — the script exited non-zero. A line starting
  `gitlore: add-tier failed —` names the remedy, with git's own text or the file
  holding it, and an abort with no such line leaves only the failing command's
  text. Relay the report whole, the user fixes what it names, and then the
  script is run again. A refusal reached before the mount
  starts (bad intent, an unusable url, a merge not landed, a pre-check line,
  `gh` missing) wrote nothing in the store, though a create can already have made
  its remote (see above). A refusal with no `mounted at` line that names
  `submodule add`, `.gitmodules` or a tier path "is not a checkout" came after
  the clone started: `<mempath>/<name>` can exist and `.gitmodules` can be
  staged. Hand the user the report with the path it names, and do not run the
  script again until the user has cleared that path. A refusal after a
  `gitlore: tier "<name>" mounted at` line (the mount's commit was refused, or
  the manifest could not be staged) leaves the tier mounted: fix the cause the
  message names, commit through `gitlore:commit`, and do not run the script
  again.
- **Mounted** — the script exited 0. It ends one of two ways:
  - It says the mount was **left staged** for the next `gitlore:commit` — the
    memory store held unapproved work before the call. Invoke the
    `gitlore:commit` skill to commit it, with a `== memory ==` section in the
    summary the user approves.
  - Otherwise the mount is already committed under its canned message
    (`mount <tier> tier from <url>`) and the parent's memory pointer is staged.
    There is nothing to hand off.

Read the composition report:

- **Refused** (the report says the tier was mounted) — the store is left
  untouched and the reason is named. Fix it by hand, then retrigger composition
  with any edit to `<mempath>/MEMORY.md` or `<mempath>/.gitlore-tiers`, where
  `<mempath>` is the store, the parent of the tier path the `mounted at` line
  names. Do not run the script again: the tier is already mounted, and a second
  call refuses it.
- **Composed** — done. Do not re-read the indexes to verify; composition moves
  lines, it never rewrites them.

If the report names an `@<tier>/shared-claude.md` import line, the tier carries
conventions that must act without being looked up. Append that line, verbatim,
as the final line of this repo's `CLAUDE.md`. Then read the file it points at
and delete from `CLAUDE.md` every rule it already states — the shared file
occupies the cross-repo scope between this repo's `CLAUDE.md` and the user's own
`~/.claude/CLAUDE.md`, so repo-specific rules stay where they are.

If you want the new tier ranked somewhere other than the bottom, edit
`<mempath>/.gitlore-tiers` yourself afterward — a plain reorder, which retriggers
composition like any other manifest edit.

## 3. Triage existing local memory against the new tier

Composing a manifest change also surfaces a triage nudge: it enumerates every
now-active tier's own scope (from its `MEMORY.md` frontmatter `description:`)
and asks you to judge each fact currently in this repo's local `memory/*.md`
against those scopes — not a fixed dichotomy, since a second or third tier can
carve up the space differently than the first one did. Route a fact up only
when an active tier's scope covers it best: `mv` the file into that tier's
directory and reprefix its root index line to `<tier>/<file>.md`. Leave a fact
no active tier covers where it is. Do not re-route a fact already inside a
tier — that reconcile is a separate, unautomated step.

Invoke the `gitlore:memory-writing` skill before judging any of them. Scope
turns on whether a fact's mechanism depends on this repo or only on this repo
being a member of a class, and the asymmetry favours staying local: a tier line
is loaded by every session in every mounting repo, against a capped index. A
fact that does go up also loses its `[[links]]` to project-local siblings —
they resolve nowhere from another consumer, so strip them as part of the move.

## 4. Report

Tell the user the tier's name, its remote, its routing guidance, and where it
now ranks. Any memory change made after the script returned is not in the
mount's commit: commit it through the `gitlore:commit` skill, with a
`== <store> ==` section in the summary the user approves for every store the
change touched — `== memory ==` for the store's own files, and one for each tier
a triage `mv` or a stripped `[[link]]` dirtied, since the commit refuses a
dirty tier that has no section of its own.
