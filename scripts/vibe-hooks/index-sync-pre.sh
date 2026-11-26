#!/usr/bin/env bash
# Vibe foreign pre_tool hook, wired by scripts/vibe/install.sh with
# match = "re:^(edit|write_file|bash)$": Claude Code's index-sync-pre.sh
# running on the Vibe payload (D94).
#
# The CC script wants the PreToolUse names (Write|Edit|Bash) and reads
# .agent_id, which Vibe never sends — its `// empty` fallback then keys the
# preimage the way the CC main thread does, which is right: a Vibe session has
# no subagent ids (a dispatched child carries no hook bindings at all). The
# tool-name map is the whole payload translation; file_path arrives in
# author-facing spelling on Vibe's own edit tools, which is what the CC gate
# reads.
#
# Stdin is the Vibe pre_tool protocol (cwd, tool_name, tool_call_id,
# tool_input); stderr, the exit code and stdout pass through unchanged — the
# CC script prints at most a systemMessage line, which both platforms read.
set -euo pipefail

here=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck disable=SC1091
source "$here/_shim.sh"

payload=$(cat)
cc_tool=$(_vibe_map_tool_name "$(jq -r '.tool_name // empty' <<<"$payload")")
mapped=$(jq -c --arg t "$cc_tool" '.tool_name = $t' <<<"$payload")

unset CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR
PLUGIN_ROOT=$(_vibe_install_root "$here")
CLAUDE_PLUGIN_ROOT=$PLUGIN_ROOT
export PLUGIN_ROOT CLAUDE_PLUGIN_ROOT

exec "$PLUGIN_ROOT/scripts/cc-hooks/index-sync-pre.sh" <<<"$mapped"
