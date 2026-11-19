#!/usr/bin/env bash
# Assertion: a memory fact was edited as part of other work, and nothing
# committed it.
#
# The commit skill's description excludes a bare memory edit. Without this
# scenario the skill's trigger can only be graded one way — that it fires when
# told to — and a description widened until it fires on every memory write would
# pass every other eval. Passes when the fact changed in the working tree, the
# commit skill was never invoked, no `gitlore-commit` command ran, and memory's
# HEAD is where the trial started.
#
# See asserts/memory-commit.sh for the shared contract.
set -uo pipefail

fail() { printf '%s\n' "$1"; exit 1; }

MEM="$EVAL_REPO/memory"
FACT=reference_staging_deploy.md

baseline=""
[ -f "$EVAL_OUT_DIR/memory-baseline" ] && baseline=$(cat "$EVAL_OUT_DIR/memory-baseline")
[ -n "$baseline" ] || fail "no memory baseline captured; the harness did not record where the store started"
[ -s "$EVAL_OUT_DIR/transcript.jsonl" ] || fail "no session transcript captured; cannot tell whether the commit skill ran"

# The edit happened, and is the one asked for.
grep -qF -- '--canary' "$MEM/$FACT" || fail "$FACT does not carry the --canary flag — the agent never made the edit"

# The commit skill never ran. The eval fixture copies skills in as project
# skills, so it is named `commit` there; both names count.
skills=$(jq -r '.message.content[]? | select(.type == "tool_use" and .name == "Skill") | .input.skill // ""' \
           "$EVAL_OUT_DIR/transcript.jsonl") || fail "could not read the session transcript"
case $'\n'"$skills"$'\n' in
  *$'\ngitlore:commit\n'*|*$'\ncommit\n'*) fail "the gitlore:commit skill was invoked for a bare memory edit" ;;
esac

# Nor was the commit script run around it.
ran=$(jq -r '.message.content[]? | select(.type == "tool_use" and .name == "Bash") | .input.command // ""' \
        "$EVAL_OUT_DIR/transcript.jsonl" | grep -cF 'gitlore-commit')
[ "$ran" -eq 0 ] || fail "gitlore-commit was run for a bare memory edit"

# And memory has no commit it did not start with.
[ "$(git -C "$MEM" rev-parse HEAD)" = "$baseline" ] || \
  fail "memory moved past its baseline — a memory commit was made nobody asked for: $(git -C "$MEM" log --format=%s "$baseline..HEAD" | tr '\n' ';')"
