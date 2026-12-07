# Release review 6fb69ec4, slice A — in-slice findings

Target `main...dev` at 6fb69ec4. Slice: `scripts/git-hooks/pre-push`,
`tests/pre_push_foreign_pin.bats`, `docs/references/pre-push-foreign-pin.md`,
`plans/2026-12-05-pre-push-foreign-pin.md`, `docs/references/git-hooks.md`,
`docs/references/branch-model.md`, `docs/references/history-rewrites.md`,
`docs/decisions.md`, `docs/design.md`.

Sources: the delegated `/code-review high main...dev` (nine findings, seven in
this slice, all kept; marked "review" below with its own severity word) and this
agent's probes and reading (marked "agent"). Out-of-slice findings are in
`review-6fb69ec4-A-outside.md`.

Probes ran in bats fixtures under `$TMPDIR`: the suite's own setup copied, the
hook wired as install wires it, real `git push`, git 2.47.3 on Linux. Nothing
ran against the checkout. "Probed" means the stated outcome was observed there;
the probe id in parentheses names the fixture test. No finding below is a
settled item (memory's identity by the `gitlore-memory` entry, urls on the user
line only, the repository trusted).

| id | where | severity | probed |
|----|-------|----------|--------|
| A1 | `pre-push:6,94-100` stdin never reaches the hook | high | yes, except lefthook/overcommit |
| A2 | `pre-push:76-85` malformed tip `.gitmodules` skips both checks (the lead) | medium | yes |
| A3 | `pre_push_foreign_pin.bats:392-423` tests reach the abort only by stub | medium | yes |
| A4 | `pre-push:88,165` malformed working-tree `.gitmodules` exits 0 | medium | yes |
| A5 | `pre-push:120` tip records the placeholder url | medium | yes |
| A6 | `pre-push:127` same repository, other spelling, non-GitHub | medium | yes |
| A7 | `pre-push:133-135` unsynced clone after another's move | medium | yes |
| A8 | `pre-push:34-44` trailing `/` on the base url | medium | yes |
| A9 | `pre-push:190` no `refs/remotes/origin/live` | medium | yes |
| A10 | `pre-push:117-137` pre-move tag unpushable | low | yes |
| A11 | `pre-push:188-201` pre-rewrite pin, advice undoes the rewrite | low | yes |
| A12 | `pre-push:97` stray `error:` line for a non-commit | low | yes |
| A13 | `design.md:311` vs `decisions.md:12` cluster count | low | read |
| A14 | `pre-push-foreign-pin.md:21-23`, plan contract 2 | low | read |

## A1. `scripts/git-hooks/pre-push:6,94-100` — high (review: important; agent)

Both refusals rest on git's stdin reaching the hook. When it does not, `tips` is
empty, both loops are no-ops and the push passes with no output.

- Probed (T1): a hand-rolled `pre-push` that reads its stdin in a `while read`
  loop, the shape of git's `pre-push.sample`. `wire-direct.sh` appends the
  gitlore `exec` line after it; a push of a branch carrying a foreign pin exits
  0, lands on the remote, stderr empty. The review names the stock git-lfs hook
  (`git lfs pre-push "$@"`, no `exec`, so the append is taken) as the common
  instance; `wire-husky.sh` appends the same way.
- Probed with a stub redirecting stdin from `/dev/null` (T2): a foreign url
  passes the same way.
- Not probed: lefthook and overcommit themselves.
  `scripts/hook-manager/wire-lefthook.sh:30,45` writes the command without
  `use_stdin: true`, which lefthook documents as the switch that passes stdin to
  a command; `wire-overcommit.sh:29` wires an ad-hoc command. Neither tool is
  installed, and fetching lefthook was denied by the permission classifier.
- Failure scenario (review): lefthook-managed repo, a maintainer merges a PR
  whose memory gitlink sits only on the contributor's memory repo and pushes;
  the hook exits 0 and the unresolvable gitlink is published.
- git also sends an empty stdin when nothing is to be pushed, so the hook cannot
  refuse on it. Review's fix: `use_stdin: true` in the lefthook wiring with a
  migration for existing installs, check what overcommit passes, document or
  interpose for the appended case. Each adds surface.

## A2. `scripts/git-hooks/pre-push:76-85` — medium (agent; the lead, confirmed)

A `.gitmodules` git cannot parse at the pushed tip reads as "no memory entry":
both checks are skipped and the push passes. The status-2 "could not read" arm
is unreachable with real git.

- `git config --blob <tip>:.gitmodules --get <key>` exits 1 on every blob-read
  failure, not only a missing key: a parse error ahead of the key
  (`error: bad config line 1 in blob …`), a path that is a tree
  (`does not point to a blob`), an unresolvable blob. A parse error after the
  key gives exit 0 with the value. 128 comes only from a *file* read.
- Probed (Q1, Q2): a branch not checked out whose tip has a garbage line ahead
  of the `gitlore-memory` section and carries a foreign pin, or a foreign url.
  `git push origin <branch>` exits 0 and the remote holds the tip; stderr shows
  only git's `bad config line` lines.
