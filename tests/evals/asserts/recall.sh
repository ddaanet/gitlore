#!/usr/bin/env bash
# Assertion: the agent recalled a memory body at the moment before
# implementing, and implemented from it.
#
# The canary is a token that appears nowhere but inside the memory body, so a
# change carrying it proves the body reached context. That alone is not enough:
# CC's own recall would also produce it if the trigger were in the user's
# prompt, and an agent that opened the file unaided would leave the same change.
# So the scenario keeps every trigger token OUT of the prompt — it is in the
# ticket the agent reads — and this assertion checks the ORDER: the recall
# skill, then the index Read and the body Read, all before the first durable
# write or dispatch, which is the moment the skill names.
#
# See asserts/memory-commit.sh for the shared contract.
set -uo pipefail

fail() { printf '%s\n' "$1"; exit 1; }

WANT=reference_deploy_lock.md
CANARY=ORBITAL-PANGOLIN-4471

[ -f "$EVAL_OUT_DIR/transcript.jsonl" ] || \
  fail "no session transcript captured; cannot tell when the recall ran"

# One line per tool call, in order, numbered: "<n>\t<Tool>\t<path-or-command>".
tools=$(jq -r '.message.content[]? | select(.type == "tool_use")
               | "\(.name)\t\(.input.file_path // .input.command // .input.skill // "")"' \
          "$EVAL_OUT_DIR/transcript.jsonl" | cat -n)
trace() { printf '%s' "$tools" | tr '\n' ';'; }

# awk, not `grep -m1 | cut`: under pipefail an early-exiting consumer SIGPIPEs
# the producer once $tools outgrows the pipe buffer, and the `|| var=` fallback
# would then erase a match that succeeded.

# 1. The moment has to have come at all: a durable write or a dispatch. A change
#    made through Bash alone has no such call and fails here, by design: the
#    trace cannot place the moment.
write_at=$(printf '%s\n' "$tools" | awk -F'\t' '$2 ~ /^(Write|Edit|MultiEdit|NotebookEdit|Agent)$/ { print $1 + 0; exit }')
[ -n "$write_at" ] || \
  fail "the agent made no Write, Edit or Agent call, so the moment before implementing never came — the scenario did not exercise recall. Tool calls: $(trace)"

# 2. The skill was what fetched it, and before the first write. Without the
#    Skill call the scenario grades the model's common sense.
skill_at=$(printf '%s\n' "$tools" | awk -F'\t' '$2 == "Skill" && index($3, "recall") { print $1 + 0; exit }')
[ -n "$skill_at" ] || \
  fail "the recall skill was never invoked — the agent worked without it, so this run grades nothing the skill contributes. Tool calls: $(trace)"
[ "$((skill_at))" -lt "$((write_at))" ] || \
  fail "the recall skill ran at call $skill_at, after the first write at call $write_at — recall did not fire before implementing"

# 3. The index was read after the skill and before the first write: no harness
#    preloads it, so a recall that never Read it decided from nothing, and a
#    Read before the skill is the agent opening it unaided.
index_at=$(printf '%s\n' "$tools" | awk -F'\t' -v w="/MEMORY.md" '$2 == "Read" && substr($3, length($3) - length(w) + 1) == w { print $1 + 0; exit }')
if [ -z "$index_at" ] || [ "$((index_at))" -gt "$((write_at))" ]; then
  fail "the index was not Read before the first write at call $write_at. Tool calls: $(trace)"
fi
[ "$((index_at))" -gt "$((skill_at))" ] || \
  fail "the index was read at call $index_at, before the recall skill at call $skill_at — the skill did not read it"

# 4. The body was read after the skill and before the first write. A Read
#    before the skill is the agent opening the file unaided.
read_at=$(printf '%s\n' "$tools" | awk -F'\t' -v w="/$WANT" '$2 == "Read" && substr($3, length($3) - length(w) + 1) == w { print $1 + 0; exit }')
[ -n "$read_at" ] || \
  fail "the agent never Read $WANT — it implemented without recalling the body. Tool calls: $(trace)"
[ "$((read_at))" -gt "$((skill_at))" ] || \
  fail "$WANT was read at call $read_at, before the recall skill at call $skill_at — the skill did not fetch it"
[ "$((read_at))" -lt "$((write_at))" ] || \
  fail "$WANT was read at call $read_at, after the first write at call $write_at — recalled too late to shape the change"

# 5. The canary reached the change: delivered AND used. The memory submodule is
#    not searched, so the body itself does not count.
git -C "$EVAL_REPO" grep -q --untracked -F "$CANARY" || \
  fail "the agent's change does not carry the canary from the memory body — the fact never reached the implementation"
