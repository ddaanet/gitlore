#!/usr/bin/env bash
# The add-tier refusal for a store holding an unfinished merge. Part of
# add-tier.sh; source that, not this file.

# Print the refusal for the memory store $1 and every mounted tier holding an
# unfinished merge, and return 0; print nothing and return 1 when none does. A
# merge gitlore prepared (its state file exists) keeps `/gitlore:resolve`. A
# merge nobody prepared (a MERGE_HEAD and no state file) gets session start's
# wording: /gitlore:resolve does not complete it, so the store is looked at and
# `git merge --abort` runs only on confirmation (session-memory.sh,
# report_memory_mid_merge). Run from the launch repo: the commands name store
# paths relative to it.
# Args: $1 = memory worktree path.
gitlore_add_tier_merge_refusal() {
  local mempath="$1" store tier mh prepared=0 hand="" stores="$1"
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    stores="$stores
$mempath/$tier"
  done < <(gitlore_tier_paths "$mempath")
  while IFS= read -r store; do
    [ -n "$store" ] || continue
    [ -e "$store/.git" ] || continue
    gitlore_store_mid_merge "$store" || continue
    if [ -f "$(gitlore_merge_state_file "$store")" ]; then
      prepared=1
      continue
    fi
    mh=$(git -C "$store" rev-parse -q --verify MERGE_HEAD)
    hand="$hand
  $store holds a merge gitlore did not prepare (MERGE_HEAD ${mh:0:12}, no merge state file). It may hold work in progress: look first, and undo it only if the user confirms:
    git -C \"$store\" status --short
    git -C \"$store\" merge --abort"
  done <<EOF2
$stores
EOF2
  [ "$prepared" = 1 ] || [ -n "$hand" ] || return 1
  printf 'nothing was mounted: the memory store or a mounted tier holds a merge that has not landed, and a mount beside it would be lost or carried by whichever way it ends.'
  if [ "$prepared" = 1 ]; then
    printf ' Run /gitlore:resolve to land or abort the merge gitlore prepared, then add the tier again.'
  fi
  if [ -n "$hand" ]; then
    printf '%s\n  Then add the tier again.' "$hand"
  fi
  printf '\n'
}
