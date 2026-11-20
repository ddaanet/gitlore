#!/usr/bin/env bats
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures

# `load helpers/setup` already sources every scripts/lib/*.sh, which is where
# gitlore_tier_paths / gitlore_active_tiers come from. Re-sourcing util.sh here
# would fail on its readonly constants, so only the file under test is named.
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/index-compose.sh"

setup()    { setup_tmp_repo; }
teardown() { teardown_tmp_repo; }

@test "bullet_path extracts the path from a well-formed bullet" {
  run gitlore_bullet_path '- [Some Title](foo_bar.md) — the hook text'
  [ "$status" -eq 0 ]
  [ "$output" = "foo_bar.md" ]
}

@test "bullet_path handles a prefixed path and a hook containing parens" {
  run gitlore_bullet_path '- [T](ddaanet/x.md) — hook (with parens) — and a dash'
  [ "$output" = "ddaanet/x.md" ]
}

@test "bullet_path rejects a non-bullet and a bullet with no link" {
  run gitlore_bullet_path '# Memory Index'
  [ "$status" -eq 1 ]
  run gitlore_bullet_path '- [just a bracketed phrase] and prose'
  [ "$status" -eq 1 ]
}

@test "bullet_path accepts a bullet with no hook separator" {
  run gitlore_bullet_path '- [T](foo.md)'
  [ "$status" -eq 0 ]
  [ "$output" = "foo.md" ]
}

@test "reprefix and deprefix round-trip, preserving title and hook" {
  line='- [Some Title](foo.md) — hook — with an em dash'
  run gitlore_bullet_reprefix "$line" ddaanet
  [ "$output" = '- [Some Title](ddaanet/foo.md) — hook — with an em dash' ]
  run gitlore_bullet_deprefix "$output" ddaanet
  [ "$output" = "$line" ]
}

@test "deprefix refuses a line that does not carry the prefix" {
  run gitlore_bullet_deprefix '- [T](foo.md) — h' ddaanet
  [ "$status" -eq 1 ]
}

@test "index_region reports the first and last bullet lines" {
  printf '# Head\n\n- [A](a.md) — x\n- [B](b.md) — y\n\nTrailing prose\n' > idx.md
  run gitlore_index_region idx.md
  [ "$output" = "3 4" ]
}

@test "index_region reports 0 0 for a bulletless index" {
  printf -- '---\ndescription: "d"\n---\n\n# Tier\n' > idx.md
  run gitlore_index_region idx.md
  [ "$output" = "0 0" ]
}

@test "index_part splits preamble, bullets and trailer" {
  printf '# Head\n\n- [A](a.md) — x\n- [B](b.md) — y\n\nTrailing prose\n' > idx.md
  run gitlore_index_part idx.md preamble
  [ "$output" = "$(printf '# Head\n')" ]
  run gitlore_index_part idx.md bullets
  [ "$output" = "$(printf -- '- [A](a.md) — x\n- [B](b.md) — y')" ]
  run gitlore_index_part idx.md trailer
  [ "$output" = "$(printf '\nTrailing prose')" ]
}

@test "index_part of a bulletless index is all preamble" {
  printf -- '---\ndescription: "d"\n---\n\n# Tier\n' > idx.md
  run gitlore_index_part idx.md bullets
  [ -z "$output" ]
  run gitlore_index_part idx.md trailer
  [ -z "$output" ]
  run gitlore_index_part idx.md preamble
  [[ "$output" == *"# Tier"* ]]
}

@test "tier_of attributes a prefixed path to a mounted tier" {
  tiers=$(printf 'ddaanet\nlore\n')
  run gitlore_tier_of "ddaanet/x.md" "$tiers"
  [ "$status" -eq 0 ]
  [ "$output" = "ddaanet" ]
}

@test "tier_of rejects a bare path and an unknown prefix" {
  tiers=$(printf 'ddaanet\n')
  run gitlore_tier_of "x.md" "$tiers"
  [ "$status" -eq 1 ]
  run gitlore_tier_of "gone/x.md" "$tiers"
  [ "$status" -eq 1 ]
}

