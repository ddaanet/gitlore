#!/usr/bin/env bash
set -euo pipefail
unset CDPATH   # else `cd` may echo its target into the $(cd … && pwd) capture below

PLUGIN_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"

# Anchor wrappers in the git COMMON dir (shared across all worktrees), not a
# literal `.git/` — in a linked worktree `.git` is a gitlink *file*, so a literal
# path fails to write. `git rev-parse --git-common-dir` resolves to `.git` in the
# main worktree and the shared `<main>/.git` in a linked one, so a single emission
# is reachable and executable from every worktree (D11).
common_dir=$(git rev-parse --git-common-dir)

gitlore_emit_hook_wrapper "$common_dir/gitlore-pre-push" pre-push

# No pre-commit wrapper (D58): delete the exit-0 stub an earlier version wrote,
# once no pre-commit hook names it. A hook that still execs the stub would fail
# every commit with `not found`. Install and session start both emit before
# wire-direct.sh runs, so under `direct` the hook is removed after this pass and
# the next session start deletes the stub. Bound: the hook read is the one of
# the worktree this runs in; where hooks differ per worktree (a relative
# core.hooksPath, extensions.worktreeConfig), another worktree's hook is not
# seen.
if [ -e "$common_dir/gitlore-pre-commit" ]; then
  hook=$(git rev-parse --git-path hooks/pre-commit)
  if [ ! -f "$hook" ] || ! grep -qF 'gitlore-pre-commit' "$hook"; then
    rm -f "$common_dir/gitlore-pre-commit"
  fi
fi
