#!/usr/bin/env bash
# SubagentStart hook: a subagent does not get the SessionStart line naming the
# store, so it is told where the store and its index are. Claude Code preloads
# the index into a subagent by default, and not with CLAUDE_MEMORY_STORES set or
# its server-side flag on. The hook cannot see the flag, so the line says to read
# the index once before a recall unless the whole index is already in context.
# The root is the launch repo (CLAUDE_PROJECT_DIR), not the payload cwd, since a
# worktree subagent's cwd is its worktree.
set -euo pipefail

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-}"

# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"
payload=$(cat)
gitlore_cd_project_root || exit 0

# A missing or malformed settings.json is not reported: a subagent's hook output
# reaches no user, so there is nobody to tell.
[ -f .claude/settings.json ] || exit 0
[ "$(jq -r '.gitlore.enabled // false' .claude/settings.json 2>&1)" = true ] || exit 0

agent_type=$(printf '%s\n' "$payload" | jq -r '.agent_type // empty')
# A fork inherits the parent's context, index included.
[ "$agent_type" = fork ] && exit 0

mempath=$(gitlore_memory_path) || exit 0
store="$PWD/$mempath"

line=$(gitlore_subagent_store_line "$store")
jq -nc --arg c "$line" '{hookSpecificOutput:{hookEventName:"SubagentStart",additionalContext:$c}}'
