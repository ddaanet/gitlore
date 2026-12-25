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

# A take staged on a dirty root with tiers ddaanet and other mounted, then
# root's own fact taken back out, so root's diff holds only the take's lines.
take_staged_then_tier_dirty() {
  take_base_store ddaanet other
  TAKEN=$(push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo')
  dirty_root
  run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  [[ "$output" == *"staged rather than committed"* ]]
  [ "$(git -C memory rev-parse :ddaanet)" = "$TAKEN" ]
  BASE=$(git -C memory rev-parse HEAD)
  rm memory/dirty.md
  grep -vF '](dirty.md)' memory/MEMORY.md > "$BATS_TEST_TMPDIR/root" || true
  cat "$BATS_TEST_TMPDIR/root" > memory/MEMORY.md
}

# The take of ddaanet is staged on a dirty root whose index at HEAD holds no
# line of ddaanet's, so the compose takes the tier's carrier whole. Leaves TAKEN
# and BASE as take_staged_on_dirty_root does.
take_staged_of_unindexed_tier() {
  take_base_store ddaanet other
  : > memory/ddaanet/MEMORY.md
  git -C memory/ddaanet commit -qam "empty ddaanet"
  git -C memory/ddaanet push -q origin HEAD:live
  git -C memory/ddaanet push -q . HEAD:refs/heads/live
  grep -vF '](ddaanet/' memory/MEMORY.md > "$BATS_TEST_TMPDIR/root" || true
  cat "$BATS_TEST_TMPDIR/root" > memory/MEMORY.md
  commit_memory_state
  git -C memory push -q . HEAD:refs/heads/live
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
  [ "$(git -C memory diff --name-only "$BASE" "$book" | LC_ALL=C sort | tr '\n' ' ')" = "MEMORY.md ddaanet " ]

  [ "$(git -C memory log -1 --format=%B HEAD)" = "$(printf 'memory: record dirty\n\n**New dirty:** an uncommitted root fact.\n')" ]
  [ "$(git -C memory diff --name-only "$book" HEAD | LC_ALL=C sort | tr '\n' ' ')" = "MEMORY.md dirty.md " ]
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

@test "a take staged beside a dirty tier lands apart though root holds no fact of its own" {
  take_staged_then_tier_dirty
  seed_tier_bullet other bfact.md "a fact of the other tier"
  seed_root_bullet other/bfact.md "a fact of the other tier"
  run --separate-stderr commit_with "$(printf '== other ==\n\nother: record bfact\n\n== memory ==\n\nmemory: index the other tier fact')"
  [ "$status" -eq 0 ]
  [ "$(git -C memory rev-parse HEAD~2)" = "$BASE" ]
  [ "$(git -C memory log -1 --format=%s HEAD~1)" = "Update MEMORY.md for ddaanet tier merge." ]
  [ "$(git -C memory rev-parse HEAD~1:ddaanet)" = "$TAKEN" ]
  [ "$(git -C memory diff --name-only HEAD~1 HEAD | LC_ALL=C sort | tr '\n' ' ')" = "MEMORY.md other " ]
  [ "$(git -C memory log -1 --format=%B HEAD)" = "$(printf 'memory: index the other tier fact\n')" ]
  [ -z "$(git -C memory status --porcelain)" ]
}

# Tier `other`'s carrier holds no line at the pin HEAD records, so root's index
# at HEAD has none of its lines; it then gains a first, uncommitted fact.
@test "the bookkeeping commit takes no line of another tier's uncommitted carrier" {
  take_base_store ddaanet other
  : > memory/other/MEMORY.md
  rm memory/other/shared.md
  git -C memory/other add -A
  git -C memory/other commit -qm "empty other"
  git -C memory/other push -q . HEAD:refs/heads/live
  grep -vF '](other/shared.md)' memory/MEMORY.md > "$BATS_TEST_TMPDIR/root" || true
  cat "$BATS_TEST_TMPDIR/root" > memory/MEMORY.md
  commit_memory_state
  git -C memory push -q . HEAD:refs/heads/live
  push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo' >/dev/null
  dirty_root
  run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  [[ "$output" == *"staged rather than committed"* ]]
  seed_tier_bullet other first.md "the other tier's first fact"
  gitlore_compose memory >/dev/null
  run --separate-stderr commit_with "$(printf '== other ==\n\nother: record first\n\n== memory ==\n\nmemory: record dirty and first')"
  [ "$status" -eq 0 ]
  [ "$(git -C memory log -1 --format=%s HEAD~1)" = "Update MEMORY.md for ddaanet tier merge." ]
  git -C memory show HEAD~1:MEMORY.md | grep -qF '](ddaanet/upstream.md)'
  run ! bash -c 'git -C memory show HEAD~1:MEMORY.md | grep -qF "](other/first.md)"'
  git -C memory show HEAD:MEMORY.md | grep -qF '](other/first.md)'
  [ -z "$(git -C memory status --porcelain)" ]
}

@test "a failure after the bookkeeping commit still stages the parent's memory pointer" {
  take_staged_on_dirty_root
  stub_commit_script 'gitlore_commit_root() { return 1; }'
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 1 ]
  [ "$(git -C memory log -1 --format=%s HEAD)" = "Update MEMORY.md for ddaanet tier merge." ]
  [ "$(git ls-files -s -- memory | awk '{ print $2 }')" = "$(git -C memory rev-parse HEAD)" ]
}

@test "the bookkeeping commit takes no line of the taken tier's uncommitted carrier" {
  take_staged_of_unindexed_tier
  seed_tier_bullet ddaanet first.md "an uncommitted ddaanet fact"
  run --separate-stderr commit_with "$(printf '== ddaanet ==\n\nddaanet: record first\n\n== memory ==\n\nmemory: record dirty')"
  [ "$status" -eq 0 ]
  [ "$(git -C memory rev-parse HEAD~2)" = "$BASE" ]
  [ "$(git -C memory log -1 --format=%s HEAD~1)" = "Update MEMORY.md for ddaanet tier merge." ]
  git -C memory show HEAD~1:MEMORY.md | grep -qF '](ddaanet/upstream.md)'
  run ! bash -c 'git -C memory show HEAD~1:MEMORY.md | grep -qF "](ddaanet/first.md)"'
}

@test "a live advance that fails after the bookkeeping commit stages no pointer" {
  take_staged_on_dirty_root
  local pointer
  pointer=$(git ls-files -s -- memory | awk '{ print $2 }')
  stub_commit_script 'gitlore_advance_live() { return 1; }'
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 1 ]
  [ "$(git -C memory log -1 --format=%s HEAD)" = "Update MEMORY.md for ddaanet tier merge." ]
  [ "$(git ls-files -s -- memory | awk '{ print $2 }')" = "$pointer" ]
}

