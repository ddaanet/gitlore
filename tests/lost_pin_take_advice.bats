#!/usr/bin/env bats
# What a take refused for uncommitted changes tells its reader while a `live`
# ahead of memory's HEAD records a lost pin
# (docs/references/unresolvable-pin-repair.md). A memory commit there forks HEAD
# from that `live`, and no repair is printed over a fork, so the take names
# /gitlore:resolve instead. Each test does what the output says until a take
# goes through.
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
load helpers/stub-synth
load helpers/unresolvable-pin

# --- fixtures -----------------------------------------------------------------

# A fact nobody committed in tier ddaanet, its line in root.
dirty_tier() {
  printf -- '---\nname: mine\ndescription: ""\n---\n\nbody\n' > memory/ddaanet/mine.md
  seed_root_bullet ddaanet/mine.md "an uncommitted tier fact"
  bash "$PLUGIN_ROOT/bin/gitlore-compose" >/dev/null
}

# Tier ddaanet's local `live` gains a commit its HEAD lacks.
advance_tier_live() {
  local t=memory/ddaanet
  git -C "$t" push -q . "$(git -C "$t" commit-tree 'HEAD^{tree}' -p HEAD -m elsewhere):refs/heads/live"
}

# --- driver -------------------------------------------------------------------

take() {
  CLAUDECODE="${AS_AGENT-}" run --separate-stderr bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  printf -- '--- take, status %s:\n%s\n' "$status" "$(said)" >&2
}

# Commit whatever is uncommitted, as an approved memory commit does.
commit_all() {
  local summary=""
  [ -z "$(git -C memory status --porcelain --ignore-submodules=all)" ] || summary=$'== memory ==\nmemory: a fact\n'
  [ -z "$(git -C memory/ddaanet status --porcelain)" ] || summary="$summary"$'== ddaanet ==\na tier fact\n'
  printf '%s' "$summary" | bash "$PLUGIN_ROOT/bin/gitlore-commit"
}

# Take, do what the output says, and take again, until a take goes through and
# asks for nothing. $steps lists what was done.
follow_the_take() {
  local n text
  steps=""
  for n in 1 2 3 4 5 6; do
    take
    text=$(said)
    case "$text" in
      *"memory merge prepared"*)
        steps="$steps merge"
        run_stub_synth memory/ddaanet >&2 || return 1 ;;
      *"/gitlore:resolve"*)
        steps="$steps resolve"
        CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
        printf -- '--- resolve:\n%s\n' "$(said)" >&2
        follow_printed "$(said)" || return 1 ;;
      *"Commit them"*|*"Commit memory, then"*)
        steps="$steps commit"
        commit_all >&2 || return 1 ;;
      *) [ "$status" -eq 0 ] || return 1
         return 0 ;;
    esac
  done
  return 1
}

# The lost commit was reverted on `live`, HEAD is on it, and no change is left.
repaired_and_clean() {
  git -C memory merge-base --is-ancestor "$recording" live
  git -C memory merge-base --is-ancestor origin/live live
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  git -C memory/ddaanet cat-file -e "$(git -C memory rev-parse live:ddaanet)^{commit}"
  [ -z "$(git -C memory stash list)" ]
}

# --- tests --------------------------------------------------------------------

@test "a take over an uncommitted fact and a lost pin only memory's remote records leads, followed, to a take that goes through" {
  remote_only_lost_pin
  dirty_root
  follow_the_take
  [ "$steps" = " resolve" ]
  repaired_and_clean
  commit_all
  git -C memory cat-file -e live:dirty.md
}

@test "a take over an uncommitted fact and a lost pin only a local live records leads, followed, to a take that goes through" {
  local_live_lost_pin
  dirty_root
  follow_the_take
  [ "$steps" = " resolve" ]
  repaired_and_clean
  commit_all
  git -C memory cat-file -e live:dirty.md
}

@test "a take refused for a dirty tier with something to take, over a lost pin memory's remote records and this checkout never fetched, leads, followed, to a take that goes through" {
  remote_only_lost_pin
  upstream_tier_move ddaanet body >/dev/null
  dirty_tier
  follow_the_take
  [[ "$steps" == " resolve commit"* ]]
  repaired_and_clean
  git -C memory/ddaanet cat-file -e live:mine.md
}

@test "a take refused for a dirty tier whose own local live is ahead, over a lost pin only memory's local live records, leads, followed, to a take that goes through" {
  local_live_lost_pin
  advance_tier_live
  dirty_tier
  follow_the_take
  [[ "$steps" == " resolve commit"* ]]
  repaired_and_clean
  git -C memory/ddaanet cat-file -e live:mine.md
}

@test "the agent's line of a take over a lost pin names /gitlore:resolve and offers no commit" {
  remote_only_lost_pin
  dirty_root
  AS_AGENT=1 take
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"/gitlore:resolve"* ]]
  [[ "$(said)" == *"${lost:0:12}"* ]]
  [[ "$(said)" != *"approved summary, then"* ]]
}

@test "a take refused for a dirty tier still asks for the commit where the tier's remote holds the pin memory's remote records" {
  take_base_store
  upstream_moves_pin ddaanet arrived.md >/dev/null
  dirty_tier
  take
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"Commit them and merge again."* ]]
  [[ "$(said)" != *"/gitlore:resolve"* ]]
}
