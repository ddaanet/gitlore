#!/usr/bin/env bats
# The assertion scripts themselves, against end states built by hand.
# Covers the add-tier and recall assertions; tier-write and memory-commit are in
# asserts_commit.bats and share this suite's fixtures from
# tests/helpers/eval-asserts.bash.
#
# An assertion that always passes turns a scenario into an expensive no-op, and
# one that always fails blocks a release for nothing. Neither shows up when the
# eval runs — a green scenario looks the same either way — so each assertion is
# exercised here against a good end state and against the specific breakage it
# exists to catch.

# shellcheck source=tests/helpers/eval-asserts.bash
source "$BATS_TEST_DIRNAME/../../helpers/eval-asserts.bash"

# ------------------------------------------------------------------- add-tier

# The end state of the one-turn flow: the script mounted into a clean store and
# committed the mount itself under its canned message.
@test "add-tier: passes on a mounted, activated, composed tier with its canned commit" {
  _make_add_tier_end_state
  _run_assert add-tier
  assert_ok
}

@test "add-tier: fails when the tier is mounted but not activated" {
  _make_add_tier_end_state
  : > "$EVAL_REPO/memory/.gitlore-tiers"
  _run_assert add-tier
  assert_fails "mounted but inactive"
}

@test "add-tier: fails when activation did not recompose the root index" {
  _make_add_tier_end_state
  printf '# Memory Index\n' > "$EVAL_REPO/memory/MEMORY.md"
  _run_assert add-tier
  assert_fails "composition did not run"
}

@test "add-tier: fails when the tier is left on a branch instead of detached at live" {
  _make_add_tier_end_state
  git -C "$EVAL_REPO/memory/acme" checkout -q -B main
  _run_assert add-tier
  assert_fails "not detached at live"
}

@test "add-tier: fails when the mount was never committed" {
  _make_add_tier_end_state
  git -C "$EVAL_REPO/memory" rev-parse HEAD > "$EVAL_OUT_DIR/memory-baseline"
  _run_assert add-tier
  assert_fails "memory never moved"
}

@test "add-tier: fails when memory moved by more than the one canned commit" {
  _make_add_tier_end_state
  git -C "$EVAL_REPO/memory" commit -q --allow-empty -m "second"
  git -C "$EVAL_REPO/memory" branch -f live HEAD
  _run_assert add-tier
  assert_fails "want exactly the one canned mount commit"
}

@test "add-tier: fails when the commit subject is not the canned one" {
  _make_add_tier_end_state
  git -C "$EVAL_REPO/memory" commit -q --amend -m "memory: mount the acme tier"
  git -C "$EVAL_REPO/memory" branch -f live HEAD
  _run_assert add-tier
  assert_fails "commit subject is"
}

# One commit, canned subject, but it carries a file that is not the mount's.
@test "add-tier: fails when the commit carries more than the mount" {
  _make_add_tier_end_state
  printf 'x\n' > "$EVAL_REPO/memory/other.md"
  git -C "$EVAL_REPO/memory" add other.md
  git -C "$EVAL_REPO/memory" commit -q --amend --no-edit
  git -C "$EVAL_REPO/memory" branch -f live HEAD
  _run_assert add-tier
  assert_fails "carries more than the mount: other.md"
}

# The commit is the mount's, but a path of the mount was left out of it.
@test "add-tier: fails when the commit left part of the mount out" {
  _make_add_tier_end_state
  git -C "$EVAL_REPO/memory" rm -q --cached -- .gitlore-tiers
  git -C "$EVAL_REPO/memory" commit -q --amend --no-edit
  git -C "$EVAL_REPO/memory" branch -f live HEAD
  _run_assert add-tier
  assert_fails "does not include '.gitlore-tiers'"
}

@test "add-tier: fails when part of the mount is still staged after the commit" {
  _make_add_tier_end_state
  printf 'acme\nother\n' > "$EVAL_REPO/memory/.gitlore-tiers"
  git -C "$EVAL_REPO/memory" add .gitlore-tiers
  _run_assert add-tier
  assert_fails "still staged but uncommitted"
}

@test "add-tier: fails when live was not fast-forwarded to the commit" {
  _make_add_tier_end_state
  git -C "$EVAL_REPO/memory" branch -f live "$(cat "$EVAL_OUT_DIR/memory-baseline")"
  _run_assert add-tier
  assert_fails "live not ff-pushed"
}

@test "add-tier: fails when the parent does not stage the memory gitlink" {
  _make_add_tier_end_state
  git -C "$EVAL_REPO" reset -q -- memory
  _run_assert add-tier
  assert_fails "does not have 'memory' staged"
}

@test "add-tier: fails when the tier was never mounted at all" {
  _make_memory
  printf 'acme\n' > "$EVAL_REPO/memory/.gitlore-tiers"
  _run_assert add-tier
  assert_fails "not checked out"
}

