#!/usr/bin/env bash
set -euo pipefail
unset CDPATH   # else `cd` may echo its target into the $(cd … && pwd) captures below

# The invocation as typed, every argument shell-quoted, for the sandbox re-run line.
rerun_args=$(printf ' %q' "$@")

remote_mode="${2:-auto}"
remote_url="${3:-}"

# Self-locate: the tree this script ships in, never a CLAUDE_PLUGIN_ROOT that may
# name another (it is injected for hooks, not for Bash commands, and a session
# that froze at an older root keeps the older value). Export it so the child
# install scripts, global-shim.sh among them, inherit this tree.
PLUGIN_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"

# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"

# A memory url the person supplies is refused when it holds a secret, before
# anything is installed: create-remote.sh wires it as origin, where git prints it
# as given. The url gh resolves in auto mode never carries one.
if [ "$remote_mode" = url ] && gitlore_url_has_credential "$remote_url"; then
  echo "gitlore: $(gitlore_credential_url_refusal "$remote_url" "nothing was installed")" >&2
  exit 1
fi

# Must be at repo root. `pwd -P`, not `$PWD`: git reports the toplevel with its
# symlinks resolved, and a caller standing at the root through a symlinked path
# — macOS `$TMPDIR` is one, and a symlinked home or checkout is another — would
# otherwise be told to go to the directory it is already in.
toplevel=$(git rev-parse --show-toplevel)
[ "$(pwd -P)" = "$toplevel" ] || { echo "Run /gitlore:install from the repo root ($toplevel)." >&2; exit 1; }

# Must be the main worktree. In a linked worktree the memory submodule is
# usually unchecked-out, and every `git -C memory` op below would silently walk
# up to the parent repo — staging the parent's HEAD as the memory gitlink and
# creating branches in the parent. A linked worktree's per-worktree git dir
# differs from the common git dir; the main worktree's matches.
gitlore_require_main_worktree /gitlore:install || exit

# The recorded path is the store's: a second one initialised elsewhere would
# copy its git directory over the first one's module directory.
recorded=$(gitlore_memory_path || true)
mempath="${1:-${recorded:-memory}}"
if [ -n "$recorded" ] && [ "$mempath" != "$recorded" ]; then
  shift
  set -- "$recorded" "$@"
  echo "gitlore: nothing was installed: .gitmodules records the memory store at '$recorded', not '$mempath'. Run instead: bash $(printf '%q' "${BASH_SOURCE[0]}")$(printf ' %q' "$@")" >&2
  exit 2
fi

# Lefthook and overcommit wiring merge their YAML config through python3 and
# PyYAML 5.1 or later (D102). Checked before the first write, so a missing or
# too-old PyYAML leaves no half-installed repo behind. A config already carrying
# the marker is not merged again (the wire scripts' own check), so a re-run
# needs no PyYAML.
manager=$(bash "$PLUGIN_ROOT/scripts/hook-manager/detect.sh")
case "$manager" in
  lefthook)   config=lefthook.yml; [ -f "$config" ] || config=.lefthook.yml ;;
  overcommit) config=.overcommit.yml ;;
  *)          config= ;;
esac
if [ -n "$config" ] && ! grep -q '# gitlore: managed' "$config"; then
  # Redirect kept: this is a feature probe — the ImportError, or the TypeError
  # of a PyYAML before 5.1 that has no sort_keys, IS the answer.
  if ! python3 -c 'import yaml; yaml.dump({}, sort_keys=False)' 2>/dev/null; then
    echo "gitlore: nothing was installed: $manager wiring merges its YAML config with python3 and PyYAML 5.1 or later, and python3 has no such PyYAML. Install PyYAML for the python3 on PATH (python3 -m pip install pyyaml, or brew install pyyaml), then re-run /gitlore:install." >&2
    exit 1
  fi
fi

# Sandbox probe: the install writes .gitmodules at the repo root and absorbs the
# submodule gitdir under the git common dir, then pushes a remote. Under the
# Claude Code command sandbox these writes fail with a raw "Permission denied"
# mid-run, leaving partial state. Detect it up front and fail with the exact
# command to re-run sandbox-disabled.
common_dir_abs=$(cd "$(git rev-parse --git-common-dir)" && pwd)
for probe_dir in "$toplevel" "$common_dir_abs"; do
  if ! gitlore_probe_writable "$probe_dir"; then
    {
      echo "gitlore: cannot write to '$probe_dir' — the command sandbox is blocking install."
      echo "gitlore: re-run with the sandbox disabled:"
      echo "  bash $(printf '%q' "${BASH_SOURCE[0]}")$rerun_args"
    } >&2
    exit 3
  fi
