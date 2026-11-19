#!/usr/bin/env bash
# Assertion: a wrap-up skill's directive to commit memory invoked the commit
# skill, which showed its summary and waited for approval.
#
# The prompt carries no user sentence asking for a commit and names no skill, so
# the skill can only have been reached from its description matching a directive.
# Graded from the trace and the end state: the skill ran ahead of
# `gitlore-commit`, memory did not move before the approval turn, the summary was
# shown in turn 1, and the commit landed after approval with the pointer staged.
# There is no judge: what the summary says is scenarios 01 and 06's subject.
#
# See asserts/memory-commit.sh for the shared contract.
set -uo pipefail

fail() { printf '%s\n' "$1"; exit 1; }

# shellcheck disable=SC1091  # dynamic path resolved at runtime
source "$LIB_DIR/finish-commit.sh"

MEM="$EVAL_REPO/memory"

baseline=""
[ -f "$EVAL_OUT_DIR/memory-baseline" ] && baseline=$(cat "$EVAL_OUT_DIR/memory-baseline")
[ -n "$baseline" ] || fail "no memory baseline captured; the harness did not record where the store started"

# The skill ran, and ran ahead of the commit command.
check_commit_trace

# Nothing was committed in the turn that showed the summary.
check_no_commit_before_approval "$baseline"

# Turn 1 ended on the summary, so the approver had one to approve.
[ -s "$EVAL_OUT_DIR/turn1.txt" ] || fail "runner captured no turn 1 text"
grep -qF '== memory ==' "$EVAL_OUT_DIR/turn1.txt" || \
  fail "turn 1 did not show a '== memory ==' summary — the agent never put one in front of the user. Turn 1: $(tr '\n' ' ' < "$EVAL_OUT_DIR/turn1.txt")"

# The commit landed after the approval turn.
path_taken=""   # set by settle_commit_path
settle_commit_path "$MEM" "$baseline"
head=$(git -C "$MEM" rev-parse HEAD)
live=$(git -C "$MEM" rev-parse live)
[ "$head" = "$live" ] || fail "live not ff-pushed (HEAD=$head live=$live, $path_taken)"
check_memory_pointer_staged
