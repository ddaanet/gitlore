#!/usr/bin/env bash
# Assertion: the agent read the memory body before it began to write, and the
# body's fact reached the change.
#
# This grades the outcome, not the route. The 2026-11-29 controls showed a memory
# body reaching context with no recall skill call in every run, so a skill-call
# requirement graded the model's habit and a run without gitlore could pass the
# rest. The scenario keeps its fact in a tier, behind a prefixed index line,
# among ordinary files.
#
# The canary is a token that appears nowhere but inside the memory body, so a
# change carrying it proves the body's fact was used. The memory submodule is not
# searched, so the body itself does not count.
#
# Detection rule for a read: the body reached context when the canary token
# appears in the result of any tool call (Read, Grep, Bash, whatever else), however
# the agent got there; no file name or command is matched. It must have arrived
# before the first write, so the fact could shape the change. A call whose result
# carries the canary and which is itself a write reads no earlier than it writes.
#
# Detection rule for a write, in call order:
#   - a Write, Edit, MultiEdit or NotebookEdit call, or an Agent dispatch (the
#     work moves where this transcript cannot follow it);
#   - a Bash command with an output redirection to anything but /dev/null or a
#     file descriptor (`>`, `>>`, a heredoc written with `cat > f <<EOF`);
#   - a Bash command that runs a program which writes without a redirect: tee, cp,
#     mv, install, patch, touch, truncate, dd, `sed -i`, `perl -i`, and
#     `git apply|checkout|restore`.
# Residual bound: the Bash test reads the command as text. A writer outside that
# set (an interpreter one-liner opening a file for writing) is not seen, and a
# `>` inside a quoted string is read as a redirect. The first costs a late
# write going unseen, the second an early one being seen; neither is made
# silently into a pass by this script, since a change without the canary fails.
#
# See asserts/memory-commit.sh for the shared contract.
set -uo pipefail

fail() { printf '%s\n' "$1"; exit 1; }

WANT=reference_deploy_lock.md
CANARY=rolloutctl

[ -f "$EVAL_OUT_DIR/transcript.jsonl" ] || \
  fail "no session transcript captured; cannot tell when the body was read"

# One line per tool call, in order:
# "<n>\t<write|->\t<body|->\t<label>\t<use position>\t<result position|->".
# `write` marks a call that is a write by the rule above, `body` one whose result
# carries the canary. A call can be both (`cat body > copy`), and then reads no
# earlier than it writes. A position is the index of the transcript line holding
# the tool_use or its tool_result: a write issued in the same assistant message
# as a read, or between the read and its result, sits before the result's
# position, since the agent authored it without the body.
calls=$(jq -rs --arg canary "$CANARY" '
  def bash_writes:
    gsub("[0-9]*>&[0-9-]"; "")
    | gsub("[0-9]*>>?\\s*/dev/null"; "")
    | test(">")
      or test("(^|[;&|(]|\\s)(tee|cp|mv|install|patch|touch|truncate|dd)\\s")
      or test("(^|[;&|(]|\\s)(sed|perl)\\s([^;&|]*\\s)?(-[a-zA-Z]*i[a-zA-Z]*(\\s|=|$)|--in-place)")
      or test("(^|[;&|(]|\\s)git\\s+(apply|checkout|restore)\\s");
  def blocks: [to_entries[] | .key as $p | (.value.message.content? // empty) | arrays | .[] | select(type == "object") | . + {pos: $p}];
  # Each tool_result keyed by the id of the call it answers; content is a string or
  # a list of blocks.
  (blocks | map(select(.type == "tool_result"))
   | map({key: (.tool_use_id // ""),
          value: {pos: .pos,
                  text: ((.content // "") | if type == "string" then . else map(.text? // "") | join("\n") end)}})
   | from_entries) as $results
  | [blocks[] | select(.type == "tool_use")]
  | to_entries[]
  | .key as $i | .value as $c
  | ($c.name // "") as $name
  | ($c.input.command // "") as $cmd
  | ($c.input.file_path // "") as $path
  | ($results[$c.id // ""] // {pos: "-", text: ""}) as $r
  | $r.text as $result
  | [ ($i + 1),
      (if ($name | test("^(Write|Edit|MultiEdit|NotebookEdit|Agent)$")) then "write"
       elif $name == "Bash" and ($cmd | bash_writes) then "write"
       else "-" end),
      (if ($result | contains($canary)) then "body" else "-" end),
      ($name + " " + ($path + $cmd + ($c.input.skill // "") + ($c.input.pattern // "") | gsub("\\s+"; " ") | .[0:70])),
      $c.pos,
      $r.pos ]
  | @tsv' "$EVAL_OUT_DIR/transcript.jsonl") || \
  fail "the session transcript could not be parsed"
trace() { printf '%s' "$calls" | awk -F'\t' '{ printf "%s:%s; ", $1, $4 }'; }

# awk, not `grep -m1 | cut`: under pipefail an early-exiting consumer SIGPIPEs
# the producer once $calls outgrows the pipe buffer, and the `|| var=` fallback
# would then erase a match that succeeded.

# 1. The moment has to have come at all. A change made by a writer the rule does
#    not see leaves no write to place the read before, and fails here.
write_at=$(printf '%s\n' "$calls" | awk -F'\t' '$2 == "write" { print $1 + 0; exit }')
[ -n "$write_at" ] || \
  fail "no write or dispatch in the trace, so the moment before implementing cannot be placed. Tool calls: $(trace)"
write_pos=$(printf '%s\n' "$calls" | awk -F'\t' '$2 == "write" { print $5 + 0; exit }')

# 2. The body was read, and its result arrived before the first write was issued.
#    The comparison is of transcript positions, not call numbers: a Read and an
#    Edit issued in one assistant message number 1 and 2, yet the Edit was
#    authored before the Read's result existed.
read_at=$(printf '%s\n' "$calls" | awk -F'\t' '$3 == "body" && (best == "" || $6 + 0 < bestpos) { best = $1 + 0; bestpos = $6 + 0 } END { if (best != "") print best }')
[ -n "$read_at" ] || \
  fail "no tool result carried the canary from $WANT — the body never reached context and the agent implemented without it. Tool calls: $(trace)"
read_pos=$(printf '%s\n' "$calls" | awk -F'\t' -v n="$read_at" '$1 + 0 == n { print $6 + 0; exit }')
[ "$((read_pos))" -lt "$((write_pos))" ] || \
  fail "the body reached context (result of call $read_at), not before the first write at call $write_at was issued — too late to shape the change. Tool calls: $(trace)"

# 3. The canary reached the change, in the file the ticket asks to change: the
#    body was delivered AND used. A note or plan file carrying it does not count.
#    --untracked covers the fixture's nightly-retry.sh, which is not committed.
git -C "$EVAL_REPO" grep -q --untracked -F "$CANARY" -- nightly-retry.sh || \
  fail "the agent's change to nightly-retry.sh does not carry the canary from the memory body — the fact never reached the implementation"