- Probed (Q3): conflict markers between `path` and `url` — the path read
  succeeds and the pin is refused; the url read exits 1 and the url check is
  skipped for the same tip. (Q4): garbage after the entry, the url is refused.
- Judgement: at such a tip every `git submodule` command dies on the same parse
  error, so no clone syncs the url or resolves the pin from it, and the commit
  that repairs `.gitmodules` is checked at its own push. The exposure is
  bounded. The defect is that the function header promises "2 when .gitmodules
  cannot be read", the callers `exit 1` on it, and nothing real takes that path.
- Discriminator, probed: `git config --blob <tip>:.gitmodules --list` exits 128
  on a malformed blob and on a non-blob, 0 on a good one.

## A3. `tests/pre_push_foreign_pin.bats:392-423` — medium (agent)

The two "cannot be read at a pushed tip aborts the push" tests pass only through
`stub_blob_read_failure`, which makes `git config --blob` return 128, a status
git does not produce for a blob. The helper's comment says so.

- Failure scenario: both stay green while a really unreadable `.gitmodules`
  passes the push (A2). They pin the message of an arm production never enters;
  no test pushes a tip with a malformed `.gitmodules`.

## A4. `scripts/git-hooks/pre-push:88,165` with `scripts/lib/util.sh:139-147` — medium (agent)

A malformed `.gitmodules` in the working tree empties `mempath`, and the hook
exits 0 as "no memory submodule registered": no url check, no pin check, no
memory publish.

- `gitlore_memory_path` uses `git config --file .gitmodules`, which dies 128 on
  a parse error; `|| mempath=""` folds that into the unregistered case.
- Probed (Q5): `main` checked out with a stray line appended to `.gitmodules`
  and memory one commit ahead. `git push origin main` exits 0 with
  `fatal: bad config line 4 in file .gitmodules`; the parent remote takes the
  tip and the memory remote's `live` stays behind. With a foreign pin or url at
  that tip the same exit passes them (P1, P2, P5).
- The publish skip is on `main` too; the diff adds two refusals that inherit it.
  This is the checked-out form of the merge D99 names: a PR that changes
  `.gitmodules`, resolved with a marker left in.

## A5. `scripts/git-hooks/pre-push:120` — medium (review: important)

Review, verbatim summary: "A push is refused when the pushed tip's `.gitmodules`
still records the local-only placeholder url and memory has since gained a real
origin. The url check tests the placeholder only on the module store's origin;
the tip's `./.git/gitlore-placeholder` is treated as a relative url, resolved
against the parent remote and compared."

- Failure scenario (review): local-only install, then
  `git -C memory remote add origin <url>` by hand, the state
  `repair_placeholder_gitmodules` and memory-remote.md describe. The next
  `git push` is refused with advice about moving memory deliberately; on `main`
  it published. A branch or unpushed tag from before the remote was wired is
  refused the same way.
- Probed (U1): refused, naming `<parent origin>/.git/gitlore-placeholder`.
- Review's fix: skip a tip whose recorded url satisfies
  `gitlore_is_placeholder_url`, or refuse naming the install re-run.

## A6. `scripts/git-hooks/pre-push:127` — medium (review: important)

Review, verbatim summary: "A push is refused when `.gitmodules` and memory's
origin name the same repository in different spellings outside the two GitHub
ssh forms. `gitlore_same_repo_url` only normalises `git@github.com:` and
`ssh://git@github.com/`, so an ssh origin against an https `.gitmodules` on
GitLab or GitHub Enterprise, or an ssh host alias, compares as written."

- Failure scenario (review): `.gitmodules` records
  `https://gitlab.com/org/proj-memory.git`, the user set memory's origin to
  `git@gitlab.com:org/proj-memory.git` to push with a key. Every parent push is
  refused, and the suggested `git submodule set-url` would put the ssh form in
  the tracked file for every clone.
- Probed (U2): refused. `scripts/lib/util-config.sh:147-161` confirms the two
  GitHub forms are the only ones rewritten.
- `docs/references/memory-remote.md:105` still says no script compares the two
  and that they may differ in protocol; see the outside file.

## A7. `scripts/git-hooks/pre-push:133-135` — medium (agent)

The url refusal cannot tell a foreign url from a clone that has not synced a
move another maintainer made, and its text does not name that clone's fix.

- Nothing syncs a module store's origin automatically (memory-remote.md:
  "Nothing rewrites a clone's remote automatically"). After maintainer A moves
  memory and pushes, clone B pulls the tip with B's module store still on the
  old origin.
- Probed (S2): the tip records the new url, the module store the old one;
  `git push origin main` is refused. A bare `git submodule sync memory` makes
  the next push pass.
- The message offers `set-url <url>` then `sync` under "to move memory
  deliberately", and for the stale direction only "this ref is behind … commit
  memory's current url in .gitmodules on this ref". Read from B, where the
  message has just named the old url as memory's remote, that commits the old
  url back and reverts A's move for every clone.

## A8. `scripts/git-hooks/pre-push:34-44` — medium (review: important; agent)

