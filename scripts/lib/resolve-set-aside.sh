#!/usr/bin/env bash
# Memory's uncommitted changes around a lost-pin repair: whether there are any,
# the refusal over a staged gitlink of the lost tier, the printed lines that set
# the changes aside and restore them, and `restore-aside`, which the restore runs.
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
# tier's worktree. The stash is pushed under a message unique to this report,
# which the restore line hands to `restore-aside`, so when the push saved nothing
# the restore takes nothing, never an older stash. The caller has refused a
# staged gitlink of the lost tier (gitlore_staged_gitlink_refusal).
# Args: $1 = memory worktree path, $2 = the target, the commit the sequence
# brings HEAD to.
# shellcheck disable=SC2034 # GITLORE_ASIDE and GITLORE_RESTORE are read by the callers
gitlore_set_aside_lines() {
  local mempath="$1" target="$2" enter mem meta path quoted nmode nsha tag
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
    GITLORE_ASIDE="$GITLORE_ASIDE$enter && git -C $mem stash push -u -m $tag"$'\n'
    GITLORE_RESTORE=$'\n'"$(gitlore_resolve_line restore-aside "$tag")"
    return 0
  fi
  GITLORE_ASIDE="$GITLORE_ASIDE$enter && git -C $mem reset -q --$drop$unstage"$'\n'
  [ -z "$restage" ] || GITLORE_RESTORE=$'\n'"$enter && git -C $mem update-index --add$restage"
}

# `resolve.sh restore-aside <tag>`: bring back the changes the set-aside line
# stashed under message $2. Git refuses `pop --index` whole over a conflict in
# the index, so an apply follows; it changes nothing where the first conflicted
# in the worktree. An apply and never a pop: it brings back the worktree's
# version alone, so a dropped entry would take the only copy of a staged version
# that differs. A lock error left after the retries is no conflict: the report is
# to run the command again. Returns 1 when the entry is kept, after saying on
# stderr what is left to do; 0 when everything is back, or when no entry carries
# the message, the state a push that saved nothing leaves.
# Args: $1 = memory worktree path, $2 = the stash message.
gitlore_restore_aside() {
  local mempath="$1" tag="$2" ref sha said applied nl=$'\n'
  ref=$(_gitlore_aside_entry "$mempath" "$tag")
  if [ -z "$ref" ]; then
    echo "gitlore: memory's stash holds no entry $tag, so there was nothing to restore." >&2
    return 0
  fi
  sha=$(git -C "$mempath" rev-parse "$ref")
  # git's hints here contradict the steps reported below, so its output is held
  # and shown through gitlore_git_said alone.
  if said=$(_gitlore_aside_stash "$mempath" pop -q --index "$ref" 2>&1); then
    echo "gitlore: memory's changes are back as they were set aside." >&2
    return 0
  fi
  if _gitlore_aside_locked "$mempath" "$said"; then
    _gitlore_locked_aside_report "$tag" "$said" >&2
    return 1
  fi
  if ! applied=$(_gitlore_aside_stash "$mempath" apply -q "$ref" 2>&1) \
    && _gitlore_aside_locked "$mempath" "$applied"; then
    _gitlore_locked_aside_report "$tag" "$applied" >&2
    return 1
  fi
  said="$said${applied:+$nl$applied}"
  printf '%s\n' "gitlore: git could not restore memory's changes as they were set aside. $(gitlore_git_said "$said" "$nl")" >&2
  _gitlore_kept_aside_report "$mempath" "$tag" "$ref" "$sha" >&2
  return 1
}

# Run `git stash "${@:2}"` in memory $1. Over an unmerged index, one a pop that
# conflicted leaves included, git refuses in a held lock's words, so it gets no
# lock retry there.
_gitlore_aside_stash() {
  if [ -n "$(git -C "$1" ls-files -u)" ]; then
    LC_ALL=C git -C "$1" stash "${@:2}"
  else
    gitlore_git -C "$1" stash "${@:2}"
  fi
}

# Exit 0 when git's output $2 reports a held lock on memory $1's index, and not
# the unmerged index that reads the same. Narrower than gitlore_git_is_lock_error,
# whose match only costs a retry: a conflict read as a lock here hides the steps
# over the kept entry, and git's output over one can hold `File exists` for a
# directory it could not create, and any file name.
_gitlore_aside_locked() {
  [ -z "$(git -C "$1" ls-files -u)" ] \
    && LC_ALL=C grep -qE "^(error: could not write index|(error|fatal): Unable to create '.*\.lock')" <<<"$2"
}

# Print the report of a restore that could not write memory's index. Args: $1 =
# the stash message, $2 = git's output.
_gitlore_locked_aside_report() {
  echo "gitlore: memory's index could not be written, as when another git process holds it, so memory's changes are still set aside in its stash under $1. Run this again:"
  printf '%s\n' "$(gitlore_resolve_line restore-aside "$1")"
  printf '%s\n' "gitlore: $(gitlore_git_said "$2" $'\n')"
}

