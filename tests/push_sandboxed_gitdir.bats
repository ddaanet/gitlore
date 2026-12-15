#!/usr/bin/env bats
# A command sandbox can leave a store's gitdir read-only while its remote stays
# writable: the push lands, and no remote-tracking ref can record it. gitlore-push
# and the parent's pre-push hook report and judge by the push's own result
# (docs/references/publishing-divergence.md).

bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/push-fixtures

PRE_PUSH="$PLUGIN_ROOT/scripts/git-hooks/pre-push"

# The frozen gitdirs would otherwise survive the removal of the fixture.
teardown() {
  chmod -R u+w "$TMP_REPO"
  teardown_tmp_repo
}

# Make memory's gitdir and each mounted tier's read-only. Last step of a
# fixture: every store must already rest with HEAD at `live`.
# Args: tier names.
freeze_stores() {
  local store gitdir
  for store in memory "${@/#/memory/}"; do
    [ "$(git -C "$store" rev-parse HEAD)" = "$(git -C "$store" rev-parse live)" ]
    gitdir=$(git -C "$store" rev-parse --absolute-git-dir)
    chmod -R a-w "$gitdir"
    [ ! -w "$gitdir" ] || skip "this user writes through a read-only mode (root)"
  done
}

commit_memory_fact() {
  printf 'fact\n' > memory/FACT.md
  commit_memory_state "a fact"
  git -C memory push -q . HEAD:refs/heads/live
}

# The parent tip pins memory's HEAD, and the hook reads that ref line as git
# hands it over.
run_pre_push() {
  git add memory
  git commit -q --allow-empty -m "pin memory"
  run bash "$PRE_PUSH" <<<"refs/heads/main $(git rev-parse HEAD) refs/heads/main $(printf '%040d' 0)"
}

assert_quiet_success() {
  printf '%s\n' "$output"
  [ "$status" -eq 0 ]
  [[ "$output" != *FETCH_HEAD* ]]
  [[ "$output" != *"update_ref failed"* ]]
  [[ "$output" != *"error:"* ]]
  [[ "$output" != *"fatal:"* ]]
}

assert_remote_live() {
  [ "$(git --git-dir="$1" rev-parse live)" = "$(git -C "$2" rev-parse live)" ]
}

check_push_memory_commit() {
  assert_quiet_success
  assert_remote_live "$MEMORY_REMOTE" memory
  [[ "$output" == *"memory — published 1 commit(s), remote live now $(git -C memory rev-parse --short live)"* ]]
  [[ "$output" != *"already up to date"* ]]
}

check_pre_push_memory_commit() {
  assert_quiet_success
  assert_remote_live "$MEMORY_REMOTE" memory
  [[ "$output" != *"not on the memory remote's live"* ]]
}

@test "gitlore-push reports a memory commit published from a read-only gitdir" {
  wire_memory_remote
  commit_memory_fact
  freeze_stores
  run bash "$CMD"
  check_push_memory_commit
}

@test "gitlore-push reports it with no fetch refspec on origin" {
  wire_memory_remote
  commit_memory_fact
  drop_fetch_refspec memory
  freeze_stores
  run bash "$CMD"
  check_push_memory_commit
}

@test "gitlore-push reports a tier published alongside the memory commit recording it" {
  take_base_store ddaanet
  local_tier_commit_recorded ddaanet fresh.md
  freeze_stores ddaanet
  run bash "$CMD"
  assert_quiet_success
  assert_remote_live "$TMP_REPO/.bare-ddaanet.git" memory/ddaanet
  assert_remote_live "$MEMORY_REMOTE" memory
  [[ "$output" == *"memory/ddaanet — published 1 commit(s)"* ]]
  [[ "$output" == *"memory — published 1 commit(s)"* ]]
}

@test "gitlore-push with a local-only memory reports the tier it published" {
  take_base_store ddaanet
  local_tier_commit_recorded ddaanet fresh.md
  git -C memory remote remove origin
  freeze_stores ddaanet
  run bash "$CMD"
  assert_quiet_success
  assert_remote_live "$TMP_REPO/.bare-ddaanet.git" memory/ddaanet
  [[ "$output" == *"memory/ddaanet — published 1 commit(s)"* ]]
  [[ "$output" != *"already up to date"* ]]
}

@test "pre-push lets through a pin it published from a read-only gitdir" {
  wire_memory_remote
  commit_memory_fact
  freeze_stores
  run_pre_push
  check_pre_push_memory_commit
}

@test "pre-push lets that pin through with no fetch refspec on origin" {
  wire_memory_remote
  commit_memory_fact
  drop_fetch_refspec memory
  freeze_stores
  run_pre_push
  check_pre_push_memory_commit
}

@test "pre-push judges a pin it published with no origin/live ref at all" {
  wire_memory_remote
  commit_memory_fact
  drop_fetch_refspec memory
  git -C memory update-ref -d refs/remotes/origin/live
  freeze_stores
  run_pre_push
  check_pre_push_memory_commit
  run ! git -C memory rev-parse -q --verify refs/remotes/origin/live
}

