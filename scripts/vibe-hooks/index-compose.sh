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

_vibe_run_post_guard "$here" index-compose.sh
