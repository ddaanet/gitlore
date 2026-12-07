#!/usr/bin/env bats
# The parent pre-push hook refuses a pushed tip whose memory gitlink is not on
# memory's `origin/live`, or whose `.gitmodules` memory url names another
# repository than memory's module-store origin (plans/2026-12-05-pre-push-foreign-pin.md).
# Every push here is a real `git push` through the hook as install wires it:
# the common-dir wrapper from emit-wrappers.sh, the `.git/hooks/pre-push` stub
# from wire-direct.sh, `gitlore.hooksDir` naming this checkout's hooks. So the
# hook sees git's own stdin, and a test that passes because the hook never ran
# is caught by the first test, which needs the hook to publish memory.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures

setup() {
  setup_tmp_repo
  # The refusals name urls on the user channel only (gitlore_say_for_agent_or_user).
  unset CLAUDECODE
  make_parent_with_memory
  MEMORY_REMOTE="$TMP_REPO/.bare-memory.git"
  [ "$(git -C memory config --get remote.origin.url)" = "$MEMORY_REMOTE" ]
  git -C memory push -q origin live
  # The fixture repoints .gitmodules at this copy in the working tree only;
  # HEAD still records the template's path, which the url check refuses.
  git add .gitmodules
  git commit -q -m "record this copy's memory url"
  # A space in every remote path: each url arm, the relative resolution
  # included, then runs on a whitespace-bearing url.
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

# Wire the hook into the current repository as install does.
wire_hook() {
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
  bash "$PLUGIN_ROOT/scripts/emit-wrappers.sh"
  bash "$PLUGIN_ROOT/scripts/hook-manager/wire-direct.sh"
  [ -x "$(git rev-parse --git-path hooks/pre-push)" ]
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

# Commit url $1 for memory in the parent's .gitmodules on the current branch.
record_memory_url() {
  git config -f .gitmodules submodule.gitlore-memory.url "$1"
  git add .gitmodules
  git commit -q -m "record memory url $1"
}

remote_ref() {
  git --git-dir="$PARENT_REMOTE" rev-parse -q --verify "$1" || true
}

# Point memory's origin at a fresh bare copy of its remote at directory $1.
relocate_memory_origin() {
  git clone -q --bare "$MEMORY_REMOTE" "$1"
  git -C memory remote set-url origin "$1"
}

# Push branch $1 to remote $2 (default origin) and assert it passes and the
# parent remote holds the branch tip.
push_passes() {
  run --separate-stderr git push -q "${2:-origin}" "$1"
  [ "$status" -eq 0 ]
  [ "$(remote_ref "$1")" = "$(git rev-parse "$1")" ]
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

@test "a tip with no memory gitlink and no .gitmodules passes both checks" {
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

@test "memory with no remote skips both checks" {
  git -C memory remote remove origin
  pin_memory "$(foreign_commit)"
  record_memory_url "$REMOTES/other-memory.git"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

@test "memory with a placeholder remote skips the url check" {
  git -C memory remote set-url origin ./.git/gitlore-placeholder
  record_memory_url "$REMOTES/other-memory.git"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

@test "a .gitmodules memory url naming another repository is refused, naming both and the way through" {
  other="$REMOTES/other-memory.git"
  git checkout -q -b moved-url
  record_memory_url "$other"
  # Pushed from main: the url is read at the pushed tip, not the checkout.
  git checkout -q main
  run --separate-stderr git push -q origin moved-url
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"$other"* ]]
  [[ "$stderr" == *"$MEMORY_REMOTE"* ]]
  [[ "$stderr" == *"git submodule set-url"* ]]
  [[ "$stderr" == *"git submodule sync"* ]]
  [[ "$stderr" == *"merge the change that moved it"* ]]
  [ -z "$(remote_ref moved-url)" ]
}

@test "an agent's url refusal names the ref and the way through, and no url" {
  other="$REMOTES/other-memory.git"
  git checkout -q -b moved-url
  record_memory_url "$other"
  git checkout -q main
  CLAUDECODE=1 run --separate-stderr git push -q origin moved-url
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"moved-url"* ]]
  [[ "$stderr" == *"git submodule set-url"* ]]
  [[ "$stderr" == *"git submodule sync"* ]]
  [[ "$stderr" != *"other-memory"* ]]
  [[ "$stderr" != *"$MEMORY_REMOTE"* ]]
  [ -z "$(remote_ref moved-url)" ]
}

@test "a clean tip passes while the checkout carries a foreign url" {
  git checkout -q -b moved-url
  record_memory_url "$REMOTES/other-memory.git"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

@test "a tip whose .gitmodules has no memory entry skips the url check" {
  git checkout -q -b other-module
  git config -f .gitmodules --remove-section submodule.gitlore-memory
  git config -f .gitmodules submodule.other.path other
  git config -f .gitmodules submodule.other.url "$REMOTES/other.git"
  git add .gitmodules
  git commit -q -m "only another submodule"
  # Pushed from main, whose .gitmodules registers memory: otherwise the hook's
  # no-submodule exit passes the test without reaching the url check.
  git checkout -q main
  run --separate-stderr git push -q origin other-module
  [ "$status" -eq 0 ]
  [ "$(remote_ref other-module)" = "$(git rev-parse other-module)" ]
}

@test "a deliberate url move through set-url then sync passes and moves memory's push" {
  new="$REMOTES/new-memory.git"
  git init -q --bare "$new"
  git submodule set-url memory "$new"
  git submodule sync -q memory
  [ "$(git -C memory config --get remote.origin.url)" = "$new" ]
  git add .gitmodules
  git commit -q -m "move memory"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
  [ "$(git --git-dir="$new" rev-parse live)" = "$(git -C memory rev-parse live)" ]
}

@test "a GitHub install's https .gitmodules url passes against its ssh origin" {
  ssh_url=git@github.com:example/memory.git
  git -C memory remote set-url origin "$ssh_url"
  # The ssh origin is what the check reads; its transport stays local.
  git -C memory config "url.$MEMORY_REMOTE.insteadOf" "$ssh_url"
  record_memory_url https://github.com/example/memory.git
  push_passes main
}

@test "a relative .gitmodules url resolved against the upstream remote passes when it names memory's origin" {
  relocate_memory_origin "$REMOTES/memory.git"
  record_memory_url ../memory.git
  push_passes main
}

@test "a ./ relative .gitmodules url resolves under the upstream remote's url" {
  relocate_memory_origin "$PARENT_REMOTE/memory.git"
  record_memory_url ./memory.git
  push_passes main
}

# Serve the pushes from a copy of the plugin whose hook sees `git config --blob`
# fail with status 128 for the memory key $1 (url, path). Git itself reports a
# blob it cannot load as status 1, so only a stub reaches that arm.
stub_blob_read_failure() {
  plugin="$BATS_TEST_TMPDIR/plugin"
  mkdir -p "$plugin"
  cp -R "$PLUGIN_ROOT/scripts" "$plugin/"
  cat >> "$plugin/scripts/lib/util.sh" <<STUB
git() { case "\$*" in *"config --blob"*".$1") return 128 ;; esac; command git "\$@"; }
STUB
  git config gitlore.hooksDir "$plugin/scripts/git-hooks"
}

@test "a .gitmodules url that cannot be read at a pushed tip aborts the push" {
  stub_blob_read_failure url
  git checkout -q -b other
  git commit -q --allow-empty -m "another commit"
  run --separate-stderr git push -q origin other
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"could not read "*".gitmodules, so the memory url cannot be checked."* ]]
  [ -z "$(remote_ref other)" ]
}

