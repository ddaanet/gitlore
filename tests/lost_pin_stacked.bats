#!/usr/bin/env bats
# Several memory commits in a row that each record a tier at a commit no
# repository holds (docs/references/unresolvable-pin-repair.md): another checkout made
# a tier fact per commit, and one raw push of memory left every tier commit
# unpublished. Each revert puts the tier back at the pin before it, itself lost
# until the first of them is reverted.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/unresolvable-pin

# --- fixtures -----------------------------------------------------------------

# A second checkout of this repository, in $second. Leaves $held, the tier
# commit both checkouts hold.
second_checkout() {
  take_base_store
  held=$(git -C memory rev-parse live:ddaanet)
  second="$BATS_TEST_TMPDIR/second"
  mkdir "$second"
  cp -a "$TMP_REPO/." "$second/"
}

# The second checkout commits ddaanet fact $1 through gitlore-commit.
second_commits_tier_fact() {
  (
    cd "$second" || exit 1
    seed_root_bullet "ddaanet/$1.md" "held by the second checkout"
    printf -- '---\nname: %s\ndescription: "held by the second checkout"\n---\n\nbody\n' "$1" > "memory/ddaanet/$1.md"
    bash "$PLUGIN_ROOT/bin/gitlore-compose"
    printf '== memory ==\nmemory: record %s\n== ddaanet ==\n%s\n' "$1" "$1" | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
}

# The second checkout commits root fact $1 through gitlore-commit.
second_commits_root_fact() {
  (
    cd "$second" || exit 1
    printf -- '---\nname: %s\ndescription: ""\n---\n\nbody\n' "$1" > "memory/$1.md"
    seed_root_bullet "$1.md" "a root fact"
    printf '== memory ==\nmemory: %s\n' "$1" | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
}

# The second checkout pushes memory past gitlore, its tier commits unpublished.
second_pushes_memory_raw() {
  git -C "$second/memory" push -q --no-recurse-submodules origin live
}

# Run resolve and follow the commands it prints, again and again as a user
# does, until it prints no revert; fail when $1 rounds did not get there.
resolve_until_no_lost_pin() {
  local max="$1" n=0
  while :; do
    CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
    [[ "$(said)" == *"revert-pin ddaanet"* ]] || break
    [ "$n" -lt "$max" ] || {
      printf 'still a lost pin after %s rounds:\n%s\n' "$n" \
        "$(git -C memory log --format='%h %s' --raw --no-abbrev live -- ddaanet)" >&2
      return 1
    }
    n=$((n + 1))
    follow_printed "$(said)"
  done
  [ "$status" -eq 0 ] || { printf 'resolve failed:\n%s\n' "$(said)" >&2; return 1; }
}

# Run resolve, then the commands it prints, the revert last. Leaves $text, what
# the revert said.
revert_as_printed() {
  local cmds cmd
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  cmds=$(printed_commands "$(said)")
  [[ "$(printf '%s\n' "$cmds" | tail -n 1)" == *"revert-pin ddaanet" ]]
  while IFS= read -r cmd; do
    CLAUDECODE='' run --separate-stderr bash -c "$cmd"
    [ "$status" -eq 0 ] || { printf 'printed step failed: %s\n%s\n' "$cmd" "$(said)" >&2; return 1; }
  done <<<"$cmds"
  text=$(said)
}

# --- assertions ---------------------------------------------------------------

# The tier is back at $held in every record, a take goes through and leaves it
# there, and no index names any of the lost facts given.
back_at_the_held_commit() {
  local fact
  [ "$(git -C memory rev-parse live:ddaanet)" = "$held" ]
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$status" -eq 0 ] || { printf 'the take failed:\n%s\n' "$(said)" >&2; return 1; }
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  [ "$(git -C memory rev-parse live:ddaanet)" = "$held" ]
  [ "$(git -C memory rev-parse :ddaanet)" = "$held" ]
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$held" ]
  for fact in "$@"; do
    run ! grep -qF "$fact.md" memory/MEMORY.md memory/ddaanet/MEMORY.md
  done
  grep -qF '(ddaanet/shared.md)' memory/MEMORY.md
}

root_fact_survives() {
  git -C memory cat-file -e "live:$1.md"
  grep -qF "($1.md)" memory/MEMORY.md
}

# --- tests --------------------------------------------------------------------

@test "two stacked lost pins: following what /gitlore:resolve prints reverts both and lets a take through" {
  second_checkout
  second_commits_tier_fact lost-one
  second_commits_root_fact between
  second_commits_tier_fact lost-two
  second_commits_root_fact after
  second_pushes_memory_raw
  resolve_until_no_lost_pin 2
  back_at_the_held_commit lost-one lost-two
  root_fact_survives between
  root_fact_survives after
}

@test "three stacked lost pins: following what /gitlore:resolve prints reverts all and lets a take through" {
  second_checkout
  second_commits_tier_fact lost-one
  second_commits_tier_fact lost-two
  second_commits_root_fact between
  second_commits_tier_fact lost-three
  second_pushes_memory_raw
  resolve_until_no_lost_pin 3
  back_at_the_held_commit lost-one lost-two lost-three
  root_fact_survives between
}

# The second checkout, still alive, takes the revert and records the same tier
# commit again: the first recording is already undone, the second is the one to
# revert.
@test "a lost pin recorded again after its revert: the later recording is reverted, not the first" {
  second_checkout
  second_commits_tier_fact lost-one
  second_pushes_memory_raw
  resolve_until_no_lost_pin 1
  git -C memory push -q --no-recurse-submodules origin live
  first=$(git -C "$second/memory" rev-parse live)
  lost=$(git -C "$second/memory" rev-parse live:ddaanet)
  (cd "$second" && bash "$PLUGIN_ROOT/scripts/merge-memory.sh") >/dev/null
  again=$(git -C "$second/memory" log -1 --format=%H live -- ddaanet)
  [ "$again" != "$first" ]
  [ "$(git -C "$second/memory" rev-parse "$again:ddaanet")" = "$lost" ]
  second_pushes_memory_raw
  resolve_until_no_lost_pin 1
  back_at_the_held_commit lost-one
  [[ "$(git -C memory log -1 --format=%B live)" == *"$again"* ]]
}

@test "revert-pin sends the reader back to /gitlore:resolve while an earlier pin is lost, and to /gitlore:push after the last" {
  second_checkout
  second_commits_tier_fact lost-one
  first=$(git -C "$second/memory" rev-parse live:ddaanet)
  second_commits_tier_fact lost-two
  second_pushes_memory_raw
  revert_as_printed
  [[ "$text" == *"reverted memory commit"* ]]
  [[ "$text" == *"${first:0:12}"*"run /gitlore:resolve again"* ]]
  [[ "$text" != *"/gitlore:push"* ]]
  revert_as_printed
  [[ "$text" == *"reverted memory commit"*"Run /gitlore:push"* ]]
  [[ "$text" != *"/gitlore:resolve again"* ]]
}
