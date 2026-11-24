#!/usr/bin/env bash
# The sandbox-mask exclude (D89). Sourced by session-start.sh, for memory and
# every mounted tier; by install/init-submodule.sh, for the store it creates
# and, on every run, re-runs included, memory and every mounted tier;
# and by add-tier.sh, for the tier it mounts. The Claude Code command sandbox
# leaves zero-byte entries (`.claude/*`, `.mcp.json`, shell dotfiles) in a
# sandboxed call's working directory, and a commit run from a store root stages
# them with its `add -A`. Each store's local exclude file therefore ignores the root
# dot-entries, except the four a store commits: the tier manifest and git's
# own three.

# Append the block to the exclude file of the store at $1 unless its marker
# line is already there. Every line the file holds stays, the block's own lines
# included once they are edited. Silent, and never fails the caller: a store
# whose exclude cannot be read or written is left as it is.
gitlore_exclude_store_masks() {
  local store="$1" exclude
  [ -e "$store/.git" ] || return 0   # unchecked-out: `git -C` would escape to the parent
  exclude=$(git -C "$store" rev-parse --git-path info/exclude) || return 0
  case "$exclude" in /*) ;; *) exclude="$store/$exclude" ;; esac
  if [ -f "$exclude" ] && grep -Fqx -- "$GITLORE_MASK_EXCLUDE_MARKER" "$exclude"; then
    return 0
  fi
  # A gitdir made without git's templates has no info/ directory.
  mkdir -p -- "$(dirname -- "$exclude")" || return 0
  # A last line with no newline would weld onto the marker.
  if [ -s "$exclude" ] && [ "$(tail -c 1 -- "$exclude" | wc -l | tr -d ' ')" = 0 ]; then
    printf '\n' >> "$exclude" || return 0
  fi
  printf '%s\n' "$GITLORE_MASK_EXCLUDE_BLOCK" >> "$exclude" || return 0
  return 0
}

# Run it over memory/ and every tier its .gitmodules mounts.
gitlore_exclude_masks() {
  local mempath="$1" tier
  gitlore_exclude_store_masks "$mempath"
  while IFS= read -r tier; do
    gitlore_exclude_store_masks "$mempath/$tier"
  done < <(gitlore_tier_paths "$mempath")
  return 0
}

# The block, a marker line first: its presence is what makes a rerun write
# nothing. Order matters inside it: a negation re-includes only what an earlier
# pattern excluded.
GITLORE_MASK_EXCLUDE_MARKER='# gitlore: root dot-entries are sandbox masks; a store commits only the four named below'
GITLORE_MASK_EXCLUDE_BLOCK="$GITLORE_MASK_EXCLUDE_MARKER
/.*
!/.gitlore-tiers
!/.gitmodules
!/.gitignore
!/.gitattributes"
