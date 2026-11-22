#!/usr/bin/env bats
# scripts/add-tier.sh — mount (or create then mount) a memory tier. D17 3-iii.
# Invocation path, mount, create and the composed whole.
# Each @test is its own subshell; per-test exports are consumed within that same
# test, so SC2030/SC2031 are false positives here.
# shellcheck disable=SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/add-tier

# --- invocation path -------------------------------------------------------

@test "add-tier: the script is discoverable and executable" {
  [ -x "$ADD_TIER" ]
}

# --- mount -----------------------------------------------------------------

@test "add-tier: mount registers the tier in the memory store's own .gitmodules" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  [ -e memory/ddaanet/.git ]
  [ "$(git config --file memory/.gitmodules --get submodule.ddaanet.path)" = "ddaanet" ]
  # Discovery by enclosure: the PARENT's .gitmodules must not learn about it.
  run git config --file .gitmodules --get submodule.ddaanet.path
  [ "$status" -ne 0 ]
}

@test "add-tier: mount leaves the tier detached at live" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  git -C memory/ddaanet show-ref --verify --quiet refs/heads/live
  run git -C memory/ddaanet symbolic-ref -q HEAD
  [ "$status" -ne 0 ]                                    # detached
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$(git -C memory/ddaanet rev-parse live)" ]
}

# `submodule add` records the remote's DEFAULT branch, and the detach above then
# moves the tier onto `live`. `submodule update` pins from the memory store's
# INDEX (D43), so an unstaged move is walked back to the default branch at the
# next SessionStart — while the root index composed from the live carrier
# survives to describe facts the tier no longer holds. The mount advances a tier,
# so it owes the same staging every other advancing path performs.
@test "add-tier: mount stages the gitlink its detach moved" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  # `live` ahead of the default branch, so the detach genuinely moves HEAD and
  # the staged gitlink is not the one `submodule add` recorded.
  push_tier_fact ddaanet "- [x](x.md) — from live" >/dev/null
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  [ "$(git -C memory rev-parse :ddaanet)" = "$(git -C memory/ddaanet rev-parse HEAD)" ]
}

@test "add-tier: mount activates the tier as its own final step" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  # The intent already named this exact tier — no separate deliberate edit
  # needed to activate it.
  [ -f memory/.gitlore-tiers ]
  [ "$(cat memory/.gitlore-tiers)" = "ddaanet" ]
  [[ "$output" == *"activated"* ]]
  [[ "$output" == *".gitlore-tiers"* ]]
}

@test "add-tier: a second mount appends at the bottom, below an already-active tier" {
  make_parent_with_memory
  # `existing` is really mounted and on its pin, so the compose check has
  # nothing to refuse before the mount.
  make_tier_in_memory existing
  set_tier_manifest existing
  commit_memory_state
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  # Lowest precedence: never outranks a tier this repo already trusted.
  [ "$(cat memory/.gitlore-tiers)" = "$(printf 'existing\nddaanet')" ]
}

@test "add-tier: a second mount does not weld onto an unterminated manifest" {
  # .gitlore-tiers is documented as hand-editable, so a writer that leaves the
  # last line bare (a hand edit, an agent Edit) must not have its entry welded
  # onto the next append — that silently drops both tiers from the manifest.
  make_parent_with_memory
  make_tier_in_memory existing
  printf 'existing' > memory/.gitlore-tiers   # no trailing newline
  commit_memory_state
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  [ "$(cat memory/.gitlore-tiers)" = "$(printf 'existing\nddaanet')" ]
  run gitlore_active_tiers memory
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'existing\nddaanet')" ]
}

@test "add-tier: mount reports the tier's routing guidance" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"org-wide facts for ddaanet projects"* ]]
}

@test "add-tier: mount reports the import line for a tier carrying shared-claude.md" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet live shared)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  # Repo-root relative, so appending it verbatim to CLAUDE.md resolves.
  [[ "$output" == *"@memory/ddaanet/shared-claude.md"* ]]
  [[ "$output" == *"CLAUDE.md"* ]]
}

@test "add-tier: a tier with no shared-claude.md gets no import line" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  # A dangling `@` import loads nothing and says nothing, so the line is
  # reported only once the file is actually in the mounted tier.
  [[ "$output" != *"shared-claude"* ]]
}

@test "add-tier: mount stays quiet when CLAUDE.md already carries the import" {
  make_parent_with_memory
  printf '# Agent instructions\n\n@memory/ddaanet/shared-claude.md\n' > CLAUDE.md
  bare=$(make_tier_remote ddaanet live shared)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  # Same tier as the positive above; only CLAUDE.md differs.
  [[ "$output" != *"Append to CLAUDE.md"* ]]
}

