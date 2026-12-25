#!/usr/bin/env bats
# Where git's own error text goes in the merge, take, commit and push libraries
# and resolve.sh. Under CLAUDECODE each site keeps gitlore's message and names
# the file that holds git's; otherwise it prints git's. Each test fails git's one
# call through a PATH shim that prints a marker.
#
# shellcheck disable=SC2030,SC2031,SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/divergence-fixtures
load helpers/take-order
load helpers/unresolvable-pin
load helpers/git-text

# A commit on memory's HEAD that `live` lacks.
head_ahead() {
  printf 'x\n' > memory/ahead.md
  git -C memory add ahead.md
  git -C memory commit -qm ahead
}

# A commit on memory's local `live` that HEAD lacks, the tree clean.
live_ahead() {
  head_ahead
  git -C memory push -q . HEAD:refs/heads/live
  git -C memory checkout -q --detach HEAD~1
}

# --- the saved file ---

@test "git's output that cannot be saved leaves gitlore's message" {
  wire_memory_remote
  refuse_git '*" push -q . "*'
  TMPDIR="$BATS_TEST_TMPDIR/absent" CLAUDECODE=1 PATH="$SHIM:$PATH" run --separate-stderr \
    lib "source '$PLUGIN_ROOT/scripts/lib/continuation.sh'; push_or_report memory"
  [ "$status" -eq 2 ]
  [[ "$stderr" == *"no merge can fix this. Git's full output could not be saved."* ]]
  [[ "$stderr" != *"$GIT_TEXT"* ]]
}

@test "without CLAUDECODE git's output is printed and no file is saved" {
  mkdir "$BATS_TEST_TMPDIR/tmp"
  TMPDIR="$BATS_TEST_TMPDIR/tmp" CLAUDECODE='' run lib "gitlore_git_output_ref '$GIT_TEXT'"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  assert_no_saved_output "$BATS_TEST_TMPDIR/tmp"
}

# --- resolve.sh and the fetch helpers ---

@test "a failed tier fetch" {
  wire_memory_remote
  make_tier_in_memory ddaanet
  refuse_git '*" fetch "*'
  run_both lib 'gitlore_tier_fetch_live memory/ddaanet'
  assert_text_to_user_only "remote of the tier at memory/ddaanet failed"
}

@test "/gitlore:resolve with a lost pin and memory's remote refusing the fetch" {
  tier_gitlink_nobody_holds
  refuse_git '*" -C memory fetch "*'
  run_both bash "$PLUGIN_ROOT/scripts/resolve.sh"
  assert_text_to_user_only "memory's remote 'live' failed"
}

@test "revert-pin with memory's remote refusing the fetch" {
  tier_gitlink_nobody_holds
  refuse_git '*" -C memory fetch "*'
  run_both bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  assert_text_to_user_only "Nothing was reverted"
}

@test "/gitlore:resolve's remote gate with the fetch refused" {
  wire_memory_remote
  refuse_git '*" -C memory fetch "*'
  run_both bash "$PLUGIN_ROOT/scripts/resolve.sh"
  assert_text_to_user_only "fetching memory's remote 'live' failed"
}

@test "/gitlore:resolve's reachability probe" {
  wire_memory_remote
  refuse_git '*" ls-remote origin "*'
  run_both bash "$PLUGIN_ROOT/scripts/resolve.sh"
  assert_text_to_user_only "memory remote unreachable"
}

# --- local refs and worktrees ---

@test "resolve's advance of local live" {
  wire_memory_remote
  refuse_git '*" push -q . "*'
  run_both lib "source '$PLUGIN_ROOT/scripts/lib/continuation.sh'; push_or_report memory"
  assert_text_to_user_only "no merge can fix this"
}

@test "a commit's advance of local live" {
  wire_memory_remote
  head_ahead
  refuse_git '*" push -q . HEAD:live "*'
  run_both lib 'gitlore_advance_live memory memory'
  assert_text_to_user_only "not because of divergence"
}

@test "a commit's advance of local live refused as divergence that is none" {
  wire_memory_remote
  head_ahead
  refuse_git '*" push -q . HEAD:live "*' "! [rejected] $GIT_TEXT (fetch first)"
  run_both lib 'gitlore_advance_live memory memory'
  assert_text_to_user_only "neither side has diverged"
}

@test "the parent's memory pointer staging" {
  wire_memory_remote
  head_ahead
  refuse_git '*" add -- memory "*'
  run_both lib 'gitlore_stage_memory_pointer memory'
  assert_text_to_user_only "could not be staged in the parent"
}

@test "the parent's memory pointer staging of a named commit" {
  wire_memory_remote
  refuse_git '*" update-index --cacheinfo "*'
  # shellcheck disable=SC2016  # expands in the child shell
  run_both lib 'gitlore_stage_memory_pointer memory "$(git -C memory rev-parse HEAD)"'
  assert_text_to_user_only "could not be staged in the parent"
}

