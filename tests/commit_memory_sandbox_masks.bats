#!/usr/bin/env bats
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/commit-memory
load helpers/gh-mock

# The Claude Code command sandbox leaves zero-byte entries on disk under a
# sandboxed call's working directory for as long as the call runs. The commit
# skill runs gitlore-commit from inside the memory store, so the masks sit at
# the store root while the commit stages. The fixture stands them in as regular
# empty files, the shape the brief's commit recorded (blob e69de29). A
# character-device mask is not reproduced: mknod needs root, and the suite runs
# unprivileged. A session start has run before the masks appear, as in any
# session that commits: its exclude stage (D89) is what keeps them out.
MASKS=(.claude/agents .claude/commands .claude/hooks .claude/launch.json
  .claude/loop.md .claude/output-styles .claude/routines
  .claude/scheduled_tasks.json .claude/settings.json .claude/skills
  .claude/workflows .mcp.json)

# The approved commit the brief describes: a new root fact and its index line,
# and a tier fact whose commit moves the tier gitlink the root commit records.
# Leaves the masks in place at the root of the store at $1 (default memory).
seed_commit_with_masks() {
  local at="${1:-memory}"
  make_parent_with_memory
  mount_tier_at_live ddaanet
  start_session
  seed_tier_bullet ddaanet org-fact.md "org hook"
  seed_root_bullet sandbox-fact.md "root hook"
  printf -- '---\nname: sandbox-fact\ndescription: ""\n---\n\nbody\n' > memory/sandbox-fact.md
  mkdir -p "$at/.claude"
  local m
  for m in "${MASKS[@]}"; do : > "$at/$m"; done
  SUMMARY='== ddaanet ==

ddaanet: record the org fact

== memory ==

memory: record the sandbox fact'
}

# Run SessionStart in the fixture as a launched, enabled session does.
start_session() {
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$PLUGIN_ROOT/scripts/cc-hooks/session-start.sh"
  [ "$status" -eq 0 ]
}

# The paths commit $2 of store $1 adds or changes, one per line, sorted.
commit_paths() {
  git -C "$1" diff-tree --no-commit-id --name-only -r -z "$2" | tr '\0' '\n' | sort
}

# Every mask path in the listing on stdin, one per line.
masks_in() {
  local listing m
  listing=$(cat)
  for m in "${MASKS[@]}"; do
    if grep -Fqx -- "$m" <<<"$listing"; then printf '%s\n' "$m"; fi
  done
}

@test "the root commit stage, not the tier sync or a take, is what reaches the masks" {
  seed_commit_with_masks
  # gitlore_commit_root wrapped: what is staged in memory when it is entered,
  # after the tier sync and the take records ran, and what its commit holds.
  stub_commit_script "eval \"\$(declare -f gitlore_commit_root | sed '1s/gitlore_commit_root/gitlore_commit_root_unwrapped/')\"
gitlore_commit_root() {
  git -C \"\$1\" diff --cached --name-only -z | tr '\\0' '\\n' > \"$BATS_TEST_TMPDIR/staged-on-entry\"
  gitlore_commit_root_unwrapped \"\$@\" || return 1
  git -C \"\$1\" diff-tree --no-commit-id --name-only -r -z HEAD | tr '\\0' '\\n' > \"$BATS_TEST_TMPDIR/root-commit\"
}"
  cd memory
  run --separate-stderr commit_with "$SUMMARY"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/staged-on-entry" ]
  # Nothing upstream of the root commit staged a mask in memory.
  [ -z "$(masks_in < "$BATS_TEST_TMPDIR/staged-on-entry")" ]
  # The tier sync stages only inside the tier, and its commit holds the fact.
  [ -z "$(commit_paths ddaanet HEAD | masks_in)" ]
  [[ "$(commit_paths ddaanet HEAD)" == *org-fact.md* ]] || false
  # The root commit is the one that would carry them: gitlore_commit_root.
  [ -s "$BATS_TEST_TMPDIR/root-commit" ]
  [ -z "$(masks_in < "$BATS_TEST_TMPDIR/root-commit")" ]
}

@test "gitlore-commit run from the store holds what the summary names and no mask" {
  seed_commit_with_masks
  [ -x "$PLUGIN_ROOT/bin/gitlore-commit" ]
  cd memory
  # The skill's form: from the memory store, the summary on stdin.
  run --separate-stderr "$PLUGIN_ROOT/bin/gitlore-commit" <<<"$SUMMARY"
  [ "$status" -eq 0 ]
  [ "$(git log -1 --pretty=%s)" = "memory: record the sandbox fact" ]
  paths=$(commit_paths . HEAD)
  [ -z "$(masks_in <<<"$paths")" ]
  # What the commit carries besides: the fact, its index line, the tier gitlink.
  [ "$paths" = "$(printf '%s\n' MEMORY.md ddaanet sandbox-fact.md)" ]
  [[ "$(git show HEAD:MEMORY.md)" == *'](sandbox-fact.md) — root hook'* ]] || false
  [ "$(git rev-parse HEAD:ddaanet)" = "$(git -C ddaanet rev-parse HEAD)" ]
  # The masks are left where the sandbox put them, untracked and untouched.
  local m
  for m in "${MASKS[@]}"; do
    [ -f "$m" ]
    [ ! -s "$m" ]
    [ -z "$(git ls-files -- "$m")" ]
  done
  # The parent records the memory commit the run made.
  [ "$(git -C "$TMP_REPO" rev-parse :memory)" = "$(git rev-parse HEAD)" ]
}

