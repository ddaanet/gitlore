# History rewrites — decisions D61, D62, D63

What a store's remote publishes when its history is rewritten, and what a clone
still on the old history does about it. Covers the memory store and every tier;
a parent repository is out of scope (D46 already keeps gitlore from rewriting
one, and guarding it would put every project's history in reach of a memory
fix).

- **D61** — a rewritten store publishes a rewrite record: an append-only
  `gitlore/rewrites` branch whose tree is a format version and one flat map of
  every commit id the rewrites changed; the old history stays on an archive
  branch gitlore never fetches
- **D62** — a divergence whose local side holds a recorded old commit is
  refused, naming the crossing script; nothing repairs it automatically
- **D63** — a damaged record is rebuilt from scratch from the commit-maps at
  hand: the record branch is deleted on the remote and each commit-map is
  recorded again, oldest rewrite first; nothing salvages it in place

*Rejected:* no guard · an automatic crossing at the yield · matching commits
without a map · a path-keyed map · an external cache · a record force-pushed as
a single commit · the old tip as a parent of the record · guarding the parent
repository · an in-place salvage of a damaged record · a leased replacement of a
damaged record.

---

## The failure being closed

A rewrite gives most commits new ids, but the old and new histories still share
the unchanged prefix, so they are related. To every gate that reads ancestry, a
clone still on the old history looks like an ordinary divergence: neither tip
contains the other. `/gitlore:merge`, `/gitlore:push` and a parent `pre-push`
all reach `gitlore_yield_merge`, which prepares a clean merge — both sides made
the same changes since the base — and directs the agent to finish it without
asking (D9, D24). The merge commit carries the old tip as its second parent, and
the next push publishes it. One forgotten clone, on any machine, undoes the
rewrite and doubles the history.

Ancestry cannot tell a rewrite from a divergence, so the information has to come
from whoever did the rewrite, published where every clone already looks.

## The record — D61

**D61 — A rewritten store publishes an append-only rewrite record**

`gitlore/rewrites` on the store's own remote. Its tree holds two files:

- `version` — the format version, `1`.
- `map` — one line per rewritten commit, `<old id> <new id>`, each id as long as
  the store's object ids: 40 hex digits for a sha1 store, 64 for sha256, read
  from `git rev-parse --show-object-format`. A commit whose id the rewrite left
  unchanged has no line; a commit the rewrite dropped maps to zeros of that
  length. The format version stays `1`: the length is a property of the store,
  not of the record.

Each rewrite appends its lines to `map` in a new commit on top of the previous
record, so the branch only ever fast-forwards and the record itself is never a
rewritten ref. Lines are never edited: a commit rewritten twice has two lines,
and a lookup follows them until an id has no line of its own. The map is read
whole, on the divergence path only, which is rare; at a few hundred lines per
rewrite that costs nothing worth indexing.

The old tip goes on a separate `gitlore/archive/<date>` branch, pushed before
the force-push. It keeps every old gitlink and every old release tag fetchable,
and it is not part of the record: a fresh clone that fetched the record would
otherwise fetch a second copy of the history. gitlore's own fetches name their
refs, so no gitlore command brings an archive into a clone; a plain `git clone`
or `git submodule update --init` takes every branch and does. Deleting an
archive branch, once every known clone has crossed, is the owner's call.

The record is written by
`scripts/record-rewrite.sh <store> <commit-map> [<remote>]` from
`git filter-repo`'s `commit-map`, which lists every commit with its old and new
id. It runs on the rewritten repository, bare or not — a rewrite is done on a
`--mirror` clone, which filter-repo leaves without `origin`, so that run names
the remote as the third argument. The script keeps the changed lines, skips any
the record already holds, appends the rest and pushes the record with a push
leased to the tip it read (`--force-with-lease`), before the rewrite's own
force-push. The new commit has that tip as its parent, so the push is a
fast-forward and the record is never rewritten; the lease refuses a record that
was rolled back or deleted between the fetch and the push, which a plain push
would re-publish. An old id the record already maps to a different new id is
refused whole: it is a second rewrite of the same history from another mirror,
and a genuine second rewrite starts from the first one's new ids, so it never
collides. The archive branch is pushed separately.

## Detection and crossing — D62

**D62 — A divergence on recorded old history is refused, naming the crossing
script**

### Detection

At `gitlore_yield_merge`, before any merge is prepared, a yield whose authority
is the remote's `live` fetches the record. A yield against the local `live`
skips the check and needs no network: when `HEAD` and `live` both sit on old
history, `live..HEAD` holds no recorded commit, and the old history can only
reach the remote through a remote-authority yield, which takes the check. An
absent record is the ordinary case — no rewrite ever happened — and the merge
proceeds as before. Otherwise every commit reachable from the local side and not
from the remote is looked up as a key in `map`; one hit means the local side
sits on superseded history, and the yield refuses instead of preparing.