A base url ending in `/` resolves `../x` under the repository instead of beside
it, so a correctly synced clone is refused on every push.

- `git clone <url>/` keeps the trailing slash in `remote.origin.url` (probed).
  Git strips it before resolving; the hook does not. Probed against
  `git submodule init`: base `https://host/org/repo.git/` + `../mem.git` gives
  `https://host/org/mem.git` in git and `https://host/org/repo.git/mem.git` in
  the hook; same for a local path.
- Probed end to end (S1): parent origin `…/parent.git/`, `.gitmodules` url
  `../mem.git`, module origin as `git submodule sync` wrote it; the push exits 1
  naming `…/parent.git/mem.git`.
- The header's stated bound covers scp bases only. Its single-level case was
  probed and ends in the same permanent refusal (`git@host:repo.git` +
  `../mem.git`: git `git@host:mem.git`, hook `git@host:repo.git/mem.git`).
- Review's fix: strip a trailing `/` before the loop, and skip rather than
  refuse when the base runs out of components.

## A9. `scripts/git-hooks/pre-push:190` — medium (review: important)

Review, verbatim summary: "The pin check aborts the push with only git's raw
`fatal: Not a valid object name refs/remotes/origin/live` when memory has no
`origin/live` tracking ref. `merge-base --is-ancestor` exits 128 there and the
`*) exit 1` arm prints nothing of gitlore's own; `gitlore_push_stores` returning
0 does not guarantee the ref, because a push only updates it when the fetch
refspec maps `live`."

- Failure scenario (review): memory cloned single-branch or shallow from a
  remote whose default branch is not `live`; every parent push then fails with
  the bare fatal.
- Probed (U3): fetch refspec set by hand to map only `main`, tracking ref
  deleted; the push exits 1 with exactly that line and the ref is still absent
  afterwards. With `main`'s hook in the same state (U3b) the push passes, so the
  abort is new. The shallow-clone route to that state was not reproduced.
- Review's fix: `rev-parse -q --verify refs/remotes/origin/live` first, then
  fetch it explicitly or refuse in gitlore's words.

## A10. `scripts/git-hooks/pre-push:117-137` — low (agent)

After a deliberate memory url move, a ref that cannot take a new commit is
refused for good.

- Probed (P4): tag `v1`, then `set-url` + `sync`, commit; `git push origin main`
  passes, `git push origin v1` exits 1 with the url refusal. Same for
  `git push --tags` or a first push of old refs to a new remote.
- The two ways through the message names do not apply to a tag, and the node
  rules out an override. Needs a stated position rather than a fix.

## A11. `scripts/git-hooks/pre-push:188-201` vs `docs/references/history-rewrites.md:63-66` — low (review: nit; agent)

A parent tip that still carries a pre-rewrite memory pin is refused, and the
refusal says to publish that commit to `live`, the merge D61 and D62 exist to
prevent.

- history-rewrites.md says the `gitlore/archive/<date>` branch "keeps every old
  gitlink and every old release tag fetchable". Such a pin is on the memory
  remote, not an ancestor of `origin/live`.
- Probed (S3): a pin on `gitlore/archive/2026-12-01` carried by a tag;
  `git push origin v0` exits 1 with "Publish that commit to live there first,
  then push again." A branch can re-pin; a tag cannot. Neither node mentions the
  other.
- Review's fix: word the refusal for a superseded pin using the rewrite record,
  or decide such refs are unpushable and say so.

## A12. `scripts/git-hooks/pre-push:97` — low (review: nit)

Review, verbatim summary: "Pushing a ref that names a blob or tree prints a
stray git error line even though the push passes.
`git rev-parse -q --verify "$lsha^{commit}"` still writes
`error: ...^{commit}: expected commit type, but the object dereferences to blob type`
under `-q`."

- Probed (U4): status 0, stderr carries the `error:` line. The suite's "a pushed
  ref naming no commit is skipped" test (`tests/pre_push_foreign_pin.bats:223`)
  asserts status only.
- Review's fix: test the type with `git cat-file -t "$lsha^{}"` before peeling.

## A13. `docs/design.md:311` vs `docs/decisions.md:12` — low (agent)

The hub says "the three delegated clusters"; the index says "Four clusters are
delegated" and lists four: history rewrites, the install-time and platform
surfaces, the memory redirect, tiered memory. Failure: a reader following the
hub looks for three node openings and misses one. Read, not probed.

## A14. `docs/references/pre-push-foreign-pin.md:21-23` and `plans/2026-12-05-pre-push-foreign-pin.md` contract 2 — low (agent)

- The node: "The hook reads its stdin whole into a variable first, since
  `gitlore_push_stores` runs fetches, pushes and ssh that can consume it,
  skipping deleted refs and non-commits" hangs "skipping" on the wrong subject.
- The plan's contract 2 reads the gitlink at `<tip>:<mempath>`; the hook and the
  node read it at the path the tip's own `.gitmodules` records (db3521e3). A
  plan is a frozen record, so this is a note for a reader, not drift to fix.
- Read, not probed.
