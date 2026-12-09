#!/usr/bin/env bats
# An origin `git submodule sync` made holds a url and no fetch refspec, so a bare
# `fetch origin live` moves no `refs/remotes/origin/live`. Every fetch of a
# remote's `live` names GITLORE_LIVE_REFSPEC, and a tier push sets the tier's
# `origin/live` itself. Each test strips the refspec from the origin, then makes
# the remote move past the tracking ref the fixture left.
#
# $output and $stderr are bats' `run` captures; shellcheck cannot see them.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/divergence-fixtures
load helpers/cc-hook-session-start
load helpers/merge-memory
load helpers/session-line
load helpers/push-fixtures
load helpers/take-order

# Remove every fetch refspec of store $1's origin.
# Args: $1 = store path (memory or memory/<tier>).
drop_fetch_refspec() {
  git -C "$1" config --unset-all remote.origin.fetch
  run ! git -C "$1" config --get remote.origin.fetch
}

# Run `gitlore_tier_fetch_memoized`-style library functions in a fresh bash.
# Args: $1 = function and its arguments, as one shell string.
in_lib() {
  # shellcheck disable=SC2016  # the script is for the inner bash to expand
  run --separate-stderr bash -c '
    cd "$1" && source "$PLUGIN_ROOT/scripts/lib/util.sh" &&
    source "$PLUGIN_ROOT/scripts/lib/resolve-unresolvable.sh" && eval "$2"
  ' _ "$TMP_REPO" "$1"
}

@test "SessionStart reads memory's remote live through an origin with no fetch refspec" {
  synced_store
  drop_fetch_refspec memory
  push_memory_fact
  session_start
  assert_present sys 'memory 1 behind'
}

@test "SessionStart's fetch of a tier's live moves its origin/live through an origin with no fetch refspec" {
  synced_store
  drop_fetch_refspec memory/ddaanet
  up=$(push_tier_fact ddaanet)
  session_start
  assert_present sys 'ddaanet 1 behind'
  [ "$(git -C memory/ddaanet rev-parse refs/remotes/origin/live)" = "$up" ]
}

@test "the memoized tier fetch moves the tier's origin/live through an origin with no fetch refspec" {
  synced_store
  drop_fetch_refspec memory/ddaanet
  up=$(push_tier_fact ddaanet)
  in_lib 'gitlore_tier_fetch_memoized memory/ddaanet'
  [ "$status" -eq 0 ] || { printf '%s\n' "$stderr" >&2; return 1; }
  [ "$(git -C memory/ddaanet rev-parse refs/remotes/origin/live)" = "$up" ]
}

@test "the pin check's tier fetch moves the tier's origin/live through an origin with no fetch refspec" {
  synced_store
  drop_fetch_refspec memory/ddaanet
  up=$(push_tier_fact ddaanet)
  in_lib 'gitlore_tier_fetch_live memory/ddaanet'
  [ "$status" -eq 0 ] || { printf '%s\n' "$stderr" >&2; return 1; }
  [ "$(git -C memory/ddaanet rev-parse refs/remotes/origin/live)" = "$up" ]
}

@test "resolve reads a tier's remote live through an origin with no fetch refspec" {
  synced_store
  drop_fetch_refspec memory/ddaanet
  push_tier_fact ddaanet >/dev/null
  enable_gitlore
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [[ "$stderr$output" == *"tier 'ddaanet' has nothing to publish — its remote 'live' is ahead"* ]] || { printf '%s\n%s\n' "$output" "$stderr" >&2; return 1; }
}

@test "a tier publish through an origin with no fetch refspec sets the tier's origin/live and is reported once" {
  take_base_store ddaanet
  drop_fetch_refspec memory/ddaanet
  advance_tier_past_remote ddaanet
  tip=$(git -C memory/ddaanet rev-parse live)
  git -C memory add ddaanet
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
  run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ] || { printf '%s\n' "$stderr" >&2; return 1; }
  [ "$(git --git-dir="$TMP_REPO/.bare-ddaanet.git" rev-parse live)" = "$tip" ]
  [ "$(git -C memory/ddaanet rev-parse refs/remotes/origin/live)" = "$tip" ]
  [[ "$output" == *"memory/ddaanet — published 1 commit(s)"* ]] || { printf '%s\n' "$output" >&2; return 1; }
  [[ "$output" != *"every store was already up to date"* ]]
}

@test "no script fetches origin's live without the explicit destination" {
  run grep -rnE 'fetch[^#]* origin "?live"?([[:space:]]|$|\|)' "$PLUGIN_ROOT/scripts" "$PLUGIN_ROOT/bin"
  [ "$status" -eq 1 ] || { printf '%s\n' "$output" >&2; return 1; }
  run grep -rn 'GITLORE_LIVE_REFSPEC=' "$PLUGIN_ROOT/scripts"
  [ "$status" -eq 0 ]
  [[ "$output" == *"+refs/heads/live:refs/remotes/origin/live"* ]]
}
