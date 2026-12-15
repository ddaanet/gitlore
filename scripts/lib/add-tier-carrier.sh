#!/usr/bin/env bash
# The new tier's own index, checked before the mount writes anything. Part of
# add-tier.sh; source that, not this file.

# Print one problem per line and return 1 when the carrier at the clone's
# origin `live` (MEMORY.md, the index a mounted tier composes from) holds a
# duplicate, welded, interleaved or conflict-marked line; print nothing and
# return 0 otherwise, and when the clone has no `live` or no carrier on it,
# which the mount reports as a warning of its own. The problems name
# <mempath>/<name>/MEMORY.md, where the mount will put the file.
# Args: $1 = clone path, $2 = memory path, $3 = tier name.
gitlore_add_tier_carrier_problems() {
  local clone="$1" mempath="$2" name="$3" scratch problems rc=0
  git -C "$clone" cat-file -e "refs/remotes/origin/live:MEMORY.md" 2>/dev/null || return 0
  scratch=$(mktemp -d "${TMPDIR:-/tmp}/gitlore-add-tier-carrier.XXXXXX") || return 0
  mkdir -p -- "$scratch/$mempath/$name"
  if git -C "$clone" show "refs/remotes/origin/live:MEMORY.md" > "$scratch/$mempath/$name/MEMORY.md"; then
    # Rules 1, 4, 6 and 8 of the compose check, over this one index.
    problems=$(cd "$scratch" && gitlore_compose_check_index "$mempath/$name/MEMORY.md")
  else
    problems="$mempath/$name/MEMORY.md: could not be read from the clone's origin/live"
  fi
  if [ -n "$problems" ]; then printf '%s\n' "$problems"; rc=1; fi
  rm -rf "$scratch"
  return "$rc"
}