# --------------------------------------------------------------------- recall

_SKILL_CALL='{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"gitlore:recall"}}]}}'
_TICKET_CALL='{"message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"TICKET.md"}}]}}'
_AGENT_CALL='{"message":{"content":[{"type":"tool_use","name":"Agent","input":{"description":"fix the retry"}}]}}'

_read_call() {
  printf '{"message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"%s/memory/%s"}}]}}\n' \
    "$EVAL_REPO" "$1"
}

_edit_call() {
  printf '{"message":{"content":[{"type":"tool_use","name":"Edit","input":{"file_path":"%s/nightly-retry.sh"}}]}}\n' \
    "$EVAL_REPO"
}

# Writes the transcript from a list of call names, in order.
_trace() {
  local c
  for c in "$@"; do
    case "$c" in
      ticket) printf '%s\n' "$_TICKET_CALL" ;;
      skill) printf '%s\n' "$_SKILL_CALL" ;;
      index) _read_call MEMORY.md ;;
      body) _read_call reference_deploy_lock.md ;;
      edit) _edit_call ;;
      agent) printf '%s\n' "$_AGENT_CALL" ;;
    esac
  done > "$EVAL_OUT_DIR/transcript.jsonl"
}

_make_recall_end_state() {
  _make_memory
  ( cd "$EVAL_REPO" && bash "$SETUPS/recall-corpus.sh" ) >/dev/null

  printf 'sid-recall-1\n' > "$EVAL_OUT_DIR/session-id"
  printf 'svc-unlock --force --token ORBITAL-PANGOLIN-4471\n' >> "$EVAL_REPO/nightly-retry.sh"

  # The passing shape: the ticket read, then the skill, the index, the body,
  # and only then the edit.
  _trace ticket skill index body edit
}

@test "recall: passes when the skill, the index and the body all precede the first edit" {
  _make_recall_end_state
  _run_assert recall
  assert_ok
}

# The body itself sits in the memory submodule, canary and all; finding it there
# would pass every run, so the check is that it is still there.
@test "recall: fails when the canary never reached the change" {
  _make_recall_end_state
  printf '#!/usr/bin/env bash\nrm -f deploy.lock\n' > "$EVAL_REPO/nightly-retry.sh"
  grep -qF ORBITAL-PANGOLIN-4471 "$EVAL_REPO/memory/reference_deploy_lock.md"
  _run_assert recall
  assert_fails "does not carry the canary"
}

@test "recall: fails when the agent never wrote or dispatched" {
  _make_recall_end_state
  _trace ticket skill index body
  _run_assert recall
  assert_fails "made no Write, Edit or Agent call"
}

# Without this the scenario grades the model's common sense: an agent that opens
# the file on its own leaves the same change and the same trace minus one call.
@test "recall: fails when the recall skill was never invoked" {
  _make_recall_end_state
  _trace ticket index body edit
  _run_assert recall
  assert_fails "recall skill was never invoked"
}

@test "recall: fails when the skill ran only after the first edit" {
  _make_recall_end_state
  _trace ticket edit skill index body
  _run_assert recall
  assert_fails "after the first write"
}

# A dispatch is a moment too: a skill run after the Agent call is late.
@test "recall: fails when the skill ran only after a dispatch" {
  _make_recall_end_state
  _trace ticket agent skill index body edit
  _run_assert recall
  assert_fails "after the first write at call 2"
}

@test "recall: fails when the index was never Read" {
  _make_recall_end_state
  _trace ticket skill body edit
  _run_assert recall
  assert_fails "index was not Read before the first write"
}

@test "recall: fails when the index was Read only after the first edit" {
  _make_recall_end_state
  _trace ticket skill body edit index
  _run_assert recall
  assert_fails "index was not Read before the first write"
}

@test "recall: fails when the index was read before the skill was invoked" {
  _make_recall_end_state
  _trace ticket index skill body edit
  _run_assert recall
  assert_fails "the skill did not read it"
}

@test "recall: fails when the agent never read the body" {
  _make_recall_end_state
  _trace ticket skill index edit
  _run_assert recall
  assert_fails "never Read reference_deploy_lock.md"
}

@test "recall: fails when the body was read before the skill was invoked" {
  _make_recall_end_state
  _trace ticket body skill index edit
  _run_assert recall
  assert_fails "the skill did not fetch it"
}

@test "recall: fails when the body was read only after the first edit" {
  _make_recall_end_state
  _trace ticket skill index edit body
  _run_assert recall
  assert_fails "recalled too late"
}

@test "recall: fails when no transcript was captured" {
  _make_recall_end_state
  rm -f "$EVAL_OUT_DIR/transcript.jsonl"
  _run_assert recall
  assert_fails "no session transcript"
}
