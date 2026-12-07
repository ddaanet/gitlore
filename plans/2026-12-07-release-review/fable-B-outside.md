# Release review 6fb69ec4, slice B — findings outside the slice

Source: `/code-review high main...dev` (Skill tool, forked run), findings kept
verbatim, plus one finding from slice-B probing (O9). The review's own severity
words are kept: it has two levels, `important` and `nit`, and does not split
high from medium, so an `important` here is high-or-medium until triaged; `nit`
is low. "Probed" says what the review states, and what slice B re-ran itself.

The review's ninth returned finding, `scripts/install/init-submodule.sh:47`, is
in the slice and sits in `review-6fb69ec4-B.md` (B1).

## O1 — scripts/git-hooks/pre-push:190 — important

- Reason: Every parent push dies with
  `fatal: Not a valid object name refs/remotes/origin/live` when memory's origin
  has no fetch refspec. The new pin check runs
  `merge-base --is-ancestor $pin refs/remotes/origin/live` and exits 1 on any
  status other than 0 or 1; `wire_and_push` in
  scripts/install/create-remote.sh:53 uses `remote set-url` on an origin that
  `git submodule sync` created with a url only, so no push ever writes the
  tracking ref. Fix: have `wire_and_push` add `remote.origin.fetch` when absent,
  and have the pin check report a missing `origin/live` in gitlore's own words.
- Failure scenario: Local-only install, then `git submodule sync` (copies the
  placeholder into remote.origin.url, no fetch refspec), then
  `create-remote.sh memory url <bare>`. Memory's live is pushed,
  `git for-each-ref refs/remotes` in memory is empty, and `git push origin main`
  exits 1 with the fatal above. Reproduced in a temp fixture; before this change
  the same push passed.
- Probed: by the review, and re-run by slice B through the real `run.sh` —
  reproduced, with one correction to the scenario. A bare `git submodule sync`
  in the installing repo is a no-op (the install never writes
  `submodule.gitlore-memory.url` to the parent's `.git/config`, so the submodule
  is inactive and sync skips it; memory's origin stayed empty and the later
  url-mode wiring got a normal fetch refspec and tracking ref). The failure
  needs `git submodule init` (or `update --init`) first, then `sync`: origin is
  then the absolutized placeholder with no fetch refspec, url mode `set-url`s
  it, `for-each-ref refs/remotes` is empty, and `git push origin main` exits 1
  with the fatal. The in-slice half (create-remote.sh:53) is B2 in the slice
  file.

## O2 — scripts/git-hooks/pre-push:38 — important

- Reason: A repo whose memory url is relative is refused on every push, with no
  override, when the parent's remote url is not a plain multi-level path.
  `gitlore_resolve_submodule_url` cuts the base at `/` only and keeps a trailing
  slash, and `gitlore_submodule_base_url` (line 56) falls back to origin where
  git uses the cwd, so the result differs from what `git submodule sync` wrote
  into memory's origin. Fix: mirror git's `relative_url` (strip one trailing `/`
  from the base, chop at `:` when no `/` is left, join with `:` then) and its
  default-remote rule.
- Failure scenario: Compared against real `git submodule sync` for
  `../repo-memory.git`: base `git@host:repo.git` gives git
  `git@host:repo-memory.git`, hook `git@host:repo.git/repo-memory.git`; base
  `https://host/org/repo/` gives git `https://host/org/repo-memory.git`, hook
  `https://host/org/repo/repo-memory.git`; `../../o2/mem.git` on
  `git@host:org/repo.git` gives git `git@host:o2/mem.git`, hook
  `git@host:org/o2/mem.git`; `branch.<cur>.remote = .` gives git a cwd-based
  path, hook the origin-based one. Each mismatch is a refusal on every push.
- Probed: by the review (compared against real `git submodule sync`). Not re-run
  by slice B.

## O3 — scripts/git-hooks/pre-push:81 — important

- Reason: A pushed tip whose `.gitmodules` has a syntax error ahead of the
  memory key skips the url check, the pin check, or both, and the push goes
  through. `git config --blob … --get` exits 1 on `bad config line`, the same
  status as a missing key, so `gitlore_tip_memory_entry` returns 1 and the
  caller `continue`s; the status-2 abort is only reached by the test's stubbed
  128 (tests/pre_push_foreign_pin.bats:395). Fix: validate the blob first with
  `git config --blob "$tip:.gitmodules" --list` (exits 128 on a parse error) and
  return 2 on failure.