# Print the `stash@{n}` of memory's stash entry pushed under message $2, or
# nothing. Args: $1 = memory worktree path, $2 = the stash message.
_gitlore_aside_entry() {
  local ref subject
  while read -r ref subject; do
    case "$subject" in
      *": $2") printf '%s\n' "$ref"; return 0 ;;
    esac
  done < <(git -C "$1" stash list --format='%gd %gs')
}

# Print what is left to do over kept entry $3: each of the entry's own changes
# memory does not hold exactly as it was set aside, then the unmerged paths,
# then the drop. The entry is a snapshot from before the repair, so its changes
# are read from its base, `^1`: staged ones to `^2`, the worktree's to the entry,
# untracked files in `^3`, which exists only when there were some. The commands
# read it by commit, which a later stash does not renumber, and the drop, which
# takes no commit, finds it by its message.
# Args: $1 = memory worktree path, $2 = the stash message, $3 = its `stash@{n}`,
# $4 = its commit.
_gitlore_kept_aside_report() {
  local mempath="$1" tag="$2" ref="$3" sha="$4" enter path meta blob
  local unmerged="" staged="" edited="" missing="" differing=""
  enter="gitlore:   cd $(printf '%q' "$(git rev-parse --show-toplevel)") && git -C $(printf '%q' "$mempath")"
  while IFS= read -r -d '' path; do
    unmerged="$unmerged $(printf '%q' "$path")"
  done < <(git -C "$mempath" diff --name-only -z --diff-filter=U)
  while IFS= read -r -d '' path; do
    git -C "$mempath" diff --cached --quiet --ignore-submodules=none "$sha^2" -- ":(literal)$path" \
      || staged="$staged $(printf '%q' "$path")"
  done < <(git -C "$mempath" diff --name-only -z --no-renames --ignore-submodules=none "$sha^1" "$sha^2")
  while IFS= read -r -d '' path; do
    git -C "$mempath" diff --quiet "$sha" -- ":(literal)$path" \
      || edited="$edited $(printf '%q' "$path")"
  done < <(git -C "$mempath" diff --name-only -z --no-renames --ignore-submodules=all "$sha^1" "$sha")
  if git -C "$mempath" rev-parse -q --verify "$sha^3" >/dev/null; then
    # Each record is `<mode> <type> <sha>`, a tab and the path.
    while IFS= read -r -d '' meta; do
      path=${meta#*$'\t'}
      blob=${meta%%$'\t'*}
      blob=${blob##* }
      if [ ! -e "$mempath/$path" ]; then
        missing="$missing$enter show $(printf '%q' "$sha^3:$path")"$'\n'
      elif [ "$(git -C "$mempath" hash-object -- "$path")" != "$blob" ]; then
        differing="$differing$enter show $(printf '%q' "$sha^3:$path")"$'\n'
      fi
    done < <(git -C "$mempath" ls-tree -r -z "$sha^3")
  fi
  echo "gitlore: git kept the changes set aside before the repair in memory's stash, as $ref ($tag). Finish the restore in this order:"
  if [ -n "$staged" ]; then
    echo "gitlore: these changes were staged and are not staged as they were. Merge what memory lacks of them into memory as it is now, and stage it:"
    printf '%s diff --ignore-submodules=none %q %q --%s\n' "$enter" "$sha^1" "$sha^2" "$staged"
  fi
  if [ -n "$edited" ]; then
    echo "gitlore: these files were edited and now read differently. Merge what memory lacks of these changes into memory as it is now:"
    printf '%s diff %q %q --%s\n' "$enter" "$sha^1" "$sha" "$edited"
  fi
  if [ -n "$differing" ]; then
    echo "gitlore: memory has another file at each of these paths. Merge the text set aside into it:"
    printf '%s' "$differing"
  fi
  if [ -n "$missing" ]; then
    echo "gitlore: these new files did not come back. Write each one back:"
    printf '%s' "$missing"
  fi
  # One `add` whatever the conflict: it records a path deleted from the worktree
  # as deleted. An `rm` here would take a tier's worktree with it.
  if [ -n "$unmerged" ]; then
    echo "gitlore: git left these paths unmerged. Take out any conflict markers, keeping from the stashed side only the changes shown above. Where one side deleted a file the other changed, git left the changed one in place: delete it if it is to stay deleted. Then stage them all:"
    printf '%s add --%s\n' "$enter" "$unmerged"
  fi
  if [ -n "$staged$edited" ]; then
    echo "gitlore: copy no file or gitlink over whole from the entry: it also holds what the repair removed."
  fi
  echo "gitlore: once all of it is settled, drop the entry:"
  printf "%s stash drop \"\$(git -C %q stash list --format='%%gd %%gs' | grep -F %q | cut -d' ' -f1)\"\n" "$enter" "$mempath" "$tag"
}