@test "masks at a tier's root stay out of the tier's commit and memory's" {
  seed_commit_with_masks memory/ddaanet
  cd memory
  run --separate-stderr "$PLUGIN_ROOT/bin/gitlore-commit" <<<"$SUMMARY"
  [ "$status" -eq 0 ]
  [ "$(commit_paths ddaanet HEAD)" = "$(printf '%s\n' MEMORY.md org-fact.md)" ]
  [ "$(commit_paths . HEAD)" = "$(printf '%s\n' MEMORY.md ddaanet sandbox-fact.md)" ]
  [ -z "$(git -C ddaanet ls-files -- .claude .mcp.json)" ]
  [ -z "$(git -C ddaanet status --porcelain)" ]
}

@test "ignored masks at the root are not root content: a tier-only summary commits" {
  make_parent_with_memory
  mount_tier_at_live ddaanet
  start_session
  seed_tier_bullet ddaanet org-fact.md "org hook"
  mkdir -p memory/.claude
  local m
  for m in "${MASKS[@]}"; do : > "memory/$m"; done
  cd memory
  run --separate-stderr "$PLUGIN_ROOT/bin/gitlore-commit" <<<'== ddaanet ==

ddaanet: record the org fact'
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"no 'memory' section"* ]] || false
  [ "$(git -C ddaanet log -1 --pretty=%s)" = "ddaanet: record the org fact" ]
  [ -z "$(commit_paths . HEAD | masks_in)" ]
}

@test "ignored masks at a tier's root do not make the tier a store with changes" {
  make_parent_with_memory
  mount_tier_at_live ddaanet
  start_session
  seed_root_bullet sandbox-fact.md "root hook"
  printf -- '---\nname: sandbox-fact\ndescription: ""\n---\n\nbody\n' > memory/sandbox-fact.md
  mkdir -p memory/ddaanet/.claude
  local m
  for m in "${MASKS[@]}"; do : > "memory/ddaanet/$m"; done
  cd memory
  run --separate-stderr "$PLUGIN_ROOT/bin/gitlore-commit" <<<'== memory ==

memory: record the sandbox fact'
  [ "$status" -eq 0 ]
  [ "$(git log -1 --pretty=%s)" = "memory: record the sandbox fact" ]
  [ "$(commit_paths . HEAD)" = "$(printf '%s\n' MEMORY.md sandbox-fact.md)" ]
}

# A store made mid-session has had no session start: install and add-tier write
# its exclude themselves (D89), so a commit later in that same session leaves the
# masks out.
@test "after install, with no session start since, masks at memory's root stay out of its commit" {
  isolate_home
  install_gh_mock
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/install/run.sh" memory local
  [ "$status" -eq 0 ]
  seed_root_bullet sandbox-fact.md "root hook"
  printf -- '---\nname: sandbox-fact\ndescription: ""\n---\n\nbody\n' > memory/sandbox-fact.md
  mkdir -p memory/.claude
  local m
  for m in "${MASKS[@]}"; do : > "memory/$m"; done
  cd memory
  run --separate-stderr "$PLUGIN_ROOT/bin/gitlore-commit" <<<'== memory ==

memory: record the sandbox fact'
  [ "$status" -eq 0 ]
  [ "$(git log -1 --pretty=%s)" = "memory: record the sandbox fact" ]
  [ "$(commit_paths . HEAD)" = "$(printf '%s\n' MEMORY.md sandbox-fact.md)" ]
}

@test "after add-tier, with no session start since, masks at the tier's root stay out of its commit" {
  make_parent_with_memory
  start_session
  local bare
  bare=$(make_tier_remote ddaanet)
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  printf '%s\n' mode=mount name=ddaanet "url=$bare" > "$BATS_TEST_TMPDIR/intent"
  SUMMARY='== ddaanet ==

ddaanet: record the org fact

== memory ==

memory: compose the org fact'
  run --separate-stderr "$PLUGIN_ROOT/bin/gitlore-add-tier" < "$BATS_TEST_TMPDIR/intent"
  [ "$status" -eq 0 ]
  seed_tier_bullet ddaanet org-fact.md "org hook"
  mkdir -p memory/ddaanet/.claude
  local m
  for m in "${MASKS[@]}"; do : > "memory/ddaanet/$m"; done
  cd memory
  # The tier is active, so its new line is composed into the root index first.
  run --separate-stderr "$PLUGIN_ROOT/bin/gitlore-compose"
  [ "$status" -eq 0 ]
  run --separate-stderr "$PLUGIN_ROOT/bin/gitlore-commit" <<<"$SUMMARY"
  [ "$status" -eq 0 ]
  [ "$(git -C ddaanet log -1 --pretty=%s)" = "ddaanet: record the org fact" ]
  [ "$(commit_paths ddaanet HEAD)" = "$(printf '%s\n' MEMORY.md org-fact.md)" ]
  [ "$(commit_paths . HEAD)" = "$(printf '%s\n' MEMORY.md ddaanet)" ]
}
