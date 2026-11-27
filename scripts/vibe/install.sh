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
source "$PLUGIN_ROOT/scripts/lib/mask-exclude.sh"
# _vibe_snapshot_name, shared with the plugin-upgrade hook.
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/vibe-hooks/_shim.sh"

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

# Sets $plugin to the installed tree. Called bare, never in a command
# substitution: a failed clone or fetch must stop the install with git's own
# message, and a substitution runs without errexit.
resolve_installed_plugin() {
  if [ -n "$plugin_dir" ]; then
    [ -f "$plugin_dir/scripts/git-hooks/pre-push" ] || {
      echo "gitlore: --plugin $plugin_dir holds no gitlore scripts." >&2
      exit 1
    }
    plugin="$plugin_dir"
    return 0
  fi
  if [ ! -f "$default_plugin_dir/scripts/git-hooks/pre-push" ]; then
    # Bootstrap: install from the published release snapshot. The url is the
    # running copy's origin; --tag selects an older one than the newest.
    local origin="${GITLORE_VIBE_ORIGIN:-}" want="$tag"
    if [ -z "$origin" ]; then
      origin=$(git -C "$PLUGIN_ROOT" remote get-url origin)
    fi
    if [ -z "$want" ]; then
      echo "gitlore: no installed gitlore Vibe plugin at $default_plugin_dir; installing the newest release." >&2
      want=$(newest_dist_tag "$origin")
      [ -n "$want" ] || {
        echo "gitlore: $origin holds no dist-vX.Y.Z release tag; nothing to install." >&2
        exit 1
      }
    else
      echo "gitlore: installing the Vibe plugin from $want" >&2
    fi
    git clone --depth 1 --branch "$want" "$origin" "$default_plugin_dir"
    plugin="$default_plugin_dir"
    return 0
  fi
  if [ -n "$tag" ]; then
    git -C "$default_plugin_dir" fetch --depth 1 origin tag "$tag"
    git -C "$default_plugin_dir" checkout --detach "$tag"
  fi
  plugin="$default_plugin_dir"
}

# Print the highest dist-vX.Y.Z tag of the remote $1 by numeric components
# (0.0.10 above 0.0.2), or nothing when it has none. Done in bash: sort -V is
# not on every BSD sort. A tag that is not three numeric components is skipped.
newest_dist_tag() {
  local refs line ref a b c extra key best="" best_key=""
  refs=$(git ls-remote --tags --refs "$1" 'refs/tags/dist-v*')
  while IFS= read -r line || [ -n "$line" ]; do
    ref=${line#*refs/tags/}
    IFS=. read -r a b c extra <<< "${ref#dist-v}"
    case "$a$b$c" in '' | *[!0-9]*) continue ;; esac
    if [ -n "$extra" ] || [ -z "$a" ] || [ -z "$b" ] || [ -z "$c" ]; then continue; fi
    key=$(printf '%010d%010d%010d' "$((10#$a))" "$((10#$b))" "$((10#$c))")
    if [[ "$key" > "$best_key" ]]; then
      best_key=$key
      best=$ref
    fi
  done <<< "$refs"
  printf '%s' "$best"
}

plugin=""
resolve_installed_plugin

# Publish a stable path to the installed tree, as the brief's constraint
# names it: below the Vibe home, one fixed directory, and whatever is inside
# it is a release snapshot, never a live checkout.
plugin_tag=$(_vibe_snapshot_name "$plugin" "detached at ") || plugin_tag="detached at ?"

# --- the repository wiring -------------------------------------------------

if ! gitlore_has_submodule; then
  echo "gitlore: this repository registers no gitlore-memory submodule; wired nothing here." >&2
  echo "gitlore: the Vibe plugin is installed at $plugin ($plugin_tag)." >&2
  exit 0
fi

gitlore_require_main_worktree scripts/vibe/install.sh || exit

mempath=$(gitlore_memory_path)
# A clone without --recurse-submodules leaves the store directory empty, and
# every git call into it would answer for this repository. Vibe has no session
# start to materialize it, so the install refuses, as install/init-submodule.sh
# does.
if [ ! -e "$mempath/.git" ]; then
  echo "gitlore: '$mempath' is registered as a submodule but not checked out here." >&2
  echo "gitlore: run 'git submodule update --init -- $mempath', then re-run install." >&2
  exit 1
fi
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
  local rw='re:^(edit|write_file|bash)$' pre=pre_tool post=post_tool
  echo "$hooks_block_begin"
  hook_stanza subagent-store-line "$pre" task
  hook_stanza index-sync-pre "$pre" "$rw"
  hook_stanza index-sync-post "$post" "$rw"
  hook_stanza index-compose "$post" "$rw"
  hook_stanza plugin-upgrade "$post" 're:^(read_file|edit|write_file|bash)$' last
  echo "$hooks_block_end"
}

# One [[hooks]] stanza: gitlore:<name> runs vibe-hooks/<name>.sh; a blank
# line follows it unless a fifth argument marks the last.
hook_stanza() {
  printf '[[hooks]]\nname = "gitlore:%s"\ntype = "%s"\nmatch = "%s"\ncommand = "%s"\n' \
    "$1" "$2" "$3" "$(toml_escape "$(shell_quote "$plugin/scripts/vibe-hooks/$1.sh")")"
  [ -n "${4:-}" ] || echo
}

# The hook command is a shell line inside a TOML basic string: single-quote
# the path for the shell, then escape backslash and double quote for TOML. A
# newline in the path is outside the bound (the sed calls work per line).
shell_quote() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

toml_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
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
  if ! unmanaged_hooks_lines "$hooks_file" >/dev/null; then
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
echo "gitlore: in a live Vibe session, exit and relaunch with \`vibe -c\` to pick the plugin up."