@test "add-tier: a tier remote with no live branch mounts with a warning, not a failure" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet nolive)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ -e memory/ddaanet/.git ]
  [[ "$output" == *"warnings"* ]]
  [[ "$output" == *"live"* ]]
}

# --- create ----------------------------------------------------------------

@test "add-tier: create seeds the tier, pushes main and live, then mounts it" {
  make_parent_with_memory
  # An empty bare remote standing in for a freshly created GitHub repo.
  git init -q --bare "$TMP_REPO/.new-tier.git"
  write_intent "mode=create" "name=orgwide" "url=$TMP_REPO/.new-tier.git" \
    "description=Cross-project facts shared by all org repositories"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  # Default branch main with live alongside — a live default would be checked
  # out as a branch and break the ff-only propagation-in fetch.
  [ "$(git -C "$TMP_REPO/.new-tier.git" symbolic-ref --short HEAD)" = "main" ]
  git -C "$TMP_REPO/.new-tier.git" show-ref --verify --quiet refs/heads/main
  git -C "$TMP_REPO/.new-tier.git" show-ref --verify --quiet refs/heads/live

  # Mounted, detached at live, self-describing.
  [ -e memory/orgwide/.git ]
  run git -C memory/orgwide symbolic-ref -q HEAD
  [ "$status" -ne 0 ]
  grep -q 'description: "Cross-project facts shared by all org repositories"' \
    memory/orgwide/MEMORY.md
}

@test "add-tier: a description containing quotes seeds readable frontmatter" {
  # The description is agent-supplied prose. Interpolated raw into a double-
  # quoted YAML scalar it truncates at the first `"`, and the seeded carrier
  # then reads back as two garbage lines for the life of the tier.
  make_parent_with_memory
  git init -q --bare "$TMP_REPO/.new-tier.git"
  desc='Facts about the "core" team, a\b and all'
  write_intent "mode=create" "name=orgwide" "url=$TMP_REPO/.new-tier.git" \
    "description=$desc"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  run gitlore_get_frontmatter_description memory/orgwide/MEMORY.md
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 1 ]
  [ "$output" = "$desc" ]
}

@test "add-tier: create activates the tier too" {
  make_parent_with_memory
  git init -q --bare "$TMP_REPO/.new-tier.git"
  write_intent "mode=create" "name=orgwide" "url=$TMP_REPO/.new-tier.git" \
    "description=org facts"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(cat memory/.gitlore-tiers)" = "orgwide" ]
  [[ "$output" == *"activated"* ]]
}

@test "add-tier: create against an unreachable url mounts nothing" {
  make_parent_with_memory
  write_intent "mode=create" "name=orgwide" "url=$TMP_REPO/.no-such-remote.git" \
    "description=org facts"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not push"* ]]
  [ ! -e memory/orgwide ]
}

# --- sandbox-mask exclude (D89) -------------------------------------------

# The tier add-tier mounts ignores root sandbox masks from the mount on, before
# any session start: its own exclude, under the memory store's modules/, holds
# the block. Args: $1 = tier name.
assert_tier_ignores_masks() {
  local exclude
  exclude=$(git -C "memory/$1" rev-parse --path-format=absolute --git-path info/exclude)
  [ "$exclude" = "$TMP_REPO/.git/modules/gitlore-memory/modules/$1/info/exclude" ]
  mkdir -p "memory/$1/.claude"
  : > "memory/$1/.mcp.json"
  : > "memory/$1/.claude/settings.json"
  [ -z "$(git -C "memory/$1" status --porcelain)" ]
  # The block's own line is what ignores them.
  grep -Fqx -- '/.*' "$exclude"
}

@test "add-tier: a mounted tier's exclude ignores root sandbox masks" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  assert_tier_ignores_masks ddaanet
}

@test "add-tier: a created tier's exclude ignores root sandbox masks" {
  make_parent_with_memory
  git init -q --bare "$TMP_REPO/.new-tier.git"
  write_intent "mode=create" "name=orgwide" "url=$TMP_REPO/.new-tier.git" \
    "description=org facts"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  assert_tier_ignores_masks orgwide
}

# --- the composed whole ----------------------------------------------------

@test "add-tier: mount activates the tier for composition without a further edit" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  run gitlore_active_tiers memory
  [ "$status" -eq 0 ]
  [ "$output" = "ddaanet" ]
}
