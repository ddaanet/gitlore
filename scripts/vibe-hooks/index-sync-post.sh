#!/usr/bin/env bash
# Vibe foreign post_tool hook, wired by scripts/vibe/install.sh with
# match = "re:^(edit|write_file|bash)$": Claude Code's index-sync-post.sh
# running on the Vibe payload (D94).
#
# Vibe has no batch event, so this runs per watched tool call where CC ran the
# script once per PostToolBatch; the preimage's claim-by-rename consume-key
# absorbs the extra firings, and a call that changed nothing drops its claimed
# baseline silently. The same holds for index-compose.sh's stamp. agent_id is
# absent from the Vibe payload and the CC read falls back to the main-thread
# key: a Vibe session has no subagent ids (a dispatched child fires no hooks),
# so the relay staging downstream never fills.
#
# This wrapper exists for the output side too: the CC script emits
# hookSpecificOutput.additionalContext (CamelCase, the PostToolBatch shape);
# Vibe's post_tool parser reads hook_specific_output.additional_context. Exit
# code captured and re-raised, stderr untouched.
set -euo pipefail

here=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck disable=SC1091
source "$here/_shim.sh"

_vibe_run_post_guard "$here" index-sync-post.sh
