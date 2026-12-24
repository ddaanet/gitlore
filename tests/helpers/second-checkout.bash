#!/usr/bin/env bash
# A second checkout of the fixture repository, sharing its remotes, which the
# lost-pin suites publish memory from. Needs tier-fixtures and take-order.

# take_base_store, then the second checkout in $second. Leaves $held, the tier
# commit both checkouts hold.
# shellcheck disable=SC2034   # used by callers' @test bodies
second_checkout() {
  take_base_store
  held=$(git -C memory rev-parse live:ddaanet)
  copy_to_second_checkout
}

# Copy the store as it stands into a second checkout, in $second.
copy_to_second_checkout() {
  second="$BATS_TEST_TMPDIR/second"
  mkdir "$second"
  cp -a "$TMP_REPO/." "$second/"
}

# The second checkout commits ddaanet fact $1 through gitlore-commit.
# Args: $2 = a root fact the same commit adds too (optional).
second_commits_tier_fact() {
  (
    cd "$second" || exit 1
    [ -z "${2-}" ] || write_root_fact "$2"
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
    write_root_fact "$1"
    printf '== memory ==\nmemory: %s\n' "$1" | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
}

# Root fact $1 and its index line, in the checkout that is the cwd.
write_root_fact() {
  printf -- '---\nname: %s\ndescription: ""\n---\n\nbody\n' "$1" > "memory/$1.md"
  seed_root_bullet "$1.md" "a root fact"
}

# The second checkout pushes memory past gitlore, its tier commits unpublished.
second_pushes_memory_raw() {
  git -C "$second/memory" push -q --no-recurse-submodules origin live
}
