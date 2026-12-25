#!/usr/bin/env bats
# Where git's own error text goes in the merge preparation, recovery and abort
# paths: to the user only (see git_text_channels.bats).
#
# shellcheck disable=SC2030,SC2031,SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/divergence-fixtures
load helpers/resolve-recovery
load helpers/git-text

@test "a merge that cannot be prepared, and HEAD that cannot be restored" {
  make_diverged_head_vs_live memory
  # The second matching call is the merge, the third the restoring checkout.
  refuse_git '*" merge --no-commit "*|*" checkout -q --detach "*' "fatal: $GIT_TEXT" 2
  run_both lib 'gitlore_prepare_merge memory live HEAD'
  assert_text_to_user_only "after a merge that could not be prepared" "merge-tree --write-tree" "checkout --detach"
}

@test "an interrupted preparation whose HEAD cannot be put back" {
  make_diverged_head_vs_live memory
  gitlore_write_merge_marker memory head-vs-live "$(git -C memory rev-parse HEAD)" live continue-after-merge
  git -C memory update-ref "$GITLORE_PENDING_REF" HEAD
  git -C memory checkout -q --detach live
  refuse_git '*" checkout -q --detach "*'
  run_both lib 'gitlore_guard_stale_merge_state memory'
  assert_text_to_user_only "was interrupted before its merge ran" "checkout --detach"
}

@test "a dead merge whose HEAD cannot be put back" {
  make_diverged_head_vs_live memory
  resolve_gate || true
  git -C memory merge --abort
  refuse_git '*" checkout -q --detach "*'
  run_both lib 'gitlore_guard_stale_merge_state memory'
  assert_text_to_user_only "is dead" "checkout --detach"
}

@test "a landed merge whose HEAD cannot be put back" {
  make_diverged_head_vs_live memory
  resolve_gate || true
  git -C memory commit -q --no-edit
  git -C memory checkout -q --detach live
  refuse_git '*" checkout -q --detach "*'
  run_both lib 'gitlore_guard_stale_merge_state memory'
  assert_text_to_user_only "HEAD could not be put back" "checkout --detach"
}

@test "an abort that cannot detach HEAD from its branch" {
  make_diverged_head_vs_live memory
  resolve_gate || true
  git -C memory branch side HEAD
  git -C memory symbolic-ref HEAD refs/heads/side
  refuse_git '*" update-ref --no-deref HEAD "*'
  run_both bash "$RESOLVE" abort-merge
  assert_text_to_user_only "could not be detached" "update-ref --no-deref HEAD"
}

@test "an abort whose reset fails" {
  make_diverged_head_vs_live memory
  resolve_gate || true
  refuse_git '*" reset -q --merge "*'
  run_both bash "$RESOLVE" abort-merge
  assert_text_to_user_only "nothing was aborted" "reset --merge"
}
