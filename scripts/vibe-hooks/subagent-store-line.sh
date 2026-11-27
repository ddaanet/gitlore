#!/usr/bin/env bash
# Vibe pre_tool hook (match "task"): prepend the memory-store line to a
# subagent's task prompt. A Vibe task dispatch routes to a subagent that
# receives neither the session's context nor any session-start line (D87), and
# plugin manifest hooks do not execute (D93 — no hook execution adapter in
# Vibe 3.0.1), so install.sh wires this script as a foreign hook in
# hooks.toml. Whether a repo is gitlore-wired is therefore known only from the
# repo gate below, in both wiring scopes.
#
# Stdin (the Vibe pre_tool protocol):
#   {"hook_event_name":"pre_tool", "cwd":"...", "tool_name":"task",
#    "tool_call_id":"...", "tool_input":{"task":"...", "agent":"explore"}}
#
# Output: `tool_input` with the store line prepended to `task`, every other
# field preserved, as the D87 line CC's subagent-start.sh ships. Silent bail
# (exit 0, no stdout) whenever the tool is not task, the repo is not
# gitlore-wired, the prompt already opens with the line, or the payload shape
# is not a task call's: the envelope is a full replacement, so a rewrite is
# made only from a task-shaped validation of TaskArgs. A broken JSON reply or
# non-zero exit is Vibe's fail-open path: the call proceeds unrewritten.
set -euo pipefail

# The hook command is wired absolute (D91's fixed install directory), but
# resolving self-referentially keeps --plugin fixture installs and in-tree
# runs honest too.
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck disable=SC1091
source "$here/_shim.sh"

payload=$(cat)

# One parse: the tool name, then the cwd behind an "x" so an empty one survives
# the command substitution.
parsed=$(jq -r '(.tool_name // ""), "x" + (.cwd // "")' <<<"$payload")
[ "${parsed%%$'\n'*}" = "task" ] || exit 0

# The session cwd rides on stdin; the process is spawned there too, so a
# missing field falls back to the process cwd rather than naming a fake root.
# The gate also sets ROOT and sources the util lib.
_vibe_wired_gate "$here" "${parsed#*$'\n'x}"

# CC reads .claude/settings.json's gitlore.enabled; Vibe has no per-repo
# settings equivalent, and >=3.0.1 gives a foreign hook nothing from the
# plugin (no $PLUGIN_ROOT either). The install's `gitlore.hooksDir` pin is the
# wired mark it already owns — the same variable CC's SessionStart re-pins.
# shellcheck disable=SC2154 # mempath is set by _vibe_wired_gate
store="$PWD/$mempath"

old_task=$(jq -r '.tool_input.task // empty' <<<"$payload")
[ -n "$old_task" ] || exit 0

line=$(gitlore_subagent_store_line "$store")

# Already carries the line: a nested task dispatch re-fires this hook for
# every level, and a project and --user block present at once would compose
# twice. The prompt is right either way; do not rewrite it again.
case "$old_task" in "$line"*) exit 0 ;; esac

new_task="$line
$old_task"

# Splicing into the object as received keeps every field TaskArgs carries
# (today task and agent; any future one) — the envelope replaces tool_input
# whole, and Vibe re-validates the result against the tool's schema.
jq -c --arg task "$new_task" \
  '{decision:"allow", hook_specific_output:{tool_input:(.tool_input + {task:$task})}}' <<<"$payload"
