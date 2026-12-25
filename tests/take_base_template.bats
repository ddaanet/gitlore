#!/usr/bin/env bats
# take_base_store hands out copies of a store built once: a copy is the store a
# build in its place would have made.
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order

setup() {
  # A cache of this test's own: a stubbed builder here must not leave a template
  # for the run's other suites, nor one of theirs, built under other dates, be
  # copied here.
  BATS_RUN_TMPDIR="$BATS_TEST_TMPDIR/run"
  mkdir -p "$BATS_RUN_TMPDIR"
  setup_tmp_repo
  MEMORY_REMOTE="$TMP_REPO/.memory-remote.git"
  export MEMORY_REMOTE
}

# Everything a test can observe of the store in the working directory: the
# working files, refs, reflogs and configs byte for byte, and per repository the
# objects held, the index and what a plumbing diff calls changed.
store_snapshot() {
  local repo f
  find . -type f ! -path '*/objects/*' ! -name index | LC_ALL=C sort \
    | while IFS= read -r f; do printf '== %s %s\n' "$f" "$(file_mode "$f")"; cat "$f"; done
  find . -type l -o -type d ! -path '*/objects/*' | LC_ALL=C sort
  for repo in . memory memory/alpha memory/beta .bare-*.git .memory-remote.git; do
    printf '== objects of %s\n' "$repo"
    git -C "$repo" cat-file --batch-check --batch-all-objects
  done
  for repo in . memory memory/alpha memory/beta; do
    printf '== index of %s\n' "$repo"
    git -C "$repo" ls-files -s
    git -C "$repo" diff-files
    git -C "$repo" status --porcelain
  done
}

mask_seed_dir() { sed 's/\(gitlore-tier-seed\)\.[A-Za-z0-9]*/\1/'; }

@test "a copy equals a store built in its place, at a root holding a space" {
  # Pinned dates make the shas a function of the content alone.
  export GIT_AUTHOR_DATE='1700000000 +0000' GIT_COMMITTER_DATE='1700000000 +0000'
  # Physical, since a root spelled through a symlink is built in place.
  local root
  root="$(cd "$BATS_TEST_TMPDIR" && pwd -P)/proj dir & co"

  reroot_repo "$root"
  take_base_store alpha beta
  [ "$PWD" = "$root" ]
  # Before the snapshot, whose status refreshes an index by itself.
  run -0 git -C memory diff-files
  [ -z "$output" ]
  store_snapshot > "$BATS_TEST_TMPDIR/copy"

  reroot_repo "$root"
  build_take_base_store alpha beta
  store_snapshot > "$BATS_TEST_TMPDIR/fresh"

  # A build's memory reflog names the parent template it was itself copied from,
  # and a tier remote's config the mktemp directory it was seeded from.
  replace_literals "$(_gitlore_fixture_cache_dir)/parent-with-memory" "$root" - \
    "$BATS_TEST_TMPDIR/fresh" | mask_seed_dir > "$BATS_TEST_TMPDIR/want"
  mask_seed_dir < "$BATS_TEST_TMPDIR/copy" > "$BATS_TEST_TMPDIR/got"
  grep -qF "$root/.bare-alpha.git" "$BATS_TEST_TMPDIR/want"
  run -0 diff "$BATS_TEST_TMPDIR/want" "$BATS_TEST_TMPDIR/got"
}

# The store in the working directory names path $1 in no file and in no object
# of its memory, its tiers or their remotes.
assert_copy_never_names() {
  local repo
  run -1 grep -rlF -- "$1" .
  # Not the parent's: make_parent_with_memory leaves the .gitmodules it commits
  # naming its own template, in a build and a copy alike.
  for repo in memory memory/alpha memory/beta .bare-*.git .memory-remote.git; do
    git -C "$repo" cat-file --batch --batch-all-objects > "$BATS_TEST_TMPDIR/objects"
    run -1 grep -aF -- "$1" "$BATS_TEST_TMPDIR/objects"
    run -0 git -C "$repo" fsck --no-dangling
  done
}

@test "a copy names the cache nowhere, its memory objects included" {
  take_base_store alpha beta
  assert_copy_never_names "$(_gitlore_fixture_cache_dir)"
}

# Take a copy with the run directory reached through the symlink $1, and push a
# tier from it. $2 = the directory above the link and its target: it is part of
# both spellings, and of a url that a partial match leaves half rewritten.
assert_copy_through_link() {
  local above="$2" bare before
  BATS_RUN_TMPDIR="$1"
  take_base_store alpha beta
  bare="$(cd "$1" && pwd -P)/gitlore-fixture-cache/take-base-store+alpha+beta/.bare-alpha.git"
  before="$(git -C "$bare" rev-parse live)"
  assert_copy_never_names "$above"

  git -C memory/alpha commit -q --allow-empty -m "a tier fact"
  git -C memory/alpha push -q origin HEAD:refs/heads/live
  [ "$(git -C "$bare" rev-parse live)" = "$before" ]
  [ "$(git -C .bare-alpha.git rev-parse live)" = "$(git -C memory/alpha rev-parse HEAD)" ]
}

@test "a run directory behind a symlink leaves no template path in a copy" {
  local above
  above="$(cd "$BATS_TEST_TMPDIR" && pwd -P)"
  mkdir "$above/target"
  ln -s "$above/target" "$above/link"
  assert_copy_through_link "$above/link" "$above"
}

@test "a run directory whose physical path ends in its linked one leaves no template path in a copy" {
  # macOS: /var/folders/… is /private/var/folders/…, so the linked spelling is
  # found inside the physical one.
  local above
  above="$(cd "$BATS_TEST_TMPDIR" && pwd -P)"
  mkdir -p "$above/private$above/link"
  ln -s "$above/private$above/link" "$above/link"
  assert_copy_through_link "$above/link" "$above"
}

@test "each order of a tier list has a template of its own" {
  build_take_base_template() { mkdir -p "$1"; }
  # shellcheck disable=SC2317  # invoked indirectly, through the function under test
  copy_store_template() { printf '%s\n' "${1##*/}"; }
  run -0 take_base_store beta alpha
  [ "$output" = "take-base-store+beta+alpha" ]
  run -0 take_base_store alpha beta
  [ "$output" = "take-base-store+alpha+beta" ]
}

@test "a root spelled through a symlink, or a remote elsewhere, is built in place" {
  build_take_base_store() { printf 'built %s\n' "$*"; }
  copy_store_template() { echo copied; }
  ln -s "$TMP_REPO" "$BATS_TEST_TMPDIR/link"
  TMP_REPO="$BATS_TEST_TMPDIR/link" MEMORY_REMOTE="$BATS_TEST_TMPDIR/link/.memory-remote.git" \
    run -0 take_base_store alpha
  [ "$output" = "built alpha" ]
  MEMORY_REMOTE="$BATS_TEST_TMPDIR/elsewhere.git" run -0 take_base_store alpha
  [ "$output" = "built alpha" ]
}

@test "a store that is not published at live is refused as a template" {
  # The shape of a failure swallowed inside a helper: the tier's last push.
  mount_tier_at_live() { make_tier_in_memory "$1"; }
  gitlore_compose() { :; }
  git() {
    case "$*" in "-C memory push -q origin live") return 0 ;; esac
    command git "$@"
  }
  run -1 --separate-stderr take_base_store alpha
  # shellcheck disable=SC2154 # set by run --separate-stderr
  [[ "$stderr" == *"memory is not clean and published at live"* ]]
}
