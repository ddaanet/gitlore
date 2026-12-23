#!/usr/bin/env bats
# The refusal over the lost tier's own staged gitlink
# (docs/references/unresolvable-pin-repair.md) where a `live` ahead of memory's HEAD
# records the lost pin. A memory commit there forks HEAD from that `live`, and no
# repair is printed over a fork, so the refusal offers no commit, and the way it
# does name reverts the pin and gets the staged move back.
#
# $stderr is populated by bats `run --separate-stderr`, and $lost, $recording and
# $live_before by the fixtures; shellcheck cannot see them.
# shellcheck disable=SC2154,SC2034
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/unresolvable-pin

# lost_pin_under_its_own_staged_take, the lost pin recorded on memory's local
# `live` alone: another checkout of the store committed it there. Leaves
# $staged_pin, the commit the take moved ddaanet to.
local_live_lost_pin_under_its_own_staged_take() {
  local other_store="$BATS_TEST_TMPDIR/other-store.git"
  take_base_store
  live_before=$(git -C memory rev-parse live)
  lost=$(unpublished_tier_commit ddaanet)
  git clone -q --bare "$MEMORY_REMOTE" "$other_store"
  recording=$(MEMORY_REMOTE="$other_store" memory_remote_records ddaanet "$lost" "- [lost](ddaanet/lost.md) — held by one checkout only")
  git -C memory fetch -q --no-recurse-submodules "$other_store" live:live
  [ "$(git -C memory rev-parse live)" = "$recording" ]
  staged_pin=$(upstream_tier_move ddaanet body)
  printf 'a new fact\n' > memory/new-fact.md
  bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$(git -C memory rev-parse :ddaanet)" = "$staged_pin" ]
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
}

# The refusal in text $1 sends the reader to the drop alone.
offers_the_drop_alone() {
  [[ "$1" == *"for 'ddaanet',"* ]] || { printf 'no refusal over the staged gitlink:\n%s\n' "$1" >&2; return 1; }
  [[ "$1" != *"/gitlore:commit"* ]] || { printf 'the refusal offers a commit, which forks memory from the lost pin:\n%s\n' "$1" >&2; return 1; }
  [[ "$1" == *"Commit nothing in memory"* ]] || { printf 'the refusal does not say to commit nothing:\n%s\n' "$1" >&2; return 1; }
}

# Follow refusal text $1 to its end: drop, resolve, the printed repair, a take.
# The pin is reverted, and ddaanet's move, to $staged_pin, is staged again.
following_it_reverts_and_restages() {
  follow_printed "$1"
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  lost_pin_reverted
  grep -qF 'a new fact' memory/new-fact.md
  bash "$PLUGIN_ROOT/scripts/merge-memory.sh" >&2
  [ "$(git -C memory rev-parse :ddaanet)" = "$staged_pin" ]
}

@test "/gitlore:resolve over the lost tier's own staged gitlink offers no commit where memory's remote records the pin, and what it says reverts and restages the move" {
  lost_pin_under_its_own_staged_take line
  staged_pin=$(git -C memory rev-parse :ddaanet)
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  text=$(said)
  offers_the_drop_alone "$text"
  following_it_reverts_and_restages "$text"
}

@test "revert-pin over the lost tier's own staged gitlink offers no commit where memory's remote records the pin, and what it says reverts and restages the move" {
  lost_pin_under_its_own_staged_take body
  staged_pin=$(git -C memory rev-parse :ddaanet)
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  text=$stderr
  offers_the_drop_alone "$text"
  following_it_reverts_and_restages "$text"
}

@test "/gitlore:resolve over the lost tier's own staged gitlink offers no commit where only the local live records the pin, and what it says reverts and restages the move" {
  local_live_lost_pin_under_its_own_staged_take
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  text=$(said)
  offers_the_drop_alone "$text"
  following_it_reverts_and_restages "$text"
}

@test "the refusal over a staged gitlink still offers the commit where no live ahead of HEAD records the lost pin" {
  tier_gitlink_nobody_holds
  git -C memory rm --cached -q ddaanet
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"/gitlore:commit if it is wanted"* ]] || { printf 'the refusal offers no commit:\n%s\n' "$stderr" >&2; return 1; }
}
