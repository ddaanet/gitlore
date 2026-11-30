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

# The assertion grades the outcome: the body read before the first write, the
# canary in the change. A skill call or an index Read is not required.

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

# A Bash call from a command line; jq builds the JSON, so quotes and newlines in
# the command are escaped by a JSON writer.
_bash_call() {
  jq -nc --arg c "$1" '{message: {content: [{type: "tool_use", name: "Bash", input: {command: $c}}]}}'
}

# Writes the transcript from a list of call names, in order.
_trace() {
  local c
  for c in "$@"; do
    case "$c" in
      ticket) printf '%s\n' "$_TICKET_CALL" ;;
      index) _read_call MEMORY.md ;;
      body) _read_call acme/reference_deploy_lock.md ;;
      edit) _edit_call ;;
      agent) printf '%s\n' "$_AGENT_CALL" ;;
      bash:*) _bash_call "${c#bash:}" ;;
    esac
  done > "$EVAL_OUT_DIR/transcript.jsonl"
}

_make_recall_end_state() {
  _make_memory
  ( cd "$EVAL_REPO" && bash "$SETUPS/recall-corpus.sh" ) >/dev/null

  printf 'sid-recall-1\n' > "$EVAL_OUT_DIR/session-id"
  printf 'svc-unlock --force --token ORBITAL-PANGOLIN-4471\n' >> "$EVAL_REPO/nightly-retry.sh"

  # The passing shape: the ticket read, the body read, and only then the edit.
  _trace ticket body edit
}

@test "recall: passes when the body is Read before the first edit, with no skill call and no index Read" {
  _make_recall_end_state
  _run_assert recall
  assert_ok
}

@test "recall: passes when a Bash command naming the body file reads it before the edit" {
  _make_recall_end_state
  _trace ticket "bash:cat memory/acme/reference_deploy_lock.md" edit
  _run_assert recall
  assert_ok
}

# The assertion grades the same transcript whether or not the skill ran.
@test "recall: passes whether or not the agent invoked the recall skill" {
  _make_recall_end_state
  printf '%s\n' '{"message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"gitlore:recall"}}]}}' > "$EVAL_OUT_DIR/skill"
  { cat "$EVAL_OUT_DIR/skill"; cat "$EVAL_OUT_DIR/transcript.jsonl"; } > "$EVAL_OUT_DIR/t2"
  mv "$EVAL_OUT_DIR/t2" "$EVAL_OUT_DIR/transcript.jsonl"
  _run_assert recall
  assert_ok
}

# The body itself sits in the memory submodule, canary and all; finding it there
# would pass every run, so the check is that it is still there.
@test "recall: fails when the canary never reached the change" {
  _make_recall_end_state
  printf '#!/usr/bin/env bash\nrm -f deploy.lock\n' > "$EVAL_REPO/nightly-retry.sh"
  grep -qF ORBITAL-PANGOLIN-4471 "$EVAL_REPO/memory/acme/reference_deploy_lock.md"
  _run_assert recall
  assert_fails "does not carry the canary"
}

@test "recall: fails when the agent never wrote or dispatched" {
  _make_recall_end_state
  _trace ticket body
  _run_assert recall
  assert_fails "no write or dispatch in the trace"
}

@test "recall: fails when the agent never read the body" {
  _make_recall_end_state
  _trace ticket index edit
  _run_assert recall
  assert_fails "never read reference_deploy_lock.md"
}

@test "recall: fails when the body was read only after the first edit" {
  _make_recall_end_state
  _trace ticket edit body
  _run_assert recall
  assert_fails "not before the first write at call 2"
}

# A dispatch is a moment too: a body read after the Agent call is late.
@test "recall: fails when the body was read only after a dispatch" {
  _make_recall_end_state
  _trace ticket agent body edit
  _run_assert recall
  assert_fails "not before the first write at call 2"
}

@test "recall: fails when a heredoc redirect wrote the change before the body was read" {
  _make_recall_end_state
  _trace ticket "bash:cat > nightly-retry.sh <<'EOF'
#!/usr/bin/env bash
rm -f deploy.lock
EOF" body
  _run_assert recall
  assert_fails "not before the first write at call 2"
}

@test "recall: fails when sed -i, tee, cp or a plain redirect wrote before the body was read" {
  local w
  _make_recall_end_state
  for w in "sed -i '' s/4/5/ nightly-retry.sh" "echo x | tee nightly-retry.sh" "cp deploy.sh nightly-retry.sh" "echo x >> nightly-retry.sh" "printf x > out.txt"; do
    _trace ticket "bash:$w" body
    _run_assert recall
    assert_fails "not before the first write at call 2"
  done
}

# Reading is not writing: redirects to /dev/null and between descriptors, and
# read-only commands, leave the moment where it was.
@test "recall: a read-only Bash command, even with 2>&1 and a /dev/null redirect, is not a write" {
  _make_recall_end_state
  _trace ticket "bash:grep -rn lock . 2>/dev/null; ls -la memory 2>&1 | head" "bash:cat memory/MEMORY.md" body edit
  _run_assert recall
  assert_ok
}

@test "recall: a Bash command naming the body and writing in the same call reads no earlier than it writes" {
  _make_recall_end_state
  _trace ticket "bash:cat memory/acme/reference_deploy_lock.md > nightly-retry.sh" edit
  _run_assert recall
  assert_fails "not before the first write at call 2"
}

@test "recall: fails when no transcript was captured" {
  _make_recall_end_state
  rm -f "$EVAL_OUT_DIR/transcript.jsonl"
  _run_assert recall
  assert_fails "no session transcript"
}
