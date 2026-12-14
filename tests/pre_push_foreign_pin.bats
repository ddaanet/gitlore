#!/usr/bin/env bats
# The parent pre-push hook refuses a pushed tip whose memory gitlink is not on
# memory's `origin/live` (plans/2026-12-05-pre-push-foreign-pin.md).
# Every push here is a real `git push` through the hook as an install leaves it:
# the common-dir wrapper from emit-wrappers.sh, a `.git/hooks/pre-push` running
# the gate line the install command gives the agent, `gitlore.hooksDir` naming
# this checkout's hooks. So the hook sees git's own stdin, and a test that passes
# because the hook never ran is caught by the first test, which needs the hook to
# publish memory.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures

setup() {
  setup_tmp_repo
  # The refusals name the memory url on the user channel only (gitlore_say_for_agent_or_user).
  unset CLAUDECODE
  make_parent_with_memory
  MEMORY_REMOTE="$TMP_REPO/.bare-memory.git"
  [ "$(git -C memory config --get remote.origin.url)" = "$MEMORY_REMOTE" ]
  git -C memory push -q origin live
  # The fixture repoints .gitmodules at this copy in the working tree only; HEAD
  # records the template's, which a pushed branch off HEAD would carry.
  git add .gitmodules
  git commit -q -m "record this copy's memory url"
  # A space in every remote path: the pushes then run on whitespace-bearing urls.
  REMOTES="$BATS_TEST_TMPDIR/re motes"
  PARENT_REMOTE="$REMOTES/parent.git"
  git init -q --bare "$PARENT_REMOTE"
  git remote add origin "$PARENT_REMOTE"
  wire_hook
  # Baseline: the parent's pin is memory's live, already on the remote.
  git push -q -u origin main
}

teardown() {
  teardown_tmp_repo
}

# Wire the hook into the current repository as an install does.
wire_hook() {
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
  bash "$PLUGIN_ROOT/scripts/emit-wrappers.sh"
  # shellcheck disable=SC2016  # literal hook text; the hook expands it
  printf '#!/usr/bin/env sh\n"$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"\n' > .git/hooks/pre-push
  chmod +x .git/hooks/pre-push
  [ -x "$(git rev-parse --git-common-dir)/gitlore-pre-push" ]
}

# Advance memory's live and HEAD together by one commit, unpublished.
advance_memory() {
  git -C memory commit -q --allow-empty -m "fact $1"
  git -C memory branch -f live HEAD
}

# Print a memory commit off live, published on the memory remote's branch $1.
memory_commit_off_live() {
  local sha
  sha=$(git -C memory commit-tree -p live -m "off live" "$(git -C memory rev-parse 'live^{tree}')")
  git -C memory push -q origin "$sha:refs/heads/$1"
  printf '%s\n' "$sha"
}

# Print a commit that memory's store does not hold.
foreign_commit() {
  local dir="$BATS_TEST_TMPDIR/foreign"
  git init -q "$dir"
  git -C "$dir" commit -q --allow-empty -m "contributor's own memory"
  git -C "$dir" rev-parse HEAD
}

# Commit gitlink $1 for memory in the parent on the current branch.
pin_memory() {
  git update-index --cacheinfo "160000,$1,memory"
  git commit -q -m "pin memory at $1"
}

remote_ref() {
  git --git-dir="$PARENT_REMOTE" rev-parse -q --verify "$1" || true
}

@test "the wired hook publishes memory's live before a parent push carrying its pin" {
  advance_memory 1
  pin_memory "$(git -C memory rev-parse live)"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$(git -C memory rev-parse live)" ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

@test "a pin on a memory branch other than live is refused, naming the ref and the pin" {
  git checkout -q -b stray-pin
  pin=$(memory_commit_off_live side)
  pin_memory "$pin"
  run --separate-stderr git push -q origin stray-pin
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"stray-pin"* ]]
  [[ "$stderr" == *"${pin:0:7}"* ]]
  [[ "$stderr" == *"live"* ]]
  [ -z "$(remote_ref stray-pin)" ]
}