@test "check passes on a well-formed store" {
  make_parent_with_memory
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  seed_root_bullet "project_overview.md" "the project"
  run gitlore_compose_check memory
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "check fails on a duplicate path in the root index" {
  make_parent_with_memory
  seed_root_bullet "dup.md" "first"
  seed_root_bullet "dup.md" "second"
  run gitlore_compose_check memory
  [ "$status" -eq 1 ]
  [[ "$output" == *"duplicate"* ]]
  [[ "$output" == *"dup.md"* ]]
}

@test "check fails when the manifest lists a tier that is not mounted" {
  make_parent_with_memory
  set_tier_manifest ghost
  run gitlore_compose_check memory
  [ "$status" -eq 1 ]
  [[ "$output" == *"ghost"* ]]
  [[ "$output" == *"not mounted"* ]]
}

@test "check fails on a root bullet whose prefix names no mounted tier" {
  make_parent_with_memory
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  seed_root_bullet "removed_tier/orphan.md" "leftover"
  run gitlore_compose_check memory
  [ "$status" -eq 1 ]
  [[ "$output" == *"removed_tier/orphan.md"* ]]
}

@test "check fails on a non-bullet line inside the bullet region" {
  make_parent_with_memory
  seed_root_bullet "a.md" "x"
  printf '\nSome interleaved prose\n\n' >> memory/MEMORY.md
  seed_root_bullet "b.md" "y"
  run gitlore_compose_check memory
  [ "$status" -eq 1 ]
  [[ "$output" == *"interleaved"* ]]
}

@test "check fails on a line welding two pointer bullets together" {
  # The data-loss shape: an `Edit` deletion consuming the separator on both
  # sides joins two bullets onto one physical line. It parses as ONE valid
  # bullet for the first path, so neither the duplicate nor the interleaved
  # rule sees anything — and the second path simply disappears from every
  # parse of the index, which the next compose reads as a root-side delete.
  make_parent_with_memory
  seed_root_bullet "kept.md" "first hook"
  printf -- '- [A](welded_a.md) — hook a- [B](welded_b.md) — hook b\n' >> memory/MEMORY.md
  run gitlore_compose_check memory
  [ "$status" -eq 1 ]
  [[ "$output" == *"welds"* ]]
  [[ "$output" == *"welded_b.md"* ]]   # names the path that would vanish
}

@test "check names the welded line, and the weld survives a missing separator" {
  # Glue that lands before the first hook's separator leaves the line with no
  # `) — ` between the two links at all, so a rule keyed on the separator
  # would miss it. Keyed on the first link's closing paren, it does not.
  make_parent_with_memory
  printf -- '- [A](welded_a.md)- [B](welded_b.md) — hook b\n' >> memory/MEMORY.md
  run gitlore_compose_check memory
  [ "$status" -eq 1 ]
  [[ "$output" == *"welds"* ]]
  [[ "$output" == *"welded_b.md"* ]]
}

@test "check leaves a hook carrying parens, dashes and a bracket alone" {
  # The negative half of the pair: the rule must not fire on ordinary hooks.
  # A bracketed span and a parenthetical are both common in real hooks; only a
  # second BULLET is corruption.
  make_parent_with_memory
  seed_root_bullet "fine.md" 'hook (with parens) — and [a bracket] and a - dash'
  run gitlore_compose_check memory
  [ "$status" -eq 0 ]
}

@test "check inspects tier carriers too, not just the root" {
  make_parent_with_memory
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  seed_tier_bullet ddaanet dup.md "first"
  seed_tier_bullet ddaanet dup.md "second"
  run gitlore_compose_check memory
  [ "$status" -eq 1 ]
  [[ "$output" == *"duplicate"* ]]
}

@test "problems from two indexes stay on separate lines" {
  # Each index's problems are captured separately, and a capture drops its
  # trailing newline: without one added back, the root's last problem and the
  # carrier's first share a line — and that string is the refusal banner the
  # user reads.
  make_parent_with_memory
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  seed_root_bullet "ddaanet/dup.md" "first"
  seed_root_bullet "ddaanet/dup.md" "second"
  seed_tier_bullet ddaanet other.md "first"
  seed_tier_bullet ddaanet other.md "second"
  run gitlore_compose_check memory
  [ "$status" -eq 1 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = "memory/MEMORY.md: duplicate pointer path ddaanet/dup.md" ]
  [ "${lines[1]}" = "memory/ddaanet/MEMORY.md: duplicate pointer path other.md" ]
}

@test "a mounted but unlisted tier is dormant, not an error" {
  make_parent_with_memory
  make_tier_in_memory ddaanet
  set_tier_manifest
  run gitlore_compose_check memory
  [ "$status" -eq 0 ]
}

# A composed, committed store with a project line, then its tier left registered
# with no checkout. Root's copy is what the assertions compare against.
store_with_unreachable_tier() {
  make_parent_with_memory
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  seed_tier_bullet ddaanet kept.md "carried by both"
  printf 'x\n' > memory/proj.md
  seed_root_bullet "proj.md" "a project fact"
  gitlore_compose memory
  git -C memory/ddaanet add -A
  git -C memory/ddaanet commit -q -m "tier fact"
  commit_memory_state
  unmaterialize_tier ddaanet
  grep -qF '](ddaanet/kept.md)' memory/MEMORY.md
  cp memory/MEMORY.md "$BATS_TEST_TMPDIR/root-before"
}

@test "compose keeps root's lines for a tier with no checkout and writes nothing" {
  store_with_unreachable_tier
  run gitlore_compose memory
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  cmp memory/MEMORY.md "$BATS_TEST_TMPDIR/root-before"
  [ -z "$(ls -A memory/ddaanet)" ]
  [ -z "$(git -C memory status --porcelain)" ]
}

@test "the adoption and the orphan and restore reports leave a tier with no checkout alone" {
  store_with_unreachable_tier
  # The restore is read before a pass and the orphans after one; neither has a
  # carrier to read here.
  [ -z "$(gitlore_compose_restores memory)$(gitlore_compose_orphans memory)" ]
  # Listed as the continuation lists a tier ahead of OURS: with no checkout it
  # has no carrier to merge.
  run gitlore_compose_up memory ddaanet HEAD:
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  cmp memory/MEMORY.md "$BATS_TEST_TMPDIR/root-before"
  [ -z "$(ls -A memory/ddaanet)" ]
}

@test "a tier with no checkout leaves no compose pending" {
  store_with_unreachable_tier
  run gitlore_compose_pending memory
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "a tier listed twice in the manifest composes as if listed once" {
  make_parent_with_memory
  make_tier_in_memory ddaanet
  seed_tier_bullet ddaanet a.md "first"
  set_tier_manifest ddaanet ddaanet
  run gitlore_compose memory
  [ "$status" -eq 0 ]
  assert_bullets memory/MEMORY.md '- [a](ddaanet/a.md) — first'
}

@test "gitlore_active_tiers lists a duplicate once, at its first position, spaces intact" {
  make_parent_with_memory
  printf 'b tier\na\n  b tier  \na\nc\n' > memory/.gitlore-tiers
  run gitlore_active_tiers memory
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'b tier\na\nc')" ]
}
