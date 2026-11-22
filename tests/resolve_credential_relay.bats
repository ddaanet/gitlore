#!/usr/bin/env bats
# /gitlore:resolve relays git's words when a store's fetch or reachability
# probe fails, and a store's `remote.origin.url` may carry the credential it
# was mounted with: what it prints reaches the agent that drafts the next
# memory commit summary, so the credential must not be in it. A `git://` url's
# authority is echoed whole by git's host lookup; an `ssh://` url's goes out
# through ssh's destination (helpers/ssh-stub.bash, which states its bound).
#
# Each @test is its own subshell; per-test exports are consumed within that same
# test, so SC2030/SC2031 are false positives here.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2030,SC2031,SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/unresolvable-pin
load helpers/ssh-stub

RESOLVE="$PLUGIN_ROOT/scripts/resolve.sh"
# Nothing listens on port 9, and git cannot resolve an authority holding a
# password as a host name: either way the transport fails.
GIT_URL="git://alice:s3cret@127.0.0.1:9/acme/m.git"

setup() {
  setup_tmp_repo
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  # The agent's channel, which is the one that drafts summaries.
  export CLAUDECODE=1
  MEMORY_REMOTE="$TMP_REPO/.memory-remote.git"
  export MEMORY_REMOTE
  install_ssh_stub
}
teardown() { teardown_tmp_repo; }

@test "resolve: memory's reachability probe failing over git:// is relayed without the url's password" {
  wire_memory_remote
  git -C memory remote set-url origin "$GIT_URL"

  run --separate-stderr bash "$RESOLVE"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"memory remote unreachable"* ]] || false
  [[ "$stderr" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "resolve: a tier's remote gate fetch failing over git:// is relayed without the url's password" {
  take_base_store
  git -C memory/ddaanet remote set-url origin "$GIT_URL"

  run --separate-stderr bash "$RESOLVE"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"fetching tier 'ddaanet''s remote 'live' failed"* ]] || false
  [[ "$stderr" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "resolve: the fetch of a tier pin this checkout lacks, failing over git://, is relayed without the url's password" {
  take_base_store
  held=$(push_tier_fact ddaanet "- [held](held.md) — on the remote")
  git -C memory update-index --add --cacheinfo "160000,$held,ddaanet"
  git -C memory commit -qm "record a tier commit its remote holds"
  git -C memory push -q . HEAD:refs/heads/live
  git -C memory push -q origin live
  git -C memory/ddaanet remote set-url origin "$GIT_URL"
  run ! git -C memory/ddaanet rev-parse -q --verify "$held^{commit}"

  run --separate-stderr bash "$RESOLVE"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"the fetch from the tier's remote failed"* ]] || false
  [[ "$stderr" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "resolve: the fetch of a parent pin memory lacks, refused over ssh, is relayed without the password" {
  parent_pin_nobody_holds
  git -C memory remote set-url origin "$(ssh_url "$memory_remote")"
  # The reachability probe's ls-remote is served; the pin's fetch is refused.
  export SSH_STUB_SERVE=1

  run --separate-stderr bash "$RESOLVE"
  [ "$status" -eq 1 ]
  [ "$(sed -n 2p "$BATS_TEST_TMPDIR/ssh-stub-calls")" = "git-upload-pack '$memory_remote'" ]
  [[ "$stderr" != *"memory remote unreachable"* ]] || false
  [[ "$stderr" == *"${lost:0:12}"* ]] || false
  [[ "$stderr" == *"alice@example.invalid: Permission denied"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}