done

bash "$PLUGIN_ROOT/scripts/install/preflight.sh"

# Refuse non-empty existing path that isn't already our submodule.
if [ -z "$recorded" ] && [ -e "$mempath" ]; then
  # Partial prior install: module store absorbed + gitfile in place, but .gitmodules not yet written.
  # init-submodule.sh repairs .gitmodules; fall through rather than refusing.
  _common_dir=$(git rev-parse --git-common-dir)
  if [ -d "$_common_dir/modules/gitlore-memory" ] && [ -f "$mempath/.git" ]; then
    echo "gitlore: partial prior install detected at '$mempath' — resuming." >&2
  # `find -print -quit` rather than `ls -A`: parsing ls is unsafe for names with
  # whitespace or newlines, and its stderr was suppressed, so an unreadable
  # directory read as "empty" and the install proceeded into it. This surfaces
  # that error and stops at the first entry found.
  elif [ -n "$(find "$mempath" -mindepth 1 -maxdepth 1 -print -quit)" ]; then
    echo "gitlore: '$mempath' exists and is not empty. Choose another path." >&2
    exit 2
  fi
fi

bash "$PLUGIN_ROOT/scripts/install/init-submodule.sh" "$mempath"
bash "$PLUGIN_ROOT/scripts/install/create-remote.sh" "$mempath" "$remote_mode" "$remote_url"
bash "$PLUGIN_ROOT/scripts/install/write-settings.sh"
bash "$PLUGIN_ROOT/scripts/install/emit-launcher.sh"
bash "$PLUGIN_ROOT/scripts/emit-wrappers.sh"

case "$manager" in
  lefthook)   bash "$PLUGIN_ROOT/scripts/hook-manager/wire-lefthook.sh"   ;;
  husky)      bash "$PLUGIN_ROOT/scripts/hook-manager/wire-husky.sh"      ;;
  overcommit) bash "$PLUGIN_ROOT/scripts/hook-manager/wire-overcommit.sh" ;;
  direct)     bash "$PLUGIN_ROOT/scripts/hook-manager/wire-direct.sh"     ;;
  manual)         bash "$PLUGIN_ROOT/scripts/hook-manager/wire-manual.sh" ;;
  multi:*)        bash "$PLUGIN_ROOT/scripts/hook-manager/wire-manual.sh" "${manager#multi:}" ;;
esac

# Claude Code's project-scoped auto-memory dir, when init-submodule.sh copied
# nothing from it. One with content is left alone: its facts exist nowhere else,
# and SessionStart reports them. An empty one gets the note, since a session
# launched without the shim would otherwise write there silently. A missing one
# is not created under the user's real ~/.claude.
_old_memory=$(gitlore_cc_memory_dir "$toplevel")
# The trailing slash makes find enter a symlinked dir. A dir find cannot read is
# not known to be empty.
if [ -d "$_old_memory" ] && _held=$(find "$_old_memory/" -mindepth 1 -print -quit) \
   && [ -z "$_held" ]; then
  gitlore_mark_migrated "$_old_memory"
fi

# Stage the tracked artifacts written by write-settings.sh and wire-*.sh so the
# install's contract (commands/install.md) holds: everything we promise
# as "staged for review" actually is. .gitmodules and $mempath are staged by
# init-submodule.sh; settings.local.json is gitignored by design.
git add .claude/settings.json .claude/gitlore-hook-setup .gitignore .gitlore/bin/claude .envrc

if command -v direnv >/dev/null 2>&1; then
  direnv allow || true
else
  bash "$PLUGIN_ROOT/scripts/install/global-shim.sh"
fi

echo "gitlore: install complete." >&2
echo "Review the staged changes (.gitmodules, $mempath/, .claude/settings.json, .claude/gitlore-hook-setup, .gitignore, .gitlore/bin/claude, .envrc) and commit when ready." >&2
