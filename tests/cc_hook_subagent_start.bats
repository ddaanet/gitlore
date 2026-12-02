#!/usr/bin/env bats
# shellcheck disable=SC2154,SC2030,SC2031
bats_require_minimum_version 1.5.0

# The SubagentStart hook: a subagent gets neither the main session's
# MEMORY.md nor the SessionStart line naming the store, so the hook hands it one
# line carrying the store's path and the index's path.

load helpers/setup
load helpers/fixtures
load helpers/cc-hook-session-start

HOOKS_JSON="$PLUGIN_ROOT/hooks/hooks.json"

# The command string registered for SubagentStart, as hooks.json holds it.
registered_command() {
  jq -r '.hooks.SubagentStart[0].hooks[0].command // empty' "$HOOKS_JSON"
}

# The script that command resolves to under CLAUDE_PLUGIN_ROOT.
registered_script() {
  local cmd
  cmd=$(registered_command)
  cmd="${cmd#\"}"; cmd="${cmd%\"}"
  printf '%s\n' "${cmd//\$\{CLAUDE_PLUGIN_ROOT\}/$CLAUDE_PLUGIN_ROOT}"
}

# Run the hook as Claude Code does: the registered command string through a
# shell, CLAUDE_PLUGIN_ROOT and CLAUDE_PROJECT_DIR set, the payload on stdin.
# Args: $1 = agent_type (default general-purpose), $2 = project dir (default $PWD),
# $3 = the payload's cwd (default: the project dir).
# The hook must be registered and executable before its output means anything.
run_subagent_start() {
  local agent_type="${1-general-purpose}" project="${2-$PWD}" cmd payload
  local payload_cwd="${3-$project}"
  cmd=$(registered_command)
  [ -n "$cmd" ] || { echo "hooks.json has no SubagentStart command" >&2; return 1; }
  [ -x "$(registered_script)" ] || { echo "$(registered_script) is not an executable file" >&2; return 1; }
  payload=$(jq -nc --arg t "$agent_type" --arg c "$payload_cwd" \
    '{agent_id:"a1b2c3",agent_type:$t,cwd:$c,session_id:"s-1",transcript_path:"/nonexistent/t.jsonl",hook_event_name:"SubagentStart"}')
  CLAUDE_PROJECT_DIR="$project" run --separate-stderr bash -c "$cmd" <<<"$payload"
}

assert_subagent_start_silent() {
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "hooks.json registers SubagentStart once, with no matcher, in the shared command form" {
  [ "$(jq '.hooks.SubagentStart | length' "$HOOKS_JSON")" -eq 1 ]
  [ "$(jq '.hooks.SubagentStart[0] | has("matcher")' "$HOOKS_JSON")" = false ]
  [ "$(jq '.hooks.SubagentStart[0].hooks | length' "$HOOKS_JSON")" -eq 1 ]
  [ "$(jq -r '.hooks.SubagentStart[0].hooks[0].type' "$HOOKS_JSON")" = command ]
  # shellcheck disable=SC2016 # the literal ${CLAUDE_PLUGIN_ROOT} is the registered text
  [ "$(registered_command)" = '"${CLAUDE_PLUGIN_ROOT}/scripts/cc-hooks/subagent-start.sh"' ]
}

@test "the registered SubagentStart command resolves to an executable file" {
  [ -n "$(registered_command)" ]
  [ -x "$(registered_script)" ]
  [ "$(registered_script)" = "$PLUGIN_ROOT/scripts/cc-hooks/subagent-start.sh" ]
}

@test "enabled project: one JSON object carrying the store path and the index path" {
  make_parent_with_memory
  enable_gitlore
  run_subagent_start general-purpose "$PWD"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | jq -c 'keys')" = '["hookSpecificOutput"]' ]
  [ "$(printf '%s\n' "$output" | jq -c '.hookSpecificOutput | keys')" = '["additionalContext","hookEventName"]' ]
  [ "$(printf '%s\n' "$output" | jq -r '.hookSpecificOutput.hookEventName')" = SubagentStart ]
  line=$(printf '%s\n' "$output" | jq -r '.hookSpecificOutput.additionalContext')
  [[ "$line" == *"$TMP_REPO/memory/MEMORY.md"* ]] || false
  # The store path stands alone, not only as the prefix of the index path.
  stripped="${line//"$TMP_REPO/memory/MEMORY.md"/}"
  [[ "$stripped" == *"$TMP_REPO/memory"* ]]
}