@test "pre-push publishes tier and memory from read-only gitdirs" {
  take_base_store ddaanet
  local_tier_commit_recorded ddaanet fresh.md
  freeze_stores ddaanet
  run_pre_push
  check_pre_push_memory_commit
  assert_remote_live "$TMP_REPO/.bare-ddaanet.git" memory/ddaanet
}

@test "pre-push with a local-only memory publishes the tier without noise" {
  take_base_store ddaanet
  local_tier_commit_recorded ddaanet fresh.md
  git -C memory remote remove origin
  freeze_stores ddaanet
  run_pre_push
  assert_quiet_success
  assert_remote_live "$TMP_REPO/.bare-ddaanet.git" memory/ddaanet
}

@test "gitlore-push from a read-only gitdir with nothing new says up to date" {
  take_base_store ddaanet
  freeze_stores ddaanet
  run bash "$CMD"
  assert_quiet_success
  [[ "$output" == *"already up to date"* ]]
  [[ "$output" != *"published "* ]]
}

@test "pre-push refuses a pin off what it published from a read-only gitdir" {
  wire_memory_remote
  local off
  off=$(git -C memory commit-tree -p live -m "off live" "$(git -C memory rev-parse 'live^{tree}')")
  commit_memory_fact
  git update-index --cacheinfo "160000,$off,memory"
  git commit -q -m "pin off live"
  freeze_stores
  run bash "$PRE_PUSH" <<<"refs/heads/main $(git rev-parse HEAD) refs/heads/main $(printf '%040d' 0)"
  [ "$status" -eq 1 ]
  [[ "$output" == *"${off:0:7} is not on the memory remote's live"* ]]
  assert_remote_live "$MEMORY_REMOTE" memory
}

# No fetch can record what the remote gained, so nothing local says the tier is
# behind. Its push is refused, and the refusal names the tier and its read-only
# gitdir rather than a take's failed fetch in another store.
@test "gitlore-push from a read-only tier behind its remote names the tier's read-only gitdir" {
  take_base_store ddaanet
  push_tier_fact ddaanet >/dev/null
  freeze_stores ddaanet
  run bash "$CMD"
  printf 'status=%s\n%s\n' "$status" "$output"
  [ "$status" -ne 0 ]
  [[ "$output" != *"already up to date"* ]] || false
  [[ "$output" != *"published "* ]] || false
  [[ "$output" == *"tier 'ddaanet' — its remote holds commits this clone has not fetched"* ]] || false
  [[ "$output" == *"$(git -C memory/ddaanet rev-parse --absolute-git-dir) is read-only"* ]] || false
  [[ "$output" != *"could not fetch"* ]] || false
  [[ "$output" != *FETCH_HEAD* ]] || false
}

@test "gitlore-push from a read-only memory behind its remote names memory's read-only gitdir" {
  wire_memory_remote
  push_memory_fact
  freeze_stores
  run bash "$CMD"
  printf 'status=%s\n%s\n' "$status" "$output"
  [ "$status" -ne 0 ]
  [[ "$output" == *"memory — its remote holds commits this clone has not fetched"* ]] || false
  [[ "$output" == *"$(git -C memory rev-parse --absolute-git-dir) is read-only"* ]] || false
  [[ "$output" != *"could not fetch"* ]] || false
  [[ "$output" != *FETCH_HEAD* ]] || false
}

# A writable gitdir: the run takes what it was behind on, then pushes each store
# as up to date, which is no publish and no "up to date" either.
@test "gitlore-push that only took upstream does not call every store up to date" {
  take_base_store ddaanet
  upstream_moves_pin ddaanet up.md
  run bash "$CMD"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output"
  [[ "$output" != *"already up to date"* ]] || false
  [[ "$output" != *"published "* ]] || false
}

# A tier this checkout did not mount has no `live`; the push makes it from HEAD,
# which the remote already holds, so nothing is published and nothing is held.
@test "gitlore-push calls a tier with no live, already on its remote, up to date" {
  take_base_store ddaanet
  git -C memory/ddaanet checkout -q --detach
  git -C memory/ddaanet branch -q -D live
  run bash "$CMD"
  printf '%s\n' "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"already up to date"* ]] || false
  [[ "$output" != *"published "* ]] || false
}

# Without the tracking ref, the pass after the tier loop cannot tell that the
# loop already pushed the tier: it must not push it again, or say git's fatal.
@test "gitlore-push from a read-only tier with no origin/live does not re-push it" {
  take_base_store ddaanet
  local_tier_commit_recorded ddaanet fresh.md
  drop_fetch_refspec memory/ddaanet
  git -C memory/ddaanet update-ref -d refs/remotes/origin/live
  freeze_stores ddaanet
  run bash "$CMD"
  assert_quiet_success
  assert_remote_live "$TMP_REPO/.bare-ddaanet.git" memory/ddaanet
  [[ "$output" == *"memory/ddaanet — published 1 commit(s)"* ]] || false
}