A record that exists but cannot be fetched refuses too: proceeding would be the
re-import the record exists to prevent, and a fetch failure on the divergence
path is visible to the user and retried by running the command again.

SessionStart's divergence report takes the same test, so the first word a clone
on old history gets names the crossing rather than `/gitlore:merge`.

### Crossing

The refusal names `scripts/cross-rewrite.sh <store>`, which crosses one store
and is run by hand: it maps `HEAD`, `live` and `main` through the record,
following each id's chain until it has no line, and refuses a ref whose chain
ends in a dropped commit. It requires each new commit's tree to match the old
one's — modulo gitlinks, which it maps through the child store's record — checks
the new commits out and stages the store's gitlink in its parent. Children cross
before parents, the same order the merge and push loops already take, so a
parent's gitlinks always have a crossed child to point at.

A store with local-only commits on top of the old history is refused by the
script too, which names the base (the newest recorded commit under them) and
prints the commands that replay them onto its mapped id; run again, the script
finds the ref on the new history and has nothing to do. A ref holding no
recorded commit but sharing history with the remote's `live` is already crossed,
local commits or not; one sharing none is refused. The preconditions of a
rewrite — every clone publishes first — keep that case off the known clones; it
exists for the ones nobody remembered.

Every refusal ends in the act that resolves it. A ref on a dropped commit holds
no local work, so it prints only the move to the remote's tip. The tip of a
dropped base is the remote's `main` for the branch `main`, which is fetched
first, and the remote's `live` for any other ref. A HEAD attached to a branch is
a ref of that branch: it takes that branch's tip, and its move is a detach
followed by the branch's `update-ref`, so one run settles HEAD and the branch. A
ref above a dropped commit prints the `git log` that lists the work and the
replay onto that tip. One helper prints every replay, dropped base or mapped
one: a detach at the tip, the cherry-pick, and the branch's `update-ref` to the
replayed HEAD whenever the ref is a branch or a HEAD attached to one. A replay
of a ref other than HEAD starts with a detach, so when HEAD is detached on
commits that ref does not hold, the refusal says HEAD moves and prints the
`git log --oneline` of those commits to keep. A dropped `main` against a remote
with no `main` prints the deletion of the local branch, or only the listing when
it holds local work; a HEAD on the dropped commit itself, attached to that
`main`, detaches to the remote's `live` and deletes the branch, so one run
settles both. The fetch of `main` records that the remote has none and deletes
nothing, so a tracking ref left from before the remote lost it is never the
target and a refusal's "Nothing was moved" holds. The store is made absolute
once at startup, so every printed `git -C` runs from any directory; a store that
cannot be entered is refused with the cause. A ref on neither the remote's
history nor a recorded commit prints the `git log` that compares it with the
remote and says a person decides, and so do trees that differ outside gitlinks
(`git diff --stat`) and a gitlink the child's record maps elsewhere
(`git diff-tree`): the record may be wrong, or the rewrite may have meant to
change them. A mapped commit the clone lacks is fetched from the remote's `main`
first, since it can be published there before `live` carries it; when it is
still absent, the rewritten history has not reached the remote, and the refusal
says to run the script again once the force-push has landed, since a run fetches
`live` and `main` itself; it names only `live` when the remote has no `main`. It
never prints a rebuild, because the record may be right.

A record that cannot be read — no version file, a version that is not a number,
no map, a map line that is not a pair of ids, a chain that does not end — prints
the rebuild from scratch (D63): the `git push origin --delete gitlore/rewrites`
that removes it, one `record-rewrite.sh` line for the commit-map, and the
`git ls-remote` that shows the branch is back, with the store's absolute path
and the absolute path of the script, so the lines run from any directory. The
refusal says that a rewrite whose commit-map is no longer at hand drops out of
the record, that each further commit-map takes one more `record-rewrite.sh`
line, oldest rewrite first, and to run the crossing again once the branch is
back. The commit-map is filter-repo's `filter-repo/commit-map` in the git dir of
the clone that ran the rewrite: when the store being crossed holds one, its path
is printed; otherwise the refusal says where the file is, in the git dir of the
clone that ran the rewrite or at the root of the mirror itself when it is bare,
and `<commit-map>` is the one placeholder to replace. A remote with no record
prints the first rewrite's `record-rewrite.sh` line instead: with `MIRROR` set
to the rewritten mirror,
`scripts/record-rewrite.sh "$MIRROR" "$MIRROR/filter-repo/commit-map" <origin url>`,
with the origin's URL made absolute, since the command runs from another
directory, and printed with `%q`, where the paths go through `dq`. A version
that is an integer above 1 says to update gitlore. A store that is not checked
out prints the `git submodule update --init` that checks it out, run from the
repository holding its gitlink, with one step per gitlink on the path that is
not checked out, outermost first: a tier whose memory store is absent
initializes the store before the tier, and a plain directory on the way is part
of the gitlink's path, not a step; a tier the crossing finds absent gets the
same command. Every printed path is double-quoted with `\`, `"`, `$` and a
backtick escaped, so it runs verbatim; `!` is not escaped, so interactive bash
or zsh history expansion, and fish's backtick, can misread a path that holds
one. The origin URL is printed with `%q`, whose `$'…'` form for a URL with a
control character does not paste into fish or POSIX sh. A git that cannot report
the object format fails with its own message.