@test "an agent's pin refusal names the ref, the pin and live, and no url" {
  git checkout -q -b stray-pin
  pin=$(memory_commit_off_live side)
  pin_memory "$pin"
  CLAUDECODE=1 run --separate-stderr git push -q origin stray-pin
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"stray-pin"* ]]
  [[ "$stderr" == *"${pin:0:7}"* ]]
  [[ "$stderr" == *"live"* ]]
  # The memory url only: git's own "failed to push" line names the parent remote.
  [[ "$stderr" != *"$MEMORY_REMOTE"* ]]
  [ -z "$(remote_ref stray-pin)" ]
}

# Nothing on today's push path reads the hook's stdin, so a copy of the plugin
# whose gitlore_push_stores drains it stands in for one that does (ssh, a
# credential prompt): the refs must have been read before it runs.
@test "the pushed refs are read before the memory push can consume stdin" {
  plugin="$BATS_TEST_TMPDIR/plugin"
  mkdir -p "$plugin"
  cp -R "$PLUGIN_ROOT/scripts" "$plugin/"
  cat >> "$plugin/scripts/lib/resolve-push.sh" <<'EOF'
eval "$(declare -f gitlore_push_stores | sed '1s/gitlore_push_stores/_gitlore_push_stores_orig/')"
gitlore_push_stores() { cat >/dev/null; : > "$PLUGIN_ROOT/drained"; _gitlore_push_stores_orig "$@"; }
EOF
  git config gitlore.hooksDir "$plugin/scripts/git-hooks"
  git checkout -q -b stray-pin
  pin_memory "$(memory_commit_off_live side)"
  run --separate-stderr git push -q origin stray-pin
  # The drain ran: the copy, not the checkout's hook, served the push.
  [ -e "$plugin/drained" ]
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"stray-pin"* ]]
  [ -z "$(remote_ref stray-pin)" ]
}

@test "a pin memory's store does not hold is refused like a pin off live" {
  git checkout -q -b stray-pin
  pin=$(foreign_commit)
  pin_memory "$pin"
  run --separate-stderr git push -q origin stray-pin
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"stray-pin"* ]]
  [[ "$stderr" == *"${pin:0:7}"* ]]
  [[ "$stderr" == *"live"* ]]
  # The refusal, not merge-base's exit 128 aborting the hook under set -e.
  [[ "$stderr" != *"fatal:"* ]]
  [ -z "$(remote_ref stray-pin)" ]
}

@test "memory's own live is published even when the parent push is refused" {
  advance_memory 1
  git checkout -q -b stray-pin
  pin_memory "$(memory_commit_off_live side)"
  run --separate-stderr git push -q origin stray-pin
  [ "$status" -ne 0 ]
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$(git -C memory rev-parse live)" ]
}

@test "a pin that is an ancestor of origin/live passes" {
  advance_memory 1
  old=$(git -C memory rev-parse live)
  advance_memory 2
  git -C memory push -q origin live
  pin_memory "$old"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

@test "only the tip's pin is checked: a stray pin an earlier commit carried passes" {
  pin_memory "$(memory_commit_off_live side)"
  pin_memory "$(git -C memory rev-parse live)"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

@test "a tip with no memory gitlink and no .gitmodules passes" {
  blob=$(echo x | git hash-object -w --stdin)
  tree=$(printf '100644 blob %s\tf\n' "$blob" | git mktree)
  tip=$(git commit-tree -m "no memory here" "$tree")
  run --separate-stderr git push -q origin "$tip:refs/heads/no-memory"
  [ "$status" -eq 0 ]
  [ "$(remote_ref no-memory)" = "$tip" ]
  # No `.gitmodules` to read: git's "unable to resolve config blob" never prints.
  [ -z "$stderr" ]
}

@test "deleting a remote ref passes" {
  git push -q origin main:refs/heads/doomed
  run --separate-stderr git push -q origin :doomed
  [ "$status" -eq 0 ]
  [ -z "$(remote_ref doomed)" ]
}

@test "a pushed ref naming no commit is skipped" {
  git tag blob-tag "$(echo x | git hash-object -w --stdin)"
  run --separate-stderr git push -q origin refs/tags/blob-tag
  [ "$status" -eq 0 ]
  [ -n "$(remote_ref refs/tags/blob-tag)" ]
}

@test "an annotated tag is peeled to its commit and its pin checked" {
  git checkout -q -b stray-pin
  pin=$(memory_commit_off_live side)
  pin_memory "$pin"
  git tag -a -m "tagged" stray-tag
  git checkout -q main
  run --separate-stderr git push -q origin refs/tags/stray-tag
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"stray-tag"* ]]
  [[ "$stderr" == *"${pin:0:7}"* ]]
  [ -z "$(remote_ref refs/tags/stray-tag)" ]
}

