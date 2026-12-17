# Mounting a tier — decisions D32, D33, D71

How a repo joins or creates a shared tier: the mount and create convergence
(D32), the always-on conventions a tier may carry and the import line the mount
reports (D33), and add-tier as a direct call that commits itself under a canned
message (D71). Read it while changing add-tier or the mount. A node of the
tiered-memory subsystem (FR15), whose entry point is
[tiered-memory.md](tiered-memory.md).

- Mounting a tier — **D32** mount and create · **D33** a tier's always-on
  conventions · **D71** add-tier is a direct call with the intent on stdin, run
  sandboxed with the url's host in `allowed_domains`, the mount committing
  itself under a canned message when the memory store held no unapproved work

*Rejected:* keeping the add-tier intent file and hook with a canned commit added
· the agent running `gitlore-commit` with a canned mount summary · a
rubric-graded mount summary · the add-tier intent as `--options` or JSON
arguments.

---

**D32 — Mount and create converge, and both activate as their own last step**

**Mount** (common — a repo joins an existing tier):
`git submodule add <url> memory/<name>`. **Create** (rare — the first repo
stands up `ddaanet`): init an empty module, seed its `MEMORY.md` + frontmatter
`description:`, create and push its remote, *then* take the identical mount
path. The window where the module exists but does not yet self-describe is
unobservable outside the script, since both modes converge before either commits
to the manifest. `/gitlore:add-tier` performs the mount, with a `mode=create`
path for the creation flow (`key=value` lines: `mode`, `name`, `url`,
`description`).

Once `submodule add` has checked the tier out, add-tier writes the sandbox-mask
block into the tier's own local exclude, under the memory store's
`.git/modules/<name>/`, so a commit in the tier before the next session start
leaves a root mask out (D89, in [store-exclude.md](store-exclude.md)).

*Routing superseded by D71.* D32 routed the git through an intent file
`.claude/gitlore-add-tier` and a `PostToolBatch` hook that ran
`scripts/add-tier.sh`, on two reasons: the auto-mode classifier reads a
submodule mutation as self-modification, and the agent's command sandbox has no
network. D71 retires that route; the convergence, the activation and the url
allowlist stand. The url is bounded to a scheme allowlist before git sees it —
the `helper::address` transport form (`ext::`, which runs a shell command) is
refused outright rather than left to git's `protocol.ext.allow` default, since
the url is agent-supplied.

**The url the mount records (D64, D65).** `submodule add` runs on the url as
given, so the tier's own `remote.origin.url` — the one pushes go through — keeps
its transport. The memory store's tracked `.gitmodules` then takes the https
form (`gitlore_github_https_url`: `git@github.com:o/r.git` and
`ssh://git@github.com/o/r` become `https://github.com/o/r.git`; any other url is
recorded as given). `.gitmodules` is re-staged, because `submodule add` had
staged the url as given. A url carrying a secret never gets this far: add-tier
refuses it before any git call takes it, in both modes (D80), so a
`https://user:token@host/…` url mounts nothing, and the url the tier's remote,
`.gitmodules` and the mount's commit message name holds no token. With the https
form recorded, a recursive clone of a repo mounting the tier needs no GitHub SSH
key. A tier created by `gh` is private, and a private repository anywhere in the
chain aborts an anonymous recursive clone whatever the url form, so a mount
under a confirmed-public parent prints one stderr line naming the private tier
remote. Visibility is read with `gh repo view` — known outright for a tier this
script just created — and a repository whose visibility `gh` cannot read stays
silent. Changing visibility is never done from here.

Both modes end by **appending `name` to `memory/.gitlore-tiers`** — activating
the tier at the bottom, the lowest precedence, the position that cannot outrank
a tier this repo already trusts, and reorderable by hand afterwards. Neither
mode makes the mount discoverable by committing: `gitlore_tier_paths` reads
`memory/.gitmodules` from the working tree, so a staged `submodule add` is
already discoverable, and the manifest write is the same kind of working-tree
edit. The commit that records the mount is D71's. The post-mount triage nudge
names the `memory-writing` skill rather than restating its tier test, and fires
on any manifest change — including a hand edit that never ran the command, which
is why the trigger lives in the `PostToolBatch` index-compose hook and not only
in the command body (D48).

**D33 — A tier may carry always-on conventions, and the mount reports the import
line rather than writing it**

A rule that must act without being looked up has no lookup step for an index
pointer to serve, so it belongs in a file that loads whole every session rather
than behind a routing line — for a tier, `shared-claude.md` at the tier root,
imported by each consuming repo as `@memory/<tier>/shared-claude.md` in its own
`CLAUDE.md`. The name is deliberately not `CLAUDE.md`: a file by that name
inside the store would be injected whenever an agent touches the memory
directory, which is not a place conventions apply, and it would collide with the
consuming repo's own root file. Nothing loads it until the consumer imports it,
and an `@` import naming a path that does not exist is silent — so `add-tier.sh`
reports the exact line only once the mounted tier actually carries the file, and
stays quiet when `CLAUDE.md` already has it. The append itself stays with the
agent rather than the script, because the same pass has to read the imported
file and drop the rules the repo's own `CLAUDE.md` now duplicates — the shared
file occupies the scope between a repo's `CLAUDE.md` and the user's
`~/.claude/CLAUDE.md` — and that is judgement, not detection.

**D71 — add-tier is a direct call, and a mount into a clean store commits itself
under a canned message**