The guard protects a clone only once that machine runs a gitlore release
carrying it, so a rewrite's force-push follows the release and the plugin update
on every machine that holds a clone.

## Rebuilding a damaged record — D63

**D63 — A damaged record is rebuilt from scratch from the commit-maps at hand**

A record can be damaged: a version file that is missing or is not a number, a
map that is missing, a line that is not a pair of ids, or a chain that does not
end. Only `record-rewrite.sh` writes the record, so only a hand edit or a bug
damages it, and the script refuses to append to a record it cannot read as it
stands. Nothing salvages a damaged record in place.

The record is rebuilt from the commit-maps of its rewrites. The record branch is
deleted on the remote, and `record-rewrite.sh` runs once per commit-map still at
hand, in rewrite order, oldest first. The first run finds no record and writes
the first commit; each later run appends the lines its map changes, which a
second rewrite's old ids chain onto the first's new ids without a collision. A
rewrite whose commit-map is no longer at hand drops out of the record, and a
clone still on the history that rewrite superseded is no longer recognised as
such.

Between the delete and the first `record-rewrite.sh` run the remote has no
record, which the divergence check reads as the ordinary case of no rewrite
(D62), so a clone that yields to the remote's `live` in that interval merges the
old history back. The refusal prints the delete, one `record-rewrite.sh` line
per commit-map and the `ls-remote` check, which the owner runs in that order,
and nothing guards the interval; the owner runs them when no clone is
publishing.

## Rejected alternatives

**An in-place salvage of the damaged record (`record-rewrite.sh --rebuild`).**
The flag would keep every readable line of the remote's map, drop the rest and
report their line numbers, write version 1, merge the commit-map and push one
commit on the tip it read. It is rejected because it costs more than it buys for
a record only `record-rewrite.sh` writes, which only a hand edit or a bug
damages: a flag, a second reader of the record that tells damaged lines from
sound ones, a chain-loop walk and a line-ending repair, all for a repair that
runs rarely and still needs the commit-map of the rewrite being recorded. The
one thing it would buy is that the readable lines of a rewrite whose commit-map
is gone survive; the from-scratch rebuild reuses the plain run and loses them.

**A leased replacement of the damaged record.** The replacement would be built
locally from every commit-map at hand and pushed in one push leased to the
damaged tip, so the remote never lacks a record and a failed or interrupted
rebuild leaves the damaged one, and the guard, in place. It is rejected because
it closes the interval between the delete and the first run at the price of a
second mode of `record-rewrite.sh` that builds a record without publishing it,
for a repair that only a hand edit or a bug calls for and that the owner runs
when no clone is publishing.

**No guard.** Rewrites are rare, and a careful owner crosses every clone by
hand. But the failure is silent and propagates — the tooling merges and
publishes without asking — and the clones that matter are exactly the ones
nobody remembered, such as a second machine's.

**An automatic crossing at the yield.** The refusal could repoint and replay
instead, translating each replayed commit's gitlinks through the child's map. It
is the complex half of the mechanism and serves only a clone that had
unpublished commits when the rewrite landed, which the rewrite's preconditions
exist to prevent. The versioned record leaves room for it if a second rewrite
shows the need.

**Matching commits without a map.** Whole-tree equality matches a tier, which
holds no gitlinks, but not the memory store, whose trees differ in the tier
gitlink; equality modulo gitlinks needs the child's map anyway. Walking both
histories from the shared prefix, pairing commits by mapped parents and equal
dates, is exact only while the rewrite keeps every commit — dropping the empty
commits a file removal leaves breaks it.

**A path-keyed map.** One entry per old id at a fanned-out path, so a lookup
reads a few small tree objects instead of the whole map. It buys speed on the
one path that is rare, and its cumulative form rewrites most of the fan-out
directories on every event.

**An external cache.** A sqlite index over the record, answering the lookup
without reading it. A dependency the store does not otherwise have, and an
invalidation problem in exchange for a read that is already cheap.

**A record force-pushed as a single commit.** Simpler history, but then the
record is itself a rewritten ref, and needs the guard it feeds.

**The old tip as a parent of the record.** One ref instead of two, but every
clone fetching the record would fetch the whole old history with it.

**Guarding the parent repository.** The same record could cover a parent's
rewrite, but a parent is a project's own history and a memory fix has no
business reaching it; a parent rewrite stays its owner's manual act.