@test "a push of several refs is refused when one carries a stray pin, naming only that one" {
  git branch fine-branch
  git checkout -q -b stray-pin
  pin_memory "$(memory_commit_off_live side)"
  run --separate-stderr git push -q origin fine-branch stray-pin
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"stray-pin"* ]]
  [[ "$stderr" != *"fine-branch"* ]]
  [ -z "$(remote_ref stray-pin)" ]
  [ -z "$(remote_ref fine-branch)" ]
}

# Stdin lines come in command-line order: with the bad ref first, a hook that
# checks only what its read loop left behind sees the good one.
@test "a push of several refs is refused when the first carries a stray pin" {
  git branch fine-branch
  git checkout -q -b stray-pin
  pin_memory "$(memory_commit_off_live side)"
  run --separate-stderr git push -q origin stray-pin fine-branch
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"stray-pin"* ]]
  [ -z "$(remote_ref stray-pin)" ]
}

# The pin is read where the pushed tip's own .gitmodules puts memory, which a
# checkout still at the old path cannot see.
@test "a tip that moves memory's path and carries a foreign pin is refused" {
  git checkout -q -b moved-path
  pin=$(foreign_commit)
  git rm -q --cached memory
  git config -f .gitmodules submodule.gitlore-memory.path "moved memory"
  git add .gitmodules
  git update-index --add --cacheinfo "160000,$pin,moved memory"
  git commit -q -m "move memory and pin it foreign"
  # Pushed from main, whose memory sits at the old path.
  git checkout -q main
  run --separate-stderr git push -q origin moved-path
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"moved-path"* ]]
  [[ "$stderr" == *"${pin:0:7}"* ]]
  [ -z "$(remote_ref moved-path)" ]
}

@test "memory with no remote skips the pin check" {
  git -C memory remote remove origin
  pin_memory "$(foreign_commit)"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

@test "a tip whose .gitmodules has no memory entry skips the pin check" {
  git checkout -q -b other-module
  git config -f .gitmodules --remove-section submodule.gitlore-memory
  git config -f .gitmodules submodule.other.path other
  git config -f .gitmodules submodule.other.url "$REMOTES/other.git"
  git add .gitmodules
  git commit -q -m "only another submodule"
  # Pushed from main, whose .gitmodules registers memory: otherwise the hook's
  # no-submodule exit passes the test without reaching the pin check.
  git checkout -q main
  run --separate-stderr git push -q origin other-module
  [ "$status" -eq 0 ]
  [ "$(remote_ref other-module)" = "$(git rev-parse other-module)" ]
}

@test "a worktree without memory checked out warns on a stray pin and lets the push through" {
  wt="$BATS_TEST_TMPDIR/wt"
  git worktree add -q -b wt-branch "$wt" >/dev/null
  pin=$(memory_commit_off_live side)
  cd "$wt"
  [ ! -e memory/.git ]
  pin_memory "$pin"
  run --separate-stderr git push -q origin wt-branch
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"not checked out"* ]]
  [ "$(remote_ref wt-branch)" = "$(git rev-parse wt-branch)" ]
}

# A branch not checked out: the hook reads the pushed tip's own blob. A garbage
# line ahead of the gitlore-memory section makes `git config --blob --get` exit
# 1, the status of a missing key, so only a parse of the whole blob tells a
# malformed .gitmodules from a tip with no memory entry.
@test "a tip whose .gitmodules is malformed and carries a foreign pin is refused, not skipped" {
  git checkout -q -b garbled
  pin=$(foreign_commit)
  pin_memory "$pin"
  { printf 'garbage line\n'; cat .gitmodules; } > .gitmodules.new
  mv .gitmodules.new .gitmodules
  git add .gitmodules
  git commit -q -m "garble .gitmodules"
  git checkout -q main
  run --separate-stderr git push -q origin garbled
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"could not read "*".gitmodules, so the memory pin cannot be checked."* ]]
  [ -z "$(remote_ref garbled)" ]
}

