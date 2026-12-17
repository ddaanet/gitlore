# Release review 6fb69ec4, slice B — in-slice findings

Target `main...dev` at 6fb69ec4. Slice:
`scripts/install/{create-remote.sh, init-submodule.sh,launcher-shim}`,
`scripts/lib/{util-config.sh,util.sh}`,
`scripts/cc-hooks/{session-start.sh,plugin-upgrade-batch.sh}`, their tests, and
the slice's docs and plan.

Sources: `/code-review high main...dev` through the Skill tool (it took the
target; nine findings, eight of them on `scripts/git-hooks/pre-push`, kept
verbatim in `review-6fb69ec4-B-outside.md`), then a read of the slice's diff and
probes of my own, since the review returned one finding in the slice. Every
probe ran in a temp fixture under `$TMPDIR` through a symlinked copy of the test
harness (gh mocked, `HOME` isolated); nothing ran against the checkout. No high
finding in the slice.

## Lead: `gitlore_memory_remote_name` without a parent origin

Not reachable, and it would not abort if it were. Probed.

- Callers: one, `scripts/install/create-remote.sh:98`, inside the `auto` arm's
  `elif`, after line 94 has taken the no-origin case to `local_only_notice`.
  `url` and `local` never call it. No other script, skill, command or hook names
  it (grep over `scripts bin skills commands hooks`).
- Probe, parent with no origin, memory installed local-only, gh mocked as
  present and authenticated: `create-remote.sh memory local` exits 0 with the
  local-only notice; `auto` exits 0 with the same notice and no gh call at all;
  `url <bare>` exits 0, wires origin and `.gitmodules`, pushes `live`; an
  unknown mode exits 1 with its own message. No abort in any mode.
- The function itself, no origin, under `set -euo pipefail`: called bare it
  exits 1 silently at `url=$(git config --get remote.origin.url)`; called the
  way create-remote.sh calls it, `repo_name=$(gitlore_memory_remote_name)`, it
  exits 0 and prints `-memory`, because bash drops errexit inside a command
  substitution. So a future caller that skipped the origin check would not
  abort: it would ask gh for a repository named `-memory`. Not a finding at this
  tip; the comment "Only called when the parent has an origin" is the only
  guard.

## B1 — scripts/install/init-submodule.sh:47 — low (the review's `nit`)

- Reason: the leftover refusal states that `.git/modules/gitlore-memory` "is the
  git directory of a memory submodule removed earlier" and hands over an
  `rm -rf` for it, when it can be the live store of a branch that is not checked
  out.
- Review's text, verbatim: "Install tells the user the module directory is 'the
  git directory of a memory submodule removed earlier' and prints an `rm -rf`
  for it, when it can be the live store of a branch that is not checked out. The
  check keys on the checked-out `.gitmodules` having no entry and no gitfile at
  the path, which is also true on a pre-gitlore branch of a repo where another
  branch has gitlore installed. Fix: word the message for both cases and name
  the check (`git log --all -- .gitmodules`, unpublished commits in the store)
  before offering the delete."
- Failure scenario (review): "A clone with memory initialised on `main`; the
  user checks out an older branch without the `.gitmodules` entry and runs
  `/gitlore:install`. The refusal states the store was removed and offers
  `rm -rf .git/modules/gitlore-memory`; an agent following it deletes the store
  `main` uses, with any memory commits not yet pushed."
- Probed: yes, reproduced, with the reach narrowed. In a clone that ran
  `git submodule update --init`, with one unpublished memory commit, then
  `git checkout --recurse-submodules` to a pre-gitlore branch: `memory/` is
  gone, the module store stays, `run.sh memory local` exits 1 with both lines,
  and `git --git-dir=.git/modules/gitlore-memory log --all --not --remotes`
  still lists the unpublished commit the `rm -rf` would delete. In the
  repository that ran the install itself the refusal is not reached this way:
  the hand-built submodule is inactive there, so a plain or a recursive checkout
  leaves `memory/` and its gitfile in place and install takes the "partial prior
  install — resuming" path instead (probed both). It needs the clone plus a
  recursive checkout, or a `memory/` deleted by hand.

## B2 — scripts/install/create-remote.sh:53-54 — medium (in-slice half of O1)

- Reason: `wire_and_push` repoints an existing origin with `remote set-url`,
  which adds no fetch refspec, so on an origin that `git submodule sync` created
  from the placeholder (url only) `push -u origin live` writes no
  `refs/remotes/origin/live`. The line is not new; the new pin check at
  `scripts/git-hooks/pre-push:190` is what makes it fatal.
- Failure scenario: local-only install, commit, `git submodule init`,
  `git submodule sync` (memory's origin becomes the absolutized placeholder,
  `remote.origin.fetch` empty), `create-remote.sh memory url <bare>` exits 0 and
  pushes `live`; `remote.origin.fetch` is still empty and
  `git -C memory for-each-ref refs/remotes` prints nothing. Add a parent origin
  and `git push origin main`: exit 1,
  `fatal: Not a valid object name refs/remotes/origin/live`.
