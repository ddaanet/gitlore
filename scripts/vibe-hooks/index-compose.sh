#!/usr/bin/env bash
# Vibe foreign post_tool hook, wired by scripts/vibe/install.sh with
# match = "re:^(edit|write_file|bash)$": Claude Code's index-compose.sh
# running on the Vibe payload (D94).
#
# Same shape as the index-sync-post wrapper: Vibe has no batch event, so the
# composition fires per watched tool call against the pre-hook's stamp, whose
# consume-key absorbs the extra firings; agent_id is absent and the CC read
# falls back to the main-thread key; the emitted hookSpecificOutput is
# translated to Vibe's snake_case on the way out. Gitlore Index composition
# still happens only where the edit happens (D74) — observed per call instead
# of per batch.
set -euo pipefail

here=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck disable=SC1091
source "$here/_shim.sh"

payload=$(cat)

unset CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR
ROOT=$(_vibe_install_root "$here")
CLAUDE_PLUGIN_ROOT=$ROOT
export CLAUDE_PLUGIN_ROOT

report=""
rc=0
report=$("$ROOT/scripts/cc-hooks/index-compose.sh" <<<"$payload") || rc=$?
if [ -n "$report" ]; then
  printf '%s\n' "$report" | _vibe_translate_output
fi
exit "$rc"
