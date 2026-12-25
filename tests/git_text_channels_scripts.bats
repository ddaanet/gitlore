#!/usr/bin/env bats
# Where git's own error text goes in add-tier, record-rewrite, cross-rewrite and
# the WorktreeRemove hook: to the user only (see git_text_channels.bats).
#
# shellcheck disable=SC2030,SC2031,SC2153,SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/add-tier
load helpers/rewrite-fixtures
load helpers/cross-fixtures
load helpers/git-text

# --- add-tier ---

add_mount() {
  make_parent_with_memory
  write_intent mode=mount name=ddaanet "url=$(make_tier_remote ddaanet)"
}

add_create() {
  make_parent_with_memory
  git init -q --bare "$TMP_REPO/.new-tier.git"
  write_intent mode=create name=orgwide "url=$TMP_REPO/.new-tier.git" "description=org facts"
}

add_tier() { bash "$ADD_TIER" < "$INTENT"; }

# The shim refusing $1 over a mount; the agent is shown $2 and $3.
mount_refused() {
  add_mount
  refuse_git "$1"
  run_both add_tier
  assert_text_to_user_only "$2" "$3"
}

@test "add-tier: a failed clone" {
  mount_refused '*" clone -q "*' "could not clone" "ls-remote"
}

@test "add-tier: a failed submodule add" {
  mount_refused '*" submodule add "*' "submodule add failed" "submodule add --name ddaanet"
}

@test "add-tier: a failed absorbgitdirs" {
  mount_refused '*" absorbgitdirs "*' "could not move the tier's git directory" "submodule absorbgitdirs"
}

@test "add-tier: a failed fetch of the tier's live" {
  mount_refused '*" fetch origin live:live "*' "could not fetch 'live'" "fetch origin live:live"
}

@test "add-tier: a failed detach at live" {
  mount_refused '*" checkout -q --detach live "*' "could not detach the tier" "checkout --detach live"
}

@test "add-tier: a pointer that cannot be staged" {
  mount_refused '*" add -- ddaanet "*' "could not be staged" "add -- ddaanet"
}

@test "add-tier: a seed push of main refused" {
  add_create
  refuse_git '*" push -q -u origin main "*'
  run_both add_tier
  assert_text_to_user_only "could not push the seeded tier" "scripts/add-tier.sh"
}

@test "add-tier: a seed push of live refused" {
  add_create
  refuse_git '*" push -q origin live "*'
  run_both add_tier
  assert_text_to_user_only "pushed main but not live" "scripts/add-tier.sh"
}

# --- record-rewrite ---

record_setup() {
  make_parent_with_memory
  rewrite_remote_history memory "$TMP_REPO/.bare-memory.git"
  rewrite_position_clone memory fresh
  MAP="$TMP_REPO/commit-map"
  rewrite_write_commit_map "$MAP" "$RW_P $RW_P" "$RW_P $(printf '%040d' 7)"
}

record_refused() {
  record_setup
  refuse_git "$1"
  run_both bash "$PLUGIN_ROOT/scripts/record-rewrite.sh" memory "$MAP"
  assert_text_to_user_only "record-rewrite:" "Nothing was pushed" "$2"
}

@test "record-rewrite: a store git cannot read" {
  record_refused '*" rev-parse --git-dir "*' "rev-parse --git-dir"
}

@test "record-rewrite: a failed fetch of the record" {
  record_refused '*" fetch -q "*' "fetch origin"
}

@test "record-rewrite: an unreadable version file" {
  record_refused '*":version "*' "show "
}

@test "record-rewrite: an unreadable map" {
  record_refused '*":map "*' "show "
}

@test "record-rewrite: a refused push" {
  record_refused '*" push -q --force-with-lease"*' "push origin "
}

# --- cross-rewrite ---

cross_refused() {
  cx_tier_setup single
  cx_position memory/ddaanet "$RW_O1" "$RW_O2"
  refuse_git "$1"
  run_both bash "$PLUGIN_ROOT/scripts/cross-rewrite.sh" memory/ddaanet
  assert_text_to_user_only "cross-rewrite:" "$2"
}

@test "cross-rewrite: a failed fetch of the record" {
  cross_refused '*" fetch -q "*' "fetch origin"
}

@test "cross-rewrite: an unreadable version file" {
  cross_refused '*":version "*' "show refs/gitlore/rewrites:version"
}

@test "cross-rewrite: an unreadable map" {
  cross_refused '*":map "*' "show refs/gitlore/rewrites:map"
}

@test "cross-rewrite: a failed fetch of main" {
  cx_tier_setup single
  cx_record_commit "$TMP_REPO/.bare-ddaanet.git" "$RW_O1 $RW_N1
$RW_O2 $(printf '%040d' 7)"
  cx_position memory/ddaanet "$RW_O1" "$RW_O2"
  refuse_git '*" +refs/heads/main:"*'
  run_both bash "$PLUGIN_ROOT/scripts/cross-rewrite.sh" memory/ddaanet
  assert_text_to_user_only "could not fetch from the origin" "fetch origin"
}

@test "cross-rewrite: a failed fetch of a child's record" {
  cx_tier_setup single
  cx_memory_setup mapped
  refuse_git '*"/ddaanet fetch -q "*'
  run_both bash "$PLUGIN_ROOT/scripts/cross-rewrite.sh" memory
  assert_text_to_user_only "the rewrite record of" "memory/ddaanet fetch origin"
}

# --- WorktreeRemove ---

remove_worktree() {
  printf '{"worktree_path":"%s"}' "$TMP_REPO/wt" \
    | bash "$PLUGIN_ROOT/scripts/cc-hooks/worktree-remove.sh"
}

@test "WorktreeRemove: a memory worktree that cannot be removed" {
  make_parent_with_memory
  git worktree add -q -b feat-x "$TMP_REPO/wt" >/dev/null
  mkdir -p wt/memory
  refuse_git '*" worktree remove "*'
  run_both remove_worktree
  assert_text_to_user_only "could not remove memory worktree" "worktree remove --force"
}
