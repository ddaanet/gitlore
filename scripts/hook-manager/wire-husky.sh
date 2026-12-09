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
# wrapper, so a user body that already execs is refused (D25), not appended to.
# Common-dir anchor (D11): resolves from every worktree, incl. linked ones.
if [ ! -f "$f" ]; then
  # A stub gitlore creates whole: no user body to drain stdin, so no block.
  { printf '#!/usr/bin/env sh\n# gitlore: managed\n'; printf '%s\n' "$GITLORE_PRE_PUSH_EXEC"; } > "$f"
  chmod +x "$f"
elif ! grep -q '# gitlore: managed' "$f"; then
  # Same refusal as wire-direct (D25): an appended line after an `exec` is dead.
  if gitlore_hook_execs "$f"; then
    gitlore_hook_refuse_exec "$f"
    exit 1
  fi
  # A user's hook: the stdin block keeps git's ref lines for the gitlore line.
  gitlore_hook_append_pre_push "$f"
fi

mkdir -p .claude
printf 'npm install\n' > .claude/gitlore-hook-setup
