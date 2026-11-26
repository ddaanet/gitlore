#!/usr/bin/env bash
# Wire a gitlore-enabled repository for Mistral Vibe sessions, and keep the
# Vibe plugin installation on a release snapshot. Idempotent; re-run after a
# clone of the repository, like the rest of install.
#
# The CC plugin needs none of this: its SessionStart re-pins the wiring every
# session, and its harness carries the memory store line itself. Vibe has no
# session-start event and no launcher, so install does once, here, what that
# step does every session: pin `gitlore.hooksDir`, write the sandbox-mask
# block into every store's local exclude, give every session's context
# the memory-store line through the repository's AGENTS.md, and wire the
# plugin's hooks as foreign hooks (D93) — by default into the repository's
# `.vibe/hooks.toml`, or user-wide into `$VIBE_HOME/hooks.toml` with --user.
#
# Usage: scripts/vibe/install.sh [--tag dist-vX.Y.Z] [--plugin <dir>] [--user]
set -euo pipefail
unset CDPATH

PLUGIN_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)

# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util-config.sh"
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/mask-exclude.sh"

usage() {
  echo "usage: scripts/vibe/install.sh [--tag dist-vX.Y.Z] [--plugin <dir>] [--user]" >&2
  echo "  --tag <ref>     fetch and check out this dist tag in the plugin installation (update)" >&2
  echo "  --plugin <dir>  use this as the installed plugin instead of \$VIBE_HOME/plugins/gitlore, without fetching (tests)" >&2
  echo "  --user          wire the hooks user-wide (\$VIBE_HOME/hooks.toml) instead of in this repository" >&2
}

tag=""
plugin_dir=""
user_wiring=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tag)     tag="${2:?}" ; shift 2 ;;
    --plugin)  plugin_dir="${2:?}" ; shift 2 ;;
    --user)    user_wiring=1 ; shift ;;
    -h|--help) usage ; exit 0 ;;
    *)         usage ; exit 1 ;;
  esac
done

vibe_home="${VIBE_HOME:-$HOME/.vibe}"
default_plugin_dir="$vibe_home/plugins/gitlore"

# --- the plugin installation: a clone of the release snapshot --------------

resolve_installed_plugin() {
  if [ -n "$plugin_dir" ]; then
    [ -f "$plugin_dir/scripts/git-hooks/pre-push" ] || {
      echo "gitlore: --plugin $plugin_dir holds no gitlore scripts." >&2
      exit 1
    }
    echo "$plugin_dir"
    return 0
  fi
  if [ ! -f "$default_plugin_dir/scripts/git-hooks/pre-push" ]; then
    # Bootstrap: install from the published release snapshot. The url is the
    # running copy's origin; --tag selects an older one than the newest.
    if [ -n "$tag" ]; then
      echo "gitlore: installing the Vibe plugin from $tag" >&2
    else
      echo "gitlore: no installed gitlore Vibe plugin at $default_plugin_dir; installing the newest release." >&2
    fi
    git clone --depth 1 ${tag:+--branch "$tag"} \
      "${GITLORE_VIBE_ORIGIN:-$(git -C "$PLUGIN_ROOT" remote get-url origin)}" \
      "$default_plugin_dir"
    echo "$default_plugin_dir"
    return 0
  fi
  if [ -n "$tag" ]; then
    git -C "$default_plugin_dir" fetch --depth 1 origin tag "$tag"
    git -C "$default_plugin_dir" checkout --detach "$tag"
  fi
  echo "$default_plugin_dir"
}

plugin=$(resolve_installed_plugin)

# Publish a stable path to the installed tree, as the brief's constraint
# names it: below the Vibe home, one fixed directory, and whatever is inside
# it is a release snapshot, never a live checkout.
plugin_tag=$(git -C "$plugin" describe --tags --exact-match 2>/dev/null \
  || echo "detached at $(git -C "$plugin" rev-parse --short HEAD 2>/dev/null || echo '?')")

# --- the repository wiring -------------------------------------------------

if ! gitlore_has_submodule; then
  echo "gitlore: this repository registers no gitlore-memory submodule; wired nothing here." >&2
  echo "gitlore: the Vibe plugin is installed at $plugin ($plugin_tag)." >&2
  exit 0
fi

git_dir=$(cd "$(git rev-parse --git-dir)" && pwd)
common_dir=$(cd "$(git rev-parse --git-common-dir)" && pwd)
if [ "$git_dir" != "$common_dir" ]; then
  echo "gitlore: run scripts/vibe/install.sh from the main worktree, not a linked worktree ($PWD)." >&2
  echo "gitlore: the main worktree is at $(dirname "$common_dir")." >&2
  exit 1
fi

mempath=$(gitlore_memory_path)
toplevel=$(git rev-parse --show-toplevel)
git config gitlore.hooksDir "$plugin/scripts/git-hooks"
gitlore_exclude_masks "$mempath"

# --- the hooks wiring (D93, D94, D95) ---------------------------------------
# Five foreign hooks out of the installed snapshot. The store line (D93) is
# the subagent briefing; the D94 adapters drive the CC index-sync and compose
# guards per tool call (matchers in their own dialect); the upgrade notice
# (D95) records the installed snapshot into a session-keyed marker and reports
# a mid-session change once, as a post_tool report (its text rides
# additional_context — Vibe drops systemMessage, probed 2026-11-26). Hook
# commands bake the snapshot's absolute path —
# no $PLUGIN_ROOT exists for foreign hooks, and the fixed-directory install
# (D91) is what makes a baked path stable.
# Default scope is the repository's .vibe/hooks.toml (a trusted folder loads
# it); --user moves it to $VIBE_HOME/hooks.toml, which fires in every folder
# — the hook script's install-mark gate is what keeps unwired repos silent
# there. Each run removes the block from the other scope: the install owns
# the wiring, and both scopes at once would rewrite a task prompt with
# duplicate lines (absorbed by the hook's already-carries bail, but there is
# one wiring to have).
hooks_block_begin='# BEGIN gitlore: managed (replaced by scripts/vibe/install.sh)'
hooks_block_end='# END gitlore: managed'