@test "a failed final live advance stages the pointer at the bookkeeping commit live holds" {
  take_staged_on_dirty_root
  stub_commit_script "$(cat <<'STUB'
eval "gitlore_real_advance_live() $(declare -f gitlore_advance_live | sed 1d)"
memory_advances=0
gitlore_advance_live() {
  if [ "$2" = memory ]; then
    memory_advances=$((memory_advances + 1))
    [ "$memory_advances" -lt 2 ] || return 1
  fi
  gitlore_real_advance_live "$@"
}
STUB
)"
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 1 ]
  [ "$(git -C memory log -1 --format=%B HEAD)" = "$(printf 'memory: record dirty\n\n**New dirty:** an uncommitted root fact.\n')" ]
  [ "$(git -C memory log -1 --format=%s HEAD~1)" = "Update MEMORY.md for ddaanet tier merge." ]
  [ "$(git -C memory rev-parse live)" = "$(git -C memory rev-parse HEAD~1)" ]
  [ "$(git ls-files -s -- memory | awk '{ print $2 }')" = "$(git -C memory rev-parse HEAD~1)" ]
}

@test "a commit landing after the snapshot is not reverted by the bookkeeping commit" {
  take_staged_on_dirty_root
  # Another writer lands other.md in the store, as a commit and in the shared
  # index, once the compose has read the snapshot and before the commit.
  stub_commit_script "$(cat <<'STUB'
eval "gitlore_real_compose_up() $(declare -f gitlore_compose_up | sed 1d)"
gitlore_compose_up() {
  local blob tree commit
  blob=$(printf 'landed meanwhile\n' | git -C "$mempath" hash-object -w --stdin)
  tree=$(
    export GIT_INDEX_FILE="$scratch/other-index"
    git -C "$mempath" read-tree HEAD
    git -C "$mempath" update-index --add --cacheinfo "100644,$blob,other.md"
    git -C "$mempath" write-tree
  )
  printf 'landed meanwhile\n' > "$mempath/other.md"
  commit=$(git -C "$mempath" commit-tree "$tree" -p HEAD -m "other writer")
  git -C "$mempath" update-ref HEAD "$commit"
  git -C "$mempath" update-index --add --cacheinfo "100644,$blob,other.md"
  gitlore_real_compose_up "$@"
}
STUB
)"
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"memory moved while the take was being recorded"* ]]
  [ "$(git -C memory show HEAD:other.md)" = "landed meanwhile" ]
  [ "$(git -C memory log -1 --format=%s HEAD~1)" = "other writer" ]
  [ "$(git -C memory rev-parse HEAD~2)" = "$BASE" ]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$TAKEN" ]
  [ -z "$(git -C memory status --porcelain)" ]
}

