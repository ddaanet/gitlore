#!/usr/bin/env bash
# SubagentStart hook: a subagent gets neither the session's memory index nor the
# SessionStart line naming the store, so it is told where the store is and that
# its index must be read before a recall. The root is the launch repo
# (CLAUDE_PROJECT_DIR), not the payload cwd, since a worktree subagent's cwd is
# its worktree.
set -euo pipefail

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-}"

# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"
payload=$(cat)
gitlore_cd_project_root || exit 0

agent_type=$(printf '%s\n' "$payload" | jq -r '.agent_type // empty')
# A fork inherits the parent's context, index included.
[ "$agent_type" = fork ] && exit 0

# A malformed settings.json is not reported: a subagent's hook output reaches no
# user, so there is nobody to tell.
[ -f .claude/settings.json ] || exit 0
if ! enabled=$(jq -r '.gitlore.enabled // false' .claude/settings.json 2>&1); then
  exit 0
fi
[ "$enabled" = "true" ] || exit 0

gitlore_has_submodule || exit 0
mempath=$(gitlore_memory_path)
store="$PWD/$mempath"

line="gitlore: the memory store is at $store; its index, $store/MEMORY.md, is not loaded in this agent: read it once before a recall. Skills and commands that open the store or run a command on it use this path."
jq -nc --arg c "$line" '{hookSpecificOutput:{hookEventName:"SubagentStart",additionalContext:$c}}'
