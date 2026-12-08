#!/usr/bin/env bash
set -euo pipefail
unset CDPATH   # else `cd` may echo its target into the $(cd … && pwd) capture below

PLUGIN_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
# shellcheck source=scripts/lib/hook-append.sh
source "$PLUGIN_ROOT/scripts/lib/hook-append.sh"

[ -d .husky ] || { echo "wire-husky: no .husky directory" >&2; exit 1; }

# pre-commit is not wired (D58): a memory commit is the agent's own act.
f=".husky/pre-push"
# NOTE: the exec line replaces the husky shell process with the gitlore
# wrapper. Any husky steps written after this block will never execute.
# Husky itself calls this hook last, so that is fine for standard setups —
# but users with additional steps after the gitlore block should be aware.
# Common-dir anchor (D11): resolves from every worktree, incl. linked ones.
if [ ! -f "$f" ]; then
  # A stub gitlore creates whole: no user body to drain stdin, so no block.
  { printf '#!/usr/bin/env sh\n# gitlore: managed\n'; printf '%s\n' "$GITLORE_PRE_PUSH_EXEC"; } > "$f"
  chmod +x "$f"
elif ! grep -q '# gitlore: managed' "$f"; then
  # A user's hook: the stdin block keeps git's ref lines for the gitlore line.
  gitlore_hook_append_pre_push "$f"
fi

mkdir -p .claude
printf 'npm install\n' > .claude/gitlore-hook-setup