hook_block_body() {
  cat <<EOF
$hooks_block_begin
[[hooks]]
name = "gitlore:subagent-store-line"
type = "pre_tool"
match = "task"
command = "$plugin/scripts/vibe-hooks/subagent-store-line.sh"

[[hooks]]
name = "gitlore:index-sync-pre"
type = "pre_tool"
match = "re:^(edit|write_file|bash)\$"
command = "$plugin/scripts/vibe-hooks/index-sync-pre.sh"

[[hooks]]
name = "gitlore:index-sync-post"
type = "post_tool"
match = "re:^(edit|write_file|bash)\$"
command = "$plugin/scripts/vibe-hooks/index-sync-post.sh"

[[hooks]]
name = "gitlore:index-compose"
type = "post_tool"
match = "re:^(edit|write_file|bash)\$"
command = "$plugin/scripts/vibe-hooks/index-compose.sh"

[[hooks]]
name = "gitlore:plugin-upgrade"
type = "post_tool"
match = "re:^(read_file|edit|write_file|bash)\$"
command = "$plugin/scripts/vibe-hooks/plugin-upgrade.sh"
$hooks_block_end
EOF
}

# Print the file's content minus the managed block; an empty result means a
# file that held no unmanaged lines. Exit 3 rather than print when the
# markers are unbalanced — a BEGIN without its END would otherwise consume
# every line after it as if it were managed.
unmanaged_hooks_lines() {
  awk '
    $0 == begin { if (inblock) exit 3; inblock = 1; next }
    $0 == end   { if (!inblock) exit 3; inblock = 0; next }
    !inblock { print }
    END { if (inblock) exit 3 }
  ' begin="$hooks_block_begin" end="$hooks_block_end" "$1"
}

# Replace $1's content with its unmanaged lines plus the current block.
write_hooks_block() {
  local file="$1" body=""
  if [ -f "$file" ]; then
    body=$(unmanaged_hooks_lines "$file")
  fi
  mkdir -p "$(dirname "$file")"
  if [ -n "$body" ]; then
    printf '%s\n\n' "$body" > "$file"
  else
    : > "$file"
  fi
  hook_block_body >> "$file"
}

# Drop the managed block from $1, leaving no file when nothing else remains.
drop_hooks_block() {
  local file="$1" body=""
  [ -f "$file" ] || return 0
  body=$(unmanaged_hooks_lines "$file")
  if [ -z "$body" ]; then
    rm "$file"
  else
    printf '%s\n' "$body" > "$file"
  fi
}

repo_hooks_file="$toplevel/.vibe/hooks.toml"
home_hooks_file="$vibe_home/hooks.toml"
# Validate before any write: an unterminated managed block — a merge
# conflict, a hand edit — would let the rewrite lose the unmanaged lines
# after its loose BEGIN, silently removing a foreign hook. Refuse instead.
for hooks_file in "$repo_hooks_file" "$home_hooks_file"; do
  [ -f "$hooks_file" ] || continue
  if ! body=$(unmanaged_hooks_lines "$hooks_file"); then
    echo "gitlore: $hooks_file holds a managed block with no END marker; balance the markers and re-run." >&2
    exit 1
  fi
done
if [ -n "$user_wiring" ]; then
  write_hooks_block "$home_hooks_file"
  drop_hooks_block "$repo_hooks_file"
  echo "gitlore: wired the hooks user-wide ($home_hooks_file); removed the repository block, if any."
else
  write_hooks_block "$repo_hooks_file"
  drop_hooks_block "$home_hooks_file"
fi

# The memory-store line (D85). A .claude/settings.json flag does nothing for
# Vibe, and an absolute path in a tracked file is machine-local, so the
# AGENTS.md block carries the store path relative to the repository root,
# which every session's working directory is. Vibe splices AGENTS.md into
# context verbatim. The block is replaced on re-run: the store path may have
# moved, and a stale path would sit silent.
agents="$toplevel/AGENTS.md"
first_line="<!-- gitlore: managed -->"
line="gitlore: the memory store is at $mempath — skills and commands that open it or run a command on it use this path; resolve it against the repository root."
if [ -f "$agents" ]; then
  # Drop our managed block wherever it sits, and replace it with the current
  # one. Both lines are ours; the marker is unmatched by any sibling rule and
  # the store line names no other store.
  body=$(awk '
    skip_next { skip_next = 0; next }
    $0 == first { skip_next = 1; next }
    index($0, "gitlore: the memory store is at ") == 1 { next }
    { print }
  ' first="$first_line" "$agents")
else
  body=""
fi
if [ -n "$body" ]; then
  printf '%s\n\n' "$body" > "$agents"
else
  : > "$agents"
fi
printf '%s\n%s\n' "$first_line" "$line" >> "$agents"

echo "gitlore: wired $toplevel for Mistral Vibe (plugin at $plugin, $plugin_tag)."
echo "gitlore: in a live Vibe session run /reload-plugins to pick the plugin up."