@test "the line says to read the index before a recall unless it is already in context" {
  make_parent_with_memory
  enable_gitlore
  run_subagent_start general-purpose "$PWD"
  [ "$status" -eq 0 ]
  line=$(printf '%s\n' "$output" | jq -r '.hookSpecificOutput.additionalContext')
  [[ "$line" == *"read it once before a recall, unless the whole index is already in your context"* ]] || false
}

@test "the paths follow the registered memory path, not a fixed name" {
  make_parent_with_memory docs-memory
  cd "$TMP_REPO"
  enable_gitlore
  run_subagent_start general-purpose "$PWD"
  [ "$status" -eq 0 ]
  line=$(printf '%s\n' "$output" | jq -r '.hookSpecificOutput.additionalContext')
  [[ "$line" == *"$TMP_REPO/docs-memory/MEMORY.md"* ]] || false
  [[ "$line" != *"$TMP_REPO/memory/"* ]]
}

@test "a project root containing a space yields the correct paths" {
  local root="$TMP_REPO/with space"
  _gitlore_build_parent_with_memory "$root" memory
  cd "$root"
  enable_gitlore
  run_subagent_start general-purpose "$root"
  [ "$status" -eq 0 ]
  line=$(printf '%s\n' "$output" | jq -r '.hookSpecificOutput.additionalContext')
  [[ "$line" == *"$root/memory/MEMORY.md"* ]] || false
  stripped="${line//"$root/memory/MEMORY.md"/}"
  [[ "$stripped" == *"$root/memory"* ]]
}

@test "the project root is CLAUDE_PROJECT_DIR, not the payload cwd or the process cwd" {
  make_parent_with_memory
  enable_gitlore
  # A worktree-isolated subagent: payload cwd and process cwd sit in a worktree,
  # a different git toplevel from the launch repo, enabled like it so a hook
  # rooted there would emit its paths rather than stay silent.
  local wt="$TMP_REPO/wt"
  git worktree add -q --detach "$wt"
  mkdir -p "$wt/.claude"
  cp .claude/settings.json "$wt/.claude/settings.json"
  [ "$(git -C "$wt" rev-parse --show-toplevel)" = "$wt" ]
  cd "$wt"
  run_subagent_start general-purpose "$TMP_REPO" "$wt"
  [ "$status" -eq 0 ]
  line=$(printf '%s\n' "$output" | jq -r '.hookSpecificOutput.additionalContext')
  [[ "$line" != *"$wt/"* ]] || false
  [[ "$line" == *"$TMP_REPO/memory/MEMORY.md"* ]]
}

@test "a fork gets nothing: it inherits the parent's context" {
  make_parent_with_memory
  enable_gitlore
  run_subagent_start fork "$PWD"
  assert_subagent_start_silent
}

@test "no settings.json: exit 0, empty stdout" {
  make_parent_with_memory
  run_subagent_start general-purpose "$PWD"
  assert_subagent_start_silent
}

@test "gitlore.enabled false: exit 0, empty stdout" {
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":false}}\n' > .claude/settings.json
  run_subagent_start general-purpose "$PWD"
  assert_subagent_start_silent
}

@test "no memory submodule registered: exit 0, empty stdout" {
  enable_gitlore
  run_subagent_start general-purpose "$PWD"
  assert_subagent_start_silent
}

@test "a malformed settings.json: exit 0, empty stdout" {
  make_parent_with_memory
  mkdir -p .claude
  printf 'this is not json\n' > .claude/settings.json
  run_subagent_start general-purpose "$PWD"
  assert_subagent_start_silent
}