# The same origin while another clone has published to memory's live: the
# refused push is told apart as behind only off an origin/live the fetch moved.
@test "memory with no fetch refspec takes a remote live that moved, then pushes" {
  git -C memory config --unset-all remote.origin.fetch
  local other="$BATS_TEST_TMPDIR/other-memory"
  git clone -q -b live "$MEMORY_REMOTE" "$other"
  git -C "$other" commit -q --allow-empty -m "another clone's fact"
  git -C "$other" push -q origin live
  git commit -q --allow-empty -m "something to push"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(git -C memory rev-parse live)" = "$(git -C "$other" rev-parse live)" ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

# An origin `submodule sync` made holds a url and no fetch refspec, so neither
# a plain fetch nor the push moves origin/live: the push must still judge the
# pin against what it just published, not a tracking ref left behind.
@test "memory with no fetch refspec passes a pin the push just published" {
  git -C memory config --unset-all remote.origin.fetch
  advance_memory 1
  pin_memory "$(git -C memory rev-parse live)"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$(git -C memory rev-parse live)" ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

# Serve the pushes from a copy of the plugin whose hook sees every write of
# memory's origin/live do nothing: the fetch and the post-push update both set
# it, so only a stub leaves the push with no tracking ref to judge the pin by.
stub_no_tracking_ref() {
  plugin="$BATS_TEST_TMPDIR/plugin"
  mkdir -p "$plugin"
  cp -R "$PLUGIN_ROOT/scripts" "$plugin/"
  cat >> "$plugin/scripts/lib/util.sh" <<'STUB'
git() { case "$*" in *"refs/remotes/origin/live"*) case "$*" in *" fetch "*|*" update-ref "*) return 0 ;; esac ;; esac; command git "$@"; }
STUB
  git config gitlore.hooksDir "$plugin/scripts/git-hooks"
}

@test "the module-store arm with no origin/live tracking ref is refused in gitlore's words, naming the fetch" {
  # The module-store arm: it pushes nothing to memory, so origin/live is all
  # there is to judge a pin by.
  stub_no_tracking_ref
  git -C memory config --unset-all remote.origin.fetch
  git -C memory update-ref -d refs/remotes/origin/live
  git commit -q --allow-empty -m "something to push"
  printf 'garbage line\n' >> .gitmodules
  run --separate-stderr git push -q origin main
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"origin/live"* ]]
  [[ "$stderr" == *"fetch origin +refs/heads/live:refs/remotes/origin/live"* ]]
  [[ "$stderr" == *"$MEMORY_REMOTE"* ]]
  [[ "$stderr" != *"Not a valid object name"* ]]
  [ "$(remote_ref main)" != "$(git rev-parse main)" ]
}

# The working tree's .gitmodules names no memory path, yet the module store
# exists: the pin check runs against the store, since D99 holds on any branch.
@test "a malformed working-tree .gitmodules does not skip the pin check of a foreign pin" {
  git checkout -q -b foreign-pin
  pin_memory "$(foreign_commit)"
  git checkout -q main
  printf 'garbage line\n' >> .gitmodules
  run --separate-stderr git push -q origin foreign-pin
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"its memory pin"*"is not on the memory remote's live"* ]]
  [ -z "$(remote_ref foreign-pin)" ]
}

@test "a checked-out branch without a memory entry does not skip the pin check of a foreign pin" {
  git checkout -q -b foreign-pin
  pin_memory "$(foreign_commit)"
  git checkout -q main
  git checkout -q --orphan no-memory
  git rm -rq --cached .
  rm -f .gitmodules
  git commit -q --allow-empty -m "orphan without memory"
  [ ! -e .gitmodules ]
  run --separate-stderr git push -q origin foreign-pin
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"its memory pin"*"is not on the memory remote's live"* ]]
  [ -z "$(remote_ref foreign-pin)" ]
}

