#!/usr/bin/env bats
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0
load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/stub-synth
load helpers/merge-memory
load helpers/take-order

# A take on a dirty memory root whose HEAD is on `live` stages the moved tier
# gitlink and the recomposed root index (take-and-compose.md, step 4's first
# outcome). The tier is clean, so the approved summary has no section for it
# and names root's own fact only. The commit lands the take's records first, in
# the canned bookkeeping commit a clean root's take makes, composed against
# HEAD, then the approved text on top (D88).

# Root dirty on `live` with its own fact, the tier's remote one fact ahead, and
# the take run: leaves TAKEN (the tier's new commit) and BASE (memory's HEAD
# before the commit).
take_staged_on_dirty_root() {
  take_base_store ddaanet
  TAKEN=$(push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo')
  dirty_root
  run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  [[ "$output" == *"staged rather than committed"* ]]
  [ "$(git -C memory rev-parse :ddaanet)" = "$TAKEN" ]
  BASE=$(git -C memory rev-parse HEAD)
}

SUMMARY=$(printf '== memory ==\n\nmemory: record dirty\n\n**New dirty:** an uncommitted root fact.')

# The bookkeeping commit sits between BASE and HEAD and holds the take alone;
# the approved commit on top holds root's own fact, under the approved text.
assert_take_landed_apart() {
  local book="HEAD~1"
  [ "$(git -C memory rev-parse "$book~1")" = "$BASE" ]
  [ "$(git -C memory log -1 --format=%s "$book")" = "Update MEMORY.md for ddaanet tier merge." ]
  [ "$(git -C memory rev-parse "$book:ddaanet")" = "$TAKEN" ]
  git -C memory show "$book:MEMORY.md" | grep -qF -- '- [upstream](ddaanet/upstream.md) — published by another repo'
  # shellcheck disable=SC2016  # $1 expands in the child shell
  run ! bash -c 'git -C memory show "$1:MEMORY.md" | grep -qF "](dirty.md)"' _ "$book"
  run ! git -C memory cat-file -e "$book:dirty.md"
  [ "$(git -C memory diff --name-only "$BASE" "$book" | sort | tr '\n' ' ')" = "MEMORY.md ddaanet " ]

  [ "$(git -C memory log -1 --format=%B HEAD)" = "$(printf 'memory: record dirty\n\n**New dirty:** an uncommitted root fact.\n')" ]
  [ "$(git -C memory diff --name-only "$book" HEAD | sort | tr '\n' ' ')" = "MEMORY.md dirty.md " ]
  git -C memory show HEAD:MEMORY.md | grep -qF '](dirty.md)'
  git -C memory show HEAD:MEMORY.md | grep -qF '](ddaanet/upstream.md)'
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$TAKEN" ]
  [ -z "$(git -C memory status --porcelain)" ]
  [ "$(git -C memory rev-parse live)" = "$(git -C memory rev-parse HEAD)" ]
}

@test "a take staged on a dirty root on live lands as its bookkeeping commit under the approved one" {
  take_staged_on_dirty_root
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 0 ]
  assert_take_landed_apart
}

@test "a take staged on a dirty root lands apart under a project path holding a space" {
  spaced_repo
  take_staged_on_dirty_root
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 0 ]
  assert_take_landed_apart
}

@test "a root line edited after the take still lands only in the approved commit" {
  take_staged_on_dirty_root
  printf -- '---\nname: later\ndescription: ""\n---\n\nbody\n' > memory/later.md
  seed_root_bullet later.md "a root fact written after the take"
  run --separate-stderr commit_with "$(printf '== memory ==\n\nmemory: record dirty\n\n**New dirty:** an uncommitted root fact.\n\n**New later:** written after the take.')"
  [ "$status" -eq 0 ]
  [ "$(git -C memory log -1 --format=%s HEAD~1)" = "Update MEMORY.md for ddaanet tier merge." ]
  run ! bash -c 'git -C memory show HEAD~1:MEMORY.md | grep -qF "](later.md)"'
  git -C memory show HEAD:MEMORY.md | grep -qF '](later.md)'
  git -C memory show HEAD:MEMORY.md | grep -qF '](ddaanet/upstream.md)'
  [ -z "$(git -C memory status --porcelain)" ]
}
