#!/usr/bin/env bats
# scripts/vibe-hooks/subagent-store-line.sh, the D87 port to Vibe: a foreign
# pre_tool hook (match "task") that prepends the memory-store line to a
# subagent's task prompt, gated on the install's hooksDir pin (project and
# --user wiring share the gate).
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/vibe

setup() {
  setup_vibe_fixture pin
  HOOK="$PLUGIN_ROOT/scripts/vibe-hooks/subagent-store-line.sh"
}

teardown() { teardown_tmp_repo; }

# The exact D87 line for this fixture's store, as the script composes it.
store_line() {
  printf '%s' \
    "gitlore: the memory store is at $TMP_REPO/memory; its index, $TMP_REPO/memory/MEMORY.md, is not loaded in this agent: read it once before a recall. Skills and commands that open the store or run a command on it use this path."
}

# A Vibe pre_tool payload for the task tool: $1 = cwd, $2 = task, $3 = agent.
task_payload() {
  jq -nc --arg cwd "$1" --arg task "${2-explore the tests}" --arg agent "${3-explore}" \
    '{hook_event_name:"pre_tool", cwd:$cwd, tool_name:"task", tool_call_id:"c1",
      tool_input:{task:$task, agent:$agent}}'
}

@test "rewrite: the store line is prepended to task and agent is preserved" {
  task_payload "$TMP_REPO" > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$HOOK" < "$BATS_RUN_TMPDIR/payload"
  task=$(jq -r '.hook_specific_output.tool_input.task' <<<"$output")
  [[ "$task" == "$(store_line)"* ]]
  [[ "$(tail -n 1 <<<"$task")" = "explore the tests" ]]
  [ "$(jq -r '.hook_specific_output.tool_input.agent' <<<"$output")" = explore ]
}

@test "rewrite: tool_input fields beyond task and agent survive the splice" {
  # Built in two jq steps on purpose: TaskArgs carries only task/agent today,
  # and the splice must keep whatever else a later Vibe version adds to it.
  jq -nc --arg cwd "$TMP_REPO" \
    '{hook_event_name:"pre_tool", cwd:$cwd, tool_name:"task", tool_call_id:"c1",
      tool_input:{task:"explore", agent:"explore", custom_field: 7}}' \
    > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$HOOK" < "$BATS_RUN_TMPDIR/payload"
  [ "$(jq -r '.hook_specific_output.tool_input.custom_field' <<<"$output")" = 7 ]
  [ "$(jq -r '.hook_specific_output.tool_input.agent' <<<"$output")" = explore ]
}

@test "gate: a tool call that is not task is passed through silently" {
  jq -nc --arg cwd "$TMP_REPO" \
    '{hook_event_name:"pre_tool", cwd:$cwd, tool_name:"bash", tool_input:{command:"ls"}}' \
    > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$HOOK" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
}

@test "gate: a repo without the hooksDir pin is passed through silently" {
  git -C "$TMP_REPO" config --unset gitlore.hooksDir
  task_payload "$TMP_REPO" > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$HOOK" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
}

@test "gate: an unwired repo on the cwd climb is passed through silently" {
  # The Vibe form has no launch-repo env var; the climb walks out to the first
  # repo holding memory. A sibling repo registers a memory submodule but no
  # hooksDir pin — the note path the no-submodule fixture points at.
  sibling="$BATS_TEST_TMPDIR/sibling"
  git init -q "$sibling"
  printf '[submodule "gitlore-memory"]\n\tpath = memory\n\turl = https://example.invalid/gitlore-memory.git\n' \
    > "$sibling/.gitmodules"
  task_payload "$sibling" > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$HOOK" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
}

@test "gate: a task input with no task text is passed through silently" {
  jq -nc --arg cwd "$TMP_REPO" \
    '{hook_event_name:"pre_tool", cwd:$cwd, tool_name:"task", tool_input:{agent:"explore"}}' \
    > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$HOOK" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
}

@test "already carries: a prompt that opens with the store line is not rewritten again" {
  task_payload "$TMP_REPO" "$(store_line)
then the real prompt" > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$HOOK" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
}

@test "cwd: the store resolves from the stdin cwd, not the hook's process cwd" {
  subdir="$TMP_REPO/sub"
  mkdir -p "$subdir"
  # The hook is spawned at the session cwd and reads cwd off stdin; a process
  # spawned somewhere else must resolve the same store.
  elsewhere="$BATS_RUN_TMPDIR/elsewhere"
  mkdir -p "$elsewhere"
  task_payload "$subdir" > "$BATS_RUN_TMPDIR/payload"
  run -0 bash -c "cd '$elsewhere' && bash '$HOOK' < '$BATS_RUN_TMPDIR/payload'"
  task=$(jq -r '.hook_specific_output.tool_input.task' <<<"$output")
  [[ "$task" == "gitlore: the memory store is at $TMP_REPO/memory;"* ]]
}

@test "env: a CLAUDE_PROJECT_DIR naming another repo does not redirect the gate" {
  other="$BATS_RUN_TMPDIR/other"
  mkdir -p "$other"
  git -C "$other" init -q
  task_payload "$TMP_REPO" > "$BATS_RUN_TMPDIR/payload"
  run -0 env CLAUDE_PROJECT_DIR="$other" bash "$HOOK" < "$BATS_RUN_TMPDIR/payload"
  task=$(jq -r '.hook_specific_output.tool_input.task' <<<"$output")
  [[ "$task" == "gitlore: the memory store is at $TMP_REPO/memory;"* ]]
}