@test "a .gitmodules path that cannot be read at a pushed tip aborts the push" {
  stub_blob_read_failure path
  git checkout -q -b other
  git commit -q --allow-empty -m "another commit"
  run --separate-stderr git push -q origin other
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"could not read "*".gitmodules, so the memory pin cannot be checked."* ]]
  [ -z "$(remote_ref other)" ]
}

@test "a refusal prints a url without its password" {
  git checkout -q -b secret-url
  record_memory_url "https://someone:s3cret@example.com/other-memory.git"
  git checkout -q main
  run --separate-stderr git push -q origin secret-url
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"example.com/other-memory.git"* ]]
  [[ "$stderr" != *"s3cret"* ]]
}

@test "a relative .gitmodules url resolving to another repository is refused" {
  record_memory_url ../elsewhere.git
  run --separate-stderr git push -q origin main
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"elsewhere.git"* ]]
}

@test "a relative url resolves against the upstream remote, not the remote pushed to" {
  relocate_memory_origin "$REMOTES/memory.git"
  mirror="$BATS_TEST_TMPDIR/mirror/parent.git"
  git init -q --bare "$mirror"
  git remote add mirror "$mirror"
  record_memory_url ../memory.git
  run --separate-stderr git push -q mirror main
  [ "$status" -eq 0 ]
  [ -n "$(git --git-dir="$mirror" rev-parse -q --verify main)" ]
}

@test "a relative url resolves against the branch's upstream remote before origin" {
  upstream="$BATS_TEST_TMPDIR/upstream/parent.git"
  git init -q --bare "$upstream"
  git remote add up "$upstream"
  relocate_memory_origin "$BATS_TEST_TMPDIR/upstream/memory.git"
  git config branch.main.remote up
  record_memory_url ../memory.git
  push_passes main
}

@test "a relative url with neither an upstream nor an origin remote skips the url check" {
  git remote remove origin
  [ -z "$(git config --get branch.main.remote || true)" ]
  record_memory_url ../elsewhere.git
  push_passes main "$PARENT_REMOTE"
}

@test "a clone with no memory module store skips the url check" {
  clone="$BATS_TEST_TMPDIR/clone"
  git clone -q "$PARENT_REMOTE" "$clone"
  cd "$clone"
  wire_hook
  [ ! -e "$(git rev-parse --git-common-dir)/modules/gitlore-memory" ]
  record_memory_url "$REMOTES/other-memory.git"
  run --separate-stderr git push -q origin main
  [ "$status" -eq 0 ]
  [ "$(remote_ref main)" = "$(git rev-parse main)" ]
}

@test "a worktree without memory checked out still refuses a foreign url" {
  wt="$BATS_TEST_TMPDIR/wt"
  git worktree add -q -b wt-branch "$wt" >/dev/null
  cd "$wt"
  [ ! -e memory/.git ]
  record_memory_url "$REMOTES/other-memory.git"
  run --separate-stderr git push -q origin wt-branch
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"other-memory.git"* ]]
  [ -z "$(remote_ref wt-branch)" ]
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