- Probed: yes, through `run.sh` and the wired hook. A bare `git submodule sync`
  without the `init` is a no-op in the installing repo and leaves url mode on
  the `remote add` branch, which is sound (fetch refspec and tracking ref both
  present; probed as the contrast). Fix site named by the review: add
  `remote.origin.fetch` in `wire_and_push` when absent.

## B3 — scripts/install/init-submodule.sh:101-119 — medium (in-slice half of O9)

- Reason: the hand-built submodule is never made active in the parent's
  `.git/config` (no `submodule.gitlore-memory.url`), so `git submodule sync` and
  `git submodule set-url` skip it silently. This release's url refusal names
  exactly those two commands as the way to move memory, and its lock-in test
  runs on a `git submodule add` fixture where they work.
- Failure scenario and probe: O9 in `review-6fb69ec4-B-outside.md` — in a repo
  installed through `run.sh`, set-url plus sync leave memory's origin on the old
  url and the next push is refused with the instruction to run the same two
  commands. Reproduced.
- Not in this diff's lines; listed because one of the two fixes lands here.

## B4 — docs/references/memory-redirect.md:38-39 — low

- Reason: the shim listing's comment for the `--settings` passthrough points at
  the wrong bullet: "any launch with a --settings of the user's own: exec … (see
  "Remote Control takes a file after the verb" below)". The bullet that states
  the rule is "A `--settings` of the user's own passes the launch through" (line
  100); the Remote Control bullet no longer mentions it, since this diff moved
  the sentence out.
- Failure scenario: a reader following the pointer to learn why a plain
  `claude --settings x` is unredirected lands on a bullet about a settings file
  after the verb and finds nothing on it.
- Probed: read only (both bullets and the listing at this tip).

## B5 — docs/references/memory-redirect-decisions.md:22-30 — low

- Reason: the node's opening `*Rejected:*` list names 16 alternatives and its
  body holds 18. Missing by name: "Remote Control's settings file in a temp
  directory or `~/.gitlore/`" (line 113) and "Merging the user's `--settings`
  into the redirect" (line 118). `docs/decisions.md` now delegates the cluster
  to this node on the stated ground that it "names its rejected alternatives",
  and the project rule is every rejected alternative by name.
- Failure scenario: an agent weighing "merge the user's settings into the
  shim's" reads the index and the node's opening, as instructed, finds no such
  rejected alternative and proposes it again.
- Probed: read, plus `tools/check-docs-links.py` run read-only (exit 0, all
  drift counts 0): the checker compares decision numbers, not alternative names,
  so no gate sees this. The omission predates the release (the same 16 sat in
  `docs/decisions.md` on main); this diff moved the list and reworded the second
  missing alternative.

## B6 — plans/2026-12-17-cross-repo-parent-merge.md (Gaps) — low

- Reason: the cross-repo question's Gaps paragraph says "nothing stops a foreign
  gitlink or memory url landing on main; a pre-push refusal is decided and
  planned in plans/2026-12-05-pre-push-foreign-pin.md". 571f843c, in this same
  range, implements it (D99, `docs/references/pre-push-foreign-pin.md`).
- Failure scenario: a session reading the open questions takes the refusal as
  unbuilt and plans it again, or reports the gap as open.
- Probed: read, against `git log main..dev -- scripts/git-hooks/pre-push`.

## Read and found sound

- The slice's suites pass at this tip, run with bare `bats` into a temp TAP file
  (no gate file written): install_remote, install_run, launcher_shim, lib_util,
  cc_hook_session_start, cc_hook_session_start_stray_memory and
  cc_hook_plugin_upgrade, 193 ok and 0 not ok; integration_clone_restore, 2 ok.
  That is those eight files, not a `precommit`.

- `.gitlore/bin/claude` is byte-identical to `scripts/install/launcher-shim`
  (`cmp`).
- launcher-shim: the `--settings` scan now covers every launch and both
  spellings; `--setting-sources` does not match; the Remote Control passthrough
  is unchanged in effect and still has its test (launcher_shim.bats:398). The
  premise that Claude Code keeps only the last `--settings` is the doc's own
  (2.1.337) and was not re-run here: it needs a paid launch.
- util.sh / plugin-upgrade-batch.sh / session-diagnostics.sh: no `$HOME/.claude`
  literal is left in `scripts/`; both readers go through
  `gitlore_cc_config_dir`. `tests/helpers/setup.bash` unsets an inherited
  `CLAUDE_CONFIG_DIR`.
- The new tests discriminate: each fails on the pre-change code (auto mode would
  have created the remote; the record under `HOME=.nohome` would miss the cache
  prefix; the shim would have injected). The one `! grep` in install_remote.bats
  is the test's last command, so it does assert.
- session-start.sh: wording only; the suite's regexes match both arms.
- installation.md, memory-remote.md, configuration.md, session.md,
  session-decisions.md, cc-memory-retrieval.md, plugin-upgrade-notice.md: agree
  with the scripts at this tip; no reference to the retired
  `plans/2026-11-13-parked-red-tests` files is left anywhere in the tree.