@test "a take that cannot move HEAD onto local live" {
  wire_memory_remote
  live_ahead
  refuse_git '*" checkout -q --detach live "*'
  run_both lib 'gitlore_merge_one_store memory memory ""'
  assert_text_to_user_only "HEAD could not be moved onto it"
}

@test "a take whose fetch fails" {
  wire_memory_remote
  refuse_git '*" fetch "*'
  run_both lib 'gitlore_merge_one_store memory memory ""'
  assert_text_to_user_only "could not fetch memory from its remote"
}

@test "a take that cannot advance local live" {
  wire_memory_remote
  push_memory_fact
  refuse_git '*" push -q . "*'
  run_both lib 'gitlore_merge_one_store memory memory ""'
  assert_text_to_user_only "its local 'live' could not be advanced"
}

@test "a take whose worktree cannot follow live" {
  wire_memory_remote
  push_memory_fact
  refuse_git '*" checkout -q --detach live "*'
  run_both lib 'gitlore_merge_one_store memory memory ""'
  assert_text_to_user_only "its working tree could not follow"
}

@test "the repair of a stranded live" {
  wire_memory_remote
  head_ahead
  refuse_git '*" push -q . "*'
  run_both lib 'gitlore_repair_stranded_live memory memory'
  assert_text_to_user_only "its local 'live' could not be advanced"
}

# --- push ---

@test "a memory push refused for a reason no merge fixes" {
  wire_memory_remote
  head_ahead
  git -C memory push -q . HEAD:live
  refuse_git '*" push --porcelain "*' "fatal: $GIT_TEXT: could not read Username"
  run_both lib 'gitlore_start_push_record; gitlore_push_stores memory'
  assert_text_to_user_only "not because of divergence" "gh auth setup-git"
}

@test "a memory push refused as non-fast-forward with nothing to merge" {
  wire_memory_remote
  head_ahead
  git -C memory push -q . HEAD:live
  refuse_git '*" push --porcelain "*' "! [rejected] $GIT_TEXT (fetch first)"
  run_both lib 'gitlore_start_push_record; gitlore_push_stores memory'
  assert_text_to_user_only "already contains the remote's"
}

@test "a tier push failure, divergence-shaped and not" {
  wire_memory_remote
  make_tier_in_memory ddaanet
  refuse_git '*" no-such-call "*'
  run_both lib "gitlore_report_tier_push_failure ddaanet '$GIT_TEXT (fetch first)' memory/ddaanet"
  assert_text_to_user_only "pushing tier 'ddaanet'" "non-fast-forward"
  run_both lib "gitlore_report_tier_push_failure ddaanet '$GIT_TEXT could not read Username' memory/ddaanet"
  assert_text_to_user_only "not because of divergence" "gh auth setup-git"
}

# --- take bookkeeping and adoption ---

@test "an adoption whose worktree cannot follow live" {
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory >/dev/null
  commit_memory_state
  strand_live_ahead_of_pin ddaanet
  refuse_git '*" checkout -q --detach live "*'
  run_both lib 'gitlore_adopt_advanced_live memory memory/ddaanet ddaanet'
  assert_text_to_user_only "could not follow its local 'live'"
}

# A tier whose remote holds a carrier with a duplicate pointer, which the take
# repairs.
defective_arrival() {
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory >/dev/null
  commit_memory_state
  push_tier_fact ddaanet "$(printf -- '- [A](a.md) — x\n- [A](a.md) — x')" >/dev/null
}

@test "a repair whose live advance fails" {
  export GITLORE_GIT_RETRY_SCHEDULE=0
  defective_arrival
  refuse_git '*" push -q . "*":refs/heads/live "*' "fatal: $GIT_TEXT" 2
  run_both bash "$CMD"
  assert_text_to_user_only "its repair could not advance its local 'live'"
}

@test "a repair whose checkout follow fails" {
  defective_arrival
  refuse_git '*" checkout -q --detach live "*' "fatal: $GIT_TEXT" 2
  run_both bash "$CMD"
  assert_text_to_user_only "its working tree could not follow"
}

# Tier ddaanet one commit past the gitlink memory records.
tier_past_pin() {
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory >/dev/null
  commit_memory_state
  move_tier_off_pin ddaanet
}

@test "a take's bookkeeping commit failing" {
  tier_past_pin
  refuse_git '*" commit -q -m "*'
  run_both lib 'gitlore_compose_moved_tiers memory'
  assert_text_to_user_only "bookkeeping commit failed"
}

@test "a take's bookkeeping commit that live cannot follow" {
  tier_past_pin
  refuse_git '*" push -q . HEAD:live "*'
  run_both lib 'gitlore_compose_moved_tiers memory'
  assert_text_to_user_only "could not follow it"
}