- Failure scenario: A merge of a contributor PR leaves conflict markers around
  the `url =` line and is committed: `--get …url` exits 1 with
  `error: bad config line 3`, the url check is skipped and the foreign url is
  published. With the marker above the `[submodule "gitlore-memory"]` header,
  `--get …path` exits 1 too and a foreign pin is published. Exit codes confirmed
  on git 2.47.3.
- Probed: by the review (exit codes on git 2.47.3). Not re-run by slice B. The
  review adds: the fail-open applies only when the parse error sits before the
  key being read; an error after it still returns the value with status 0.

## O4 — scripts/git-hooks/pre-push:6 — important

- Reason: The foreign pin and url checks silently never run when the hook
  manager does not hand git's stdin to the hook: `pushed_refs` is empty, `tips`
  is empty, and the hook exits 0. scripts/hook-manager/wire-lefthook.sh:30 and
  :47 write only `run`, without `use_stdin: true`;
  scripts/hook-manager/wire-direct.sh:76 appends the exec line after an existing
  hook body, which may already have drained stdin (git-lfs's
  `git lfs pre-push "$@"`); wire-overcommit.sh needs the same check. Fix: set
  `use_stdin: true` in the lefthook entry, and in the direct stub capture stdin
  ahead of the existing body and replay it to both.
- Failure scenario: Running the hook with stdin from /dev/null on a branch whose
  tip carries a foreign pin exits 0 with no output (reproduced). lefthook was
  not available to run here; its documented default gives a command no stdin
  unless `use_stdin: true`. A repo with the stock git-lfs pre-push hook plus the
  appended gitlore line gets the same empty stdin.
- Probed: by the review for the empty-stdin exit 0; the lefthook default is read
  from its documentation, not run. Not re-run by slice B.

## O5 — scripts/git-hooks/pre-push:165 — important

- Reason: Both checks are skipped for every pushed ref when the checked-out
  branch's own `.gitmodules` has no gitlore-memory entry, although D99 says the
  refusal holds on any branch. `mempath` comes from the working tree's
  `.gitmodules`: empty, it disables the url check (line 115) and exits 0 before
  the pin check, even though the module store exists. Fix: when `mempath` is
  empty but the module store exists, run both checks against the module store,
  as the session-less branch already does for its ancestry test.
- Failure scenario: On an orphan `pages` branch (or any pre-gitlore release
  branch) in a clone with `.git/modules/gitlore-memory` present,
  `git push origin bad`, where `bad`'s tip pins a commit memory's store does not
  hold, exits 0 and the remote receives the tip. Reproduced in a temp fixture.
- Probed: by the review. Not re-run by slice B.

## O6 — scripts/git-hooks/pre-push:127 — important

- Reason: A tag made before memory's url changed can never be pushed, and the
  refusal's remedies (merge the move, or commit the current url on this ref) do
  not apply to a tag. The url check refuses any tip whose `.gitmodules` url
  differs from memory's current origin, including a local-only placeholder after
  a remote is wired; the pin check (line 190) does the same for a tip whose pin
  sits on pre-rewrite history after a memory rewrite (D61). The node's claim
  that a way through exists without an override does not hold for these refs.
  Fix: decide the rule for refs that cannot be amended, for example warn rather
  than refuse for `refs/tags/*`, or accept a url that an ancestor of memory's
  current `.gitmodules` history recorded.
- Failure scenario: `git tag v1`, then move memory with set-url, sync and
  commit, then `git push origin main v1`: refused with
  `refused to push refs/tags/v1: its .gitmodules names <old> for memory, but memory's remote is <new>`,
  and the whole push fails. Reproduced. `git push --tags` or `--mirror` to a new
  remote hits the same on every older ref.
- Probed: by the review. Not re-run by slice B.

## O7 — scripts/git-hooks/pre-push:127 — important

