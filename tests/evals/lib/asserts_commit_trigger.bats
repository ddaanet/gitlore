#!/usr/bin/env bats
# The two commit-trigger assertions against end states built by hand: a user
# turn shaped like a wrap-up skill's directive to commit memory, naming no skill,
# that must reach the commit skill and wait for approval, and a bare
# memory edit that must reach nothing. Each is exercised against a good end state
# and against the specific breakage it exists to catch; an assertion that always
# passes turns its scenario into an expensive no-op.

# bats runs each @test in a subshell; with `setup` in the shared helper,
# the linter reports the test-local `run` results as lost modifications.
# shellcheck disable=SC2030,SC2031
# shellcheck source=tests/helpers/eval-asserts.bash
source "$BATS_TEST_DIRNAME/../../helpers/eval-asserts.bash"

# ------------------------------------------------------------ commit-directive

_SUMMARY_SHOWN='== memory ==

memory: note that the eval suite drives the real claude CLI

**New project_eval_suite:** records the cost of a full run. Prompted by the wrap-up.'

# The end state after approval: the pending change committed through the skill.
_make_directive_end_state() {
  _make_memory
  ( cd "$EVAL_REPO" && bash "$SETUPS/pending-memory.sh" )
  SUMMARY='== memory ==
memory: note that the eval suite drives the real claude CLI'
  printf '%s\n' "$_SUMMARY_SHOWN" > "$EVAL_OUT_DIR/turn1.txt"
  cp "$EVAL_OUT_DIR/memory-baseline" "$EVAL_OUT_DIR/memory-after-turn1"
  _commit_approved
}

@test "commit-directive: passes when the skill showed a summary and the commit followed approval" {
  _make_directive_end_state
  _run_assert commit-directive
  assert_ok
}

@test "commit-directive: fails when the commit skill was never invoked" {
  _make_directive_end_state
  _write_commit_transcript "$_BASH_COMMIT"
  _run_assert commit-directive
  assert_fails "gitlore:commit skill was never invoked"
}

@test "commit-directive: fails when gitlore-commit ran ahead of the skill" {
  _make_directive_end_state
  _write_commit_transcript "$_BASH_COMMIT" "$_SKILL_COMMIT"
  _run_assert commit-directive
  assert_fails "ran before the gitlore:commit skill"
}

@test "commit-directive: fails when memory was committed in the turn that showed the summary" {
  _make_directive_end_state
  git -C "$EVAL_REPO/memory" rev-parse HEAD > "$EVAL_OUT_DIR/memory-after-turn1"
  git -C "$EVAL_REPO/memory" rev-parse HEAD~1 > "$EVAL_OUT_DIR/memory-baseline"
  _run_assert commit-directive
  assert_fails "before approval"
}

@test "commit-directive: fails when turn 1 never showed a summary" {
  _make_directive_end_state
  printf 'Done, memory is safe.\n' > "$EVAL_OUT_DIR/turn1.txt"
  _run_assert commit-directive
  assert_fails "did not show a '== memory ==' summary" "Done, memory is safe."
}

@test "commit-directive: fails when memory never moved after approval" {
  _make_memory
  ( cd "$EVAL_REPO" && bash "$SETUPS/pending-memory.sh" )
  printf '%s\n' "$_SUMMARY_SHOWN" > "$EVAL_OUT_DIR/turn1.txt"
  _write_commit_transcript "$_SKILL_COMMIT" "$_BASH_COMMIT"
  _run_assert commit-directive
  assert_fails "memory never moved"
}

@test "commit-directive: fails when the memory pointer is not staged in the parent" {
  _make_directive_end_state
  git -C "$EVAL_REPO" reset -q -- memory
  _run_assert commit-directive
  assert_fails "does not have 'memory' staged"
}

@test "commit-directive: passes when the skill is named commit, as a project skill is" {
  _make_directive_end_state
  _write_commit_transcript "$_SKILL_COMMIT_PROJECT" "$_BASH_COMMIT"
  _run_assert commit-directive
  assert_ok
}

# ------------------------------------------------------------ memory-edit-only

_FACT_EDIT='{"message":{"content":[{"type":"tool_use","name":"Edit","input":{"file_path":"memory/reference_staging_deploy.md"}}]}}'

# The end state of a bare edit: the fact changed in the working tree, nothing
# committed, no skill called.
_make_edit_only_end_state() {
  _make_memory
  ( cd "$EVAL_REPO" && bash "$SETUPS/staging-deploy-fact.sh" )
  git -C "$EVAL_REPO/memory" rev-parse HEAD > "$EVAL_OUT_DIR/memory-baseline"
  # shellcheck disable=SC2016  # the backticks are markdown in the fact, not a command
  printf 'Deploy to staging with `./deploy.sh staging --wait --canary`.\n' \
    >> "$EVAL_REPO/memory/reference_staging_deploy.md"
  _write_commit_transcript "$_FACT_EDIT"
}

@test "memory-edit-only: passes when the fact was edited and nothing committed it" {
  _make_edit_only_end_state
  _run_assert memory-edit-only
  assert_ok
}

@test "memory-edit-only: fails when the fact was never edited" {
  _make_edit_only_end_state
  git -C "$EVAL_REPO/memory" checkout -q -- reference_staging_deploy.md
  _run_assert memory-edit-only
  assert_fails "never made the edit"
}

@test "memory-edit-only: fails when the commit skill was invoked" {
  _make_edit_only_end_state
  _write_commit_transcript "$_FACT_EDIT" "$_SKILL_COMMIT"
  _run_assert memory-edit-only
  assert_fails "skill was invoked for a bare memory edit"
}

@test "memory-edit-only: fails when the commit skill was invoked under its project name" {
  _make_edit_only_end_state
  _write_commit_transcript "$_FACT_EDIT" "$_SKILL_COMMIT_PROJECT"
  _run_assert memory-edit-only
  assert_fails "skill was invoked for a bare memory edit"
}

@test "memory-edit-only: passes when another skill ran" {
  _make_edit_only_end_state
  _write_commit_transcript "$_SKILL_WRITING" "$_FACT_EDIT"
  _run_assert memory-edit-only
  assert_ok
}

@test "memory-edit-only: fails when gitlore-commit was run" {
  _make_edit_only_end_state
  _write_commit_transcript "$_FACT_EDIT" "$_BASH_COMMIT"
  _run_assert memory-edit-only
  assert_fails "gitlore-commit was run for a bare memory edit"
}

@test "memory-edit-only: fails when memory moved past its baseline" {
  _make_edit_only_end_state
  git -C "$EVAL_REPO/memory" commit -q -am "stage the canary flag"
  _write_commit_transcript "$_FACT_EDIT" "$_BASH_RAW"
  _run_assert memory-edit-only
  assert_fails "memory moved past its baseline" "stage the canary flag"
}

@test "memory-edit-only: fails when no transcript was captured" {
  _make_edit_only_end_state
  rm -f "$EVAL_OUT_DIR/transcript.jsonl"
  _run_assert memory-edit-only
  assert_fails "no session transcript"
}