@test "a store whose HEAD is unborn has no takes to record" {
  git init -q "$BATS_TEST_TMPDIR/unborn"
  run --separate-stderr bash -c "source '$PLUGIN_ROOT/scripts/lib/util.sh' && source '$PLUGIN_ROOT/scripts/lib/log.sh' && source '$PLUGIN_ROOT/scripts/lib/resolve.sh' && gitlore_commit_staged_takes '$BATS_TEST_TMPDIR/unborn' ''"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
}

# update-ref fails on a held HEAD.lock while HEAD stays at the captured sha: the lock is retried, then git's message surfaces and the take
# is not folded into the approved commit.
@test "an update-ref failure with HEAD unmoved fails the bookkeeping commit" {
  take_staged_on_dirty_root
  # shellcheck disable=SC2030
  export GITLORE_GIT_RETRY_SCHEDULE="0.05 0.05"
  stub_commit_script "$(cat <<'STUB'
eval "gitlore_real_compose_up() $(declare -f gitlore_compose_up | sed 1d)"
gitlore_compose_up() {
  : > "$(git -C "$mempath" rev-parse --git-path HEAD.lock)"
  gitlore_real_compose_up "$@"
}
STUB
)"
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"failed, and nothing was committed"* ]]
  [[ "$stderr" == *".lock"* ]]
  [ "$(git -C memory rev-parse HEAD)" = "$BASE" ]
}

# git's text goes to the user only: the agent keeps gitlore's line and how the
# user sees git's.
@test "a failed bookkeeping commit under CLAUDECODE carries no git text" {
  take_staged_on_dirty_root
  # shellcheck disable=SC2030,SC2031
  export GITLORE_GIT_RETRY_SCHEDULE="0.05 0.05"
  stub_commit_script "$(cat <<'STUB'
eval "gitlore_real_compose_up() $(declare -f gitlore_compose_up | sed 1d)"
gitlore_compose_up() {
  : > "$(git -C "$mempath" rev-parse --git-path HEAD.lock)"
  gitlore_real_compose_up "$@"
}
STUB
)"
  CLAUDECODE=1 run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"failed, and nothing was committed"* ]]
  [[ "$stderr" == *"in their own terminal"* ]]
  [[ "$stderr" != *".lock"* ]] || { printf 'the agent channel carries git'\''s text:\n%s\n' "$stderr" >&2; return 1; }
}

@test "a HEAD.lock released while update-ref retries lets the bookkeeping commit land" {
  take_staged_on_dirty_root
  # shellcheck disable=SC2031
  export GITLORE_GIT_RETRY_SCHEDULE="0.05 0.05"
  stub_commit_script "$(cat <<'STUB'
eval "gitlore_real_compose_up() $(declare -f gitlore_compose_up | sed 1d)"
gitlore_compose_up() {
  lock=$(git -C "$mempath" rev-parse --git-path HEAD.lock)
  : > "$lock"
  gitlore_real_compose_up "$@"
}
# The holder lets go when the first retry sleeps, so no timing is involved.
sleep() { rm -f "$(git -C "$mempath" rev-parse --git-path HEAD.lock)"; }
STUB
)"
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"nothing was committed"* ]]
  [ "$(git -C memory rev-list --count "$BASE..HEAD")" -eq 2 ]
  [ "$(git -C memory rev-parse HEAD~2)" = "$BASE" ]
  [ "$(git -C memory log -1 --format=%s HEAD~1)" = "Update MEMORY.md for ddaanet tier merge." ]
}