@test "a malformed working-tree .gitmodules still passes a pin on live" {
  git checkout -q -b fine
  git commit -q --allow-empty -m "no pin change"
  printf 'garbage line\n' >> .gitmodules
  run --separate-stderr git push -q origin fine
  [ "$status" -eq 0 ]
  [ "$(remote_ref fine)" = "$(git rev-parse fine)" ]
}

@test "no memory entry and no module store lets the push through" {
  git checkout -q --orphan no-memory
  git rm -rq --cached .
  rm -f .gitmodules
  git commit -q --allow-empty -m "orphan without memory"
  rm -rf "$(git rev-parse --git-common-dir)/modules/gitlore-memory"
  run --separate-stderr git push -q origin no-memory
  [ "$status" -eq 0 ]
  [ "$(remote_ref no-memory)" = "$(git rev-parse no-memory)" ]
}

# Print a memory commit another clone published to the memory remote's live,
# which this clone's store neither holds nor tracks.
memory_published_elsewhere() {
  local other="$BATS_TEST_TMPDIR/other-memory"
  git clone -q -b live "$MEMORY_REMOTE" "$other"
  git -C "$other" commit -q --allow-empty -m "another clone's fact"
  git -C "$other" push -q origin live
  git -C "$other" rev-parse HEAD
}

# The module-store arm fetches live itself: push_stores, which fetches on the
# other arm, never runs there, and a stale origin/live would refuse a pin that
# is already published.
@test "a malformed working-tree .gitmodules passes a pin another clone published to live" {
  sha=$(memory_published_elsewhere)
  run ! git -C memory cat-file -e "$sha"
  git checkout -q -b published
  pin_memory "$sha"
  printf 'garbage line\n' >> .gitmodules
  run --separate-stderr git push -q origin published
  [ "$status" -eq 0 ] || { printf '%s\n' "$stderr" >&2; return 1; }
  [ "$(remote_ref published)" = "$(git rev-parse published)" ]
}

# The module store's core.worktree names memory's checkout; with that gone, a
# store addressed through it fails every git call, and a failed url read would
# pass for "no remote" and skip the check.
@test "a deleted memory checkout does not skip the pin check of a foreign pin" {
  git checkout -q -b foreign-pin
  pin_memory "$(foreign_commit)"
  git checkout -q main
  git checkout -q --orphan no-memory
  git rm -rq --cached .
  rm -rf .gitmodules memory
  git commit -q --allow-empty -m "orphan without memory"
  [ ! -e memory ]
  run --separate-stderr git push -q origin foreign-pin
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"its memory pin"*"is not on the memory remote's live"* ]]
  [[ "$stderr" != *"cannot chdir"* ]]
  [ -z "$(remote_ref foreign-pin)" ]
}

# Memory registered but its checkout deleted: the missing-checkout warning
# reads the store through the same addressing, so a pin on live is not
# misreported as unpublished.
@test "a deleted memory checkout with its pin on live pushes without the unpublished warning" {
  git commit -q --allow-empty -m "something to push"
  rm -rf memory
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"may not be on the memory remote"* ]] || { printf '%s\n' "$stderr" >&2; return 1; }
  [[ "$stderr" != *"cannot chdir"* ]]
}

# The refusal's fetch hint is a command the user pastes: run as printed from
# the repo root, it restores the tracking ref.
@test "the module-store arm's fetch hint runs as printed" {
  stub_no_tracking_ref
  git -C memory update-ref -d refs/remotes/origin/live
  git checkout -q -b pinned
  git commit -q --allow-empty -m "something to push"
  printf 'garbage line\n' >> .gitmodules
  run --separate-stderr git push -q origin pinned
  [ "$status" -ne 0 ]
  hint=${stderr#*\`}
  hint=${hint%%\`*}
  [[ "$hint" == "git --git-dir="*" fetch origin +refs/heads/live:refs/remotes/origin/live" ]] || { printf '%s\n' "$stderr" >&2; return 1; }
  eval "$hint"
  git -C memory rev-parse -q --verify refs/remotes/origin/live
}