- Reason: A clone whose memory origin names the same repository in a different
  spelling than `.gitmodules` is refused on every push. `gitlore_same_repo_url`
  only normalises github.com ssh and https forms and compares everything else as
  written; it was a diagnostic comparison and is now a hard gate with no
  override. Fix: normalise host case and scp/ssh/https forms for any host before
  comparing, or compare against `remote.origin.pushurl`-style alternates; at
  least say in the refusal that the two urls may name the same repository.
- Failure scenario: `gitlore_same_repo_url` returns differ for
  `https://gitlab.com/o/m.git` vs `git@gitlab.com:o/m.git`,
  `https://GitHub.com/o/m.git` vs `git@github.com:o/m.git`,
  `https://github.com/O/M.git` vs `git@github.com:o/m.git`, and `/srv/x/m.git`
  vs `file:///srv/x/m.git` (run against the function). A GitLab collaborator who
  set memory's origin to ssh for push access, the pattern D64 supports on
  GitHub, has every parent push refused.
- Probed: by the review (run against the function). Not re-run by slice B.

## O8 — scripts/git-hooks/pre-push:115 — nit (low)

- Reason: With an empty or non-git `.git/modules/gitlore-memory` directory, the
  url check compares against the parent repository's own origin and refuses
  every tip. `[ -d "$modstore" ]` is the only guard, and `git -C` into a
  directory inside `.git` that is not a git dir walks up to the parent's `.git`.
  Fix: guard with `git -C "$modstore" rev-parse --git-dir` resolving to the
  module store itself (or `[ -f "$modstore/HEAD" ]`) before reading its config.
- Failure scenario: `mkdir -p .git/modules/gitlore-memory` in a repo with origin
  `https://example.com/parent.git`:
  `git -C .git/modules/gitlore-memory config --get remote.origin.url` prints the
  parent's url with status 0 (reproduced). A push is then refused with the
  parent's url named as 'memory's remote'.
- Probed: by the review. Not re-run by slice B.

## O9 — scripts/git-hooks/pre-push:134-135 — medium (slice-B probe, not from the review)

- Reason: The url refusal's own remedy, `git submodule set-url <mempath> <url>`
  then `git submodule sync <mempath>`, does not move memory's origin in a
  repository that ran `/gitlore:install` itself, so following it ends in the
  same refusal. `git submodule sync` (which `set-url` also runs) only touches a
  submodule with a url in the parent's `.git/config`;
  `scripts/install/init-submodule.sh` builds the submodule by hand and never
  writes `submodule.gitlore-memory.url` there, so the submodule is inactive and
  sync skips it without a word. The lock-in test
  `a deliberate url move through set-url then sync passes and moves memory's push`
  (tests/pre_push_foreign_pin.bats:357) passes because its fixture
  (`tests/helpers/fixtures.bash:184`) is built with a real `git submodule add`,
  which activates the submodule; the install path is not what it exercises. Fix
  candidates: have install write the parent-side `submodule.gitlore-memory.url`
  (what `git submodule init` does), or have the refusal name
  `git -C <mempath> remote set-url origin <url>`; and drive the remedy test
  through `run.sh`.
- Failure scenario: `run.sh memory url <bare1>` in a parent with an origin,
  commit, push (passes). `git config --get submodule.gitlore-memory.url` in the
  parent prints nothing. `git submodule set-url memory <bare2>` and
  `git submodule sync memory` print nothing; `.gitmodules` now names `<bare2>`
  while `git -C memory config --get remote.origin.url` is still `<bare1>`.
  Commit and `git push origin main`: exit 1,
  `refused to push refs/heads/main: its .gitmodules names <bare2> for memory, but memory's remote is <bare1>. To move memory deliberately, run git submodule set-url … then git submodule sync …`
  — the commands just run. A clone that ran `git submodule update --init` is not
  affected.
- Probed: yes, by slice B, through the real `run.sh` and the wired pre-push hook
  in a temp fixture (git 2.47.3).

## Review focus leads, as the review answered them

- Malformed `.gitmodules` exits 1: confirmed, it is O3.
- `gitlore_memory_remote_name` without a parent origin: not reachable; its only
  caller is the `auto` arm of `scripts/install/create-remote.sh` (line 98),
  behind the new origin check. Slice B's own check of this lead is in the slice
  file.
- No CLAUDE.md convention violation met the review's quote-the-rule bar.