D32 justified the intent-file route by two reasons. D70 already answered the
first for push and commit; the probe below answers the second. The classifier
objection does not survive an explicit command: `/gitlore:add-tier` is what the
user asked for. A mount denied before it reaches the network has moved nothing,
so recovery is one turn. The intent file strands nothing a denial could lose,
and it is one-shot anyway. So `/gitlore:add-tier` calls `gitlore-add-tier`
directly, the intent in its existing `key=value` format on stdin through a
quoted heredoc, as `gitlore-commit` takes its summary. The intent file and
`add-tier-batch.sh` retire. D32's mount/create convergence and its
activate-as-last-step stand; the script keeps the url scheme allowlist, because
the input is still agent-supplied, and composes and reports itself. The mount's
compose report reaches the agent once per mount, though the `PostToolBatch`
index-compose hook still sees the manifest change at the end of the batch. The
baselines the hooks key on (the compose stamp and the MEMORY.md pre-image) are
named by an agent id that reaches hooks only (`scripts/lib/index-sync.sh`), so
the script cannot pick its own caller's file. It records the pre-run state
instead and, after the mount, moves every baseline file equal to that state to
the post-run state; a differing baseline belongs to another batch and is left
alone, and none is created or deleted (`scripts/add-tier.sh`). Before any write
it refuses while the memory store or any mounted tier holds a merge that has not
landed, and whatever the compose pass would refuse on the stores already
mounted. A merge gitlore prepared (its state file exists) is refused naming
`/gitlore:resolve`; a merge nobody prepared (`MERGE_HEAD`, no state file), which
`/gitlore:resolve` does not complete, gets session start's wording: look at the
store, and `git merge --abort` only on the user's confirmation. It also refuses,
with nothing written in either mode, a name whose git directory survives from an
earlier mount under the memory store's `modules/<name>`, where
`submodule absorbgitdirs` cannot move the new clone's; the refusal names that
directory, and the remedy is to delete it, if its unpushed commits are not
needed, or to mount the tier under another name. The tier's own index cannot be
checked before it is cloned, so the mount clones the tier into its mount path
first, checks its carrier at `origin/live` (a duplicate, welded, interleaved or
conflict-marked line) before `submodule add` and before any write to root, and
on a problem removes the clone and exits non-zero. Otherwise
`submodule add --name` adopts the clone and `submodule absorbgitdirs` moves its
git directory under the memory store's, the layout a clone made by
`submodule add` has. A `./` or `../` url is cloned from where `submodule add`
resolves it: against the url of the memory store's default remote (the current
branch's remote, else `origin`), or the store's own directory when that remote
has no url (`gitlore_submodule_add_url`, `scripts/lib/add-tier-url.sh`), while
`.gitmodules` keeps the relative form.

*The network and the sandbox (probe, Claude Code 2.1.316).* From the agent's
command sandbox, `git submodule add` of a GitHub https url, `git submodule add`
of an ssh url, and `git push --dry-run` to a GitHub ssh remote are each denied
by the sandbox's network proxy (`github.com:443` or `github.com:22`) unless the
Bash call lists the host in `allowed_domains`, and all succeed with it listed.
Writes to `.git` and the memory store's git dir succeed sandboxed. So the call
runs sandboxed and lists every host the mode reaches in `allowed_domains` on the
first call. A mount reaches the url's host, plus `api.github.com` for the `gh`
visibility comparison, which stays silent when `gh` cannot reach it. A create
without a `url=` runs `gh` against `api.github.com` to make the remote, then
pushes the seed to and mounts the ssh url `gh` returns, on `github.com`. That
create is not one-turn recoverable: a push denied after `gh repo create` leaves
the remote made, and the re-run sets `url=` to the repo it created. In auto mode
the call runs sandboxed with the hosts in `allowed_domains`, and
`dangerouslyDisableSandbox` is not needed; in other modes `allowed_domains` is
ignored and a denial is retried unsandboxed through the permission prompt.

*The canned commit.* The mount then handed off to `gitlore:commit` for an
approved summary that had nothing to say: every staged change (`.gitmodules`,
`.gitlore-tiers`, the tier gitlink, composed index lines) follows mechanically
from the request. For a mount, the composed lines are ones the tier's publishers
already approved, so D49's argument for canned merge commits applies: no
unapproved content, intention already expressed. For a create, the only text is
the routing description, settled with the user in the command's first step, so
the commit carries the user's stated request and nothing else. FR11 names the
mount commit as an exemption on these grounds. On a clean store the mount
commits itself in the memory root under a canned message and stages the moved
memory gitlink in the parent, as the commit path does. The subject is
`mount <tier> tier from <url>` (create: `create <tier> tier at <url>`), the body
the tier's routing description.

*A store with unapproved work gets no canned commit.* A memory store that held
unapproved work before the call gets no canned commit: the mount stays staged,
and the next approved `gitlore:commit` carries it with the pending work. The
mount's changes include the recomposed `MEMORY.md`, whose recompose folds in
whatever unapproved index edits the episode already held, so a canned commit
would land them unprompted. This is the guard D49 keeps for a take, falling back
to staging the moves instead (D77, [take-and-compose.md](take-and-compose.md)).
A clean store gets the canned commit, carrying exactly the mount. Step 3 triage
moves, local facts routed into the tier, are judgement and keep the
`gitlore:commit` approval path.

## Rejected alternatives

**Keeping the add-tier intent file and hook, with a canned commit added.** A
commit made by a hook sits against D70's wording — no hook makes an authoring
commit — for no gain, since the direct call already runs.

**The agent running `gitlore-commit` with a canned mount summary.** An approval
round with no content: the summary would restate the request that was already
approved.

**A rubric-graded mount summary.** Grades behaviour the skill does not specify,
once the mount no longer asks the agent for a summary.

**The add-tier intent as `--options` or JSON arguments.** Shell quoting of a
free-text description, and a new parser, for an intent whose `key=value` parser
already exists.
