#!/usr/bin/env bash
# Memory's uncommitted changes around a lost-pin repair: whether there are any,
# the refusal over a staged gitlink of the lost tier, and the printed lines that
# set the changes aside and restore them.
# Part of lib/resolve.sh; source that, not this file.

# Exit 0 when memory holds a change a checkout of another commit or a revert can
# refuse over: anything staged, a tier gitlink included, or a change or untracked
# file in its worktree. Two things neither of them writes are left out: a tier's
# own worktree, and an untracked nested repository, which is what setting a
# staged mount aside makes of the mounted tier.
# Args: $1 = memory worktree path.
gitlore_memory_has_changes() {
  gitlore_memory_has_file_changes "$1" \
    || ! git -C "$1" diff --cached --quiet --ignore-submodules=none
}

# Exit 0 when memory holds a change other than a staged tier gitlink: one
# `git stash` saves. Args: $1 = memory worktree path.
gitlore_memory_has_file_changes() {
  local entry
  # Untracked files listed one by one, so only a nested repository ends in `/`.
  while IFS= read -r -d '' entry; do
    case "$entry" in
      '?? '*/) ;;
      *) return 0 ;;
    esac
  done < <(git -C "$1" status --porcelain -z --untracked-files=all --ignore-submodules=all)
  return 1
}

# Print a refusal when memory's index stages lost tier $2 at another gitlink than
# memory's HEAD records, an added or removed one included, and return 1 when it
# does not. A repair sets staged gitlinks aside and restores them, and restoring
# this one can put the lost pin back, so the state is refused (D106). Where a
# `live` ahead of HEAD records the lost pin, the remote's or the local one, a
# memory commit forks HEAD from it and no repair is printed over a fork, so
# dropping the staged change is the only way out named.
# Args: $1 = memory worktree path, $2 = tier path, $3 = the closing sentence.
gitlore_staged_gitlink_refusal() {
  local mempath="$1" tier="$2" closing="$3" way
  ! git -C "$mempath" diff --cached --quiet --ignore-submodules=none -- ":(literal)$tier" || return 1
  way="Commit the staged change with /gitlore:commit if it is wanted, or drop it with the line below; then run /gitlore:resolve again."
  if [ -n "$(gitlore_remote_pin_absent "$mempath" "$tier")$(gitlore_live_pin_absent "$mempath" "$tier")" ]; then
    way="Drop the staged change with the line below, then run /gitlore:resolve again. Commit nothing in memory until the pin is reverted: a commit forks memory from the one that records the pin, and no repair is printed over a fork. After the revert, /gitlore:merge takes the tier's latest again."
  fi
  printf "gitlore: memory's index stages a gitlink memory's HEAD does not record for '%s', the tier of the lost pin, so no repair of that pin is printed. %s %s\n" "$tier" "$way" "$closing"
  printf 'gitlore:   cd %q && git -C %q reset -q -- %q\n' "$(git rev-parse --show-toplevel)" "$mempath" "$tier"
}

# The verbatim commands that set memory's changes aside before a sequence and
# restore them after it: GITLORE_ASIDE, ending in a newline, and
# GITLORE_RESTORE, opening with one, or empty when nothing is restored. A tier
# gitlink staged where the sequence's target records another than HEAD does is
# dropped, named in a line ahead of the commands: the target's wins, and a take
# brings the tier's latest. Alongside other changes a stash carries the other
# staged gitlinks in its index tree, an added one with its `.gitmodules` entry;
# with nothing else to save it saves nothing, so gitlinks staged alone are
# unstaged, and restaged at the commits they were staged at. Neither writes a
# tier's worktree. The stash is pushed under a message unique to this report and
# the restore takes the entry carrying it, so when the push saved nothing the
# restore takes nothing, never an older stash. Git refuses `pop --index` whole
# over a conflict in the index, so an apply follows; it changes nothing where
# the first conflicted in the worktree. An apply and never a pop: it brings back
# the worktree's version alone, so a dropped entry would take the only copy of a
# staged version that differs. The caller has refused a staged gitlink of the
# lost tier (gitlore_staged_gitlink_refusal).
# Args: $1 = memory worktree path, $2 = the target, the commit the sequence
# brings HEAD to.
# shellcheck disable=SC2034 # GITLORE_ASIDE and GITLORE_RESTORE are read by the callers
gitlore_set_aside_lines() {
  local mempath="$1" target="$2" enter mem meta path quoted nmode nsha tag entry
  local unstage="" restage="" drop=""
  enter="gitlore:   cd $(printf '%q' "$(git rev-parse --show-toplevel)")"
  mem=$(printf '%q' "$mempath")
  # Each record is `:<mode> <mode> <sha> <sha> <status>` and the path, both
  # NUL-terminated; the first carries no path, so splitting it is safe.
  while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
    read -r _ nmode _ nsha _ <<<"$meta"
    [ "$nmode" = 160000 ] || continue
    quoted=$(printf '%q' "$path")
    if git -C "$mempath" diff --quiet --ignore-submodules=none HEAD "$target" -- ":(literal)$path"; then
      unstage="$unstage $quoted"
      restage="$restage --cacheinfo 160000,$nsha,$quoted"
    else
      drop="$drop $quoted"
    fi
  done < <(git -C "$mempath" diff-index --cached -z --ignore-submodules=none HEAD --)
  GITLORE_ASIDE="" GITLORE_RESTORE=""
  [ -z "$drop" ] || GITLORE_ASIDE="gitlore: the lines below drop the staged gitlink of${drop}, which memory's newer commits record at another commit; run /gitlore:merge after them, which takes the tier's latest."$'\n'
  if gitlore_memory_has_file_changes "$mempath"; then
    tag="gitlore-resolve-$$-$RANDOM-$(date +%s)"
    [ -z "$drop" ] || GITLORE_ASIDE="$GITLORE_ASIDE$enter && git -C $mem reset -q --$drop"$'\n'
    entry="\$(git -C $mem stash list --format='%gd %gs' | grep -F $tag | cut -d' ' -f1)"
    GITLORE_ASIDE="gitlore: if the last line prints an error or a conflict, even when it then goes through, git keeps the stash entry $tag, the stash@{n} beside that tag in memory's stash list. That entry is a snapshot from before the repair: bring back only your own changes in it, which are the differences from stash@{n}^1 to stash@{n}^2 for what was staged, a tier's gitlink included, from stash@{n}^1 to stash@{n} for tracked files in the worktree, and all of stash@{n}^3, which exists only when there were untracked files. Any other difference from memory can be the repair itself. Resolve any conflict markers and run git add on those files in memory; merge each of your changes that is missing into memory as it is now, never copying a file or gitlink over because it differs, and restage what came back unstaged; only then drop that entry with: ${enter#gitlore:   } && git -C $mem stash drop \"$entry\""$'\n'"$GITLORE_ASIDE$enter && git -C $mem stash push -u -m $tag"$'\n'
    GITLORE_RESTORE=$'\n'"$enter && r=$entry && { [ -z \"\$r\" ] || git -C $mem stash pop --index \"\$r\" || git -C $mem stash apply \"\$r\"; }"
    return 0
  fi
  GITLORE_ASIDE="$GITLORE_ASIDE$enter && git -C $mem reset -q --$drop$unstage"$'\n'
  [ -z "$restage" ] || GITLORE_RESTORE=$'\n'"$enter && git -C $mem update-index --add$restage"
}
