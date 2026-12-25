#!/usr/bin/env bash
# Land the tier moves a take staged, when they are not the commit's only
# change, in the take's own bookkeeping commit, ahead of the approved commit
# (D88). Called by gitlore_sync_memory_to_live in resolve-sync-memory.sh, never
# on its own. Part of lib/resolve.sh; source that, not this file.

# Land the tier moves a take staged (take-and-compose.md, step 4), when a tier
# has changes or root has changes of its own, in the take's canned bookkeeping
# commit, ahead of the approved commit (D88): every tier, the yielded excepted,
# whose staged gitlink strictly descends the one HEAD records and is where the
# tier sits. Root's MEMORY.md is composed up for those tiers alone against HEAD,
# in a scratch store borrowing memory's objects where no tier's working tree is
# read (every carrier is at its recorded commit), and the commit is made through
# a scratch index, so root's working tree and index stay as they are and the
# approved commit records the rest. A compose that cannot settle the take alone
# (a refusal, a chunk) commits nothing here, and the moves ride the approved
# commit, as the printed line says.
# Args: $1 = memory worktree, $2 = the yielded tiers, one per line. Returns 1
# after git's message when the bookkeeping commit fails.
gitlore_commit_staged_takes() {
  local mempath="$1" yielded="$2" tier pin staged takes="" records="" names=""
  local abs objects scratch base rc=0
  # HEAD as the bookkeeping commit composes against; the commit parents on this
  # sha and moves the ref only from it, so a commit landing meanwhile is not
  # reverted. An unborn HEAD has no tier to move: nothing to record.
  base=$(git -C "$mempath" rev-parse -q --verify HEAD) || return 0
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    [ -e "$mempath/$tier/.git" ] || continue
    ! grep -Fqx -- "$tier" <<<"$yielded" || continue
    # `-q --verify` is silent on the expected misses: a tier HEAD does not
    # record yet (mid-mount), and no stage-0 entry.
    pin=$(git -C "$mempath" rev-parse -q --verify "$base:$tier") || continue
    staged=$(git -C "$mempath" rev-parse -q --verify ":$tier") || continue
    [ "$staged" != "$pin" ] || continue
    [ "$(git -C "$mempath/$tier" rev-parse -q --verify HEAD)" = "$staged" ] || continue
    git -C "$mempath/$tier" rev-parse -q --verify "$pin^{commit}" >/dev/null || continue
    git -C "$mempath/$tier" merge-base --is-ancestor "$pin" "$staged" || continue
    takes="$takes$tier"$'\n'
    # The sha first: it holds no space, so a tier path with one splits cleanly.
    records="$records$staged $tier"$'\n'
    names="${names:+$names, }$tier"
  done < <(gitlore_tier_paths "$mempath")
  [ -n "$takes" ] || return 0

  abs=$(CDPATH='' cd -- "$mempath" && pwd) || return 1
  objects=$(git -C "$mempath" rev-parse --git-path objects) || return 1
  case "$objects" in /*) ;; *) objects="$abs/$objects" ;; esac
  scratch=$(mktemp -d "${TMPDIR:-/tmp}/gitlore-take-record.XXXXXX") || return 1
  scratch=$(CDPATH='' cd -- "$scratch" && pwd) || return 1
  gitlore_commit_takes_in_scratch || rc=$?
  rm -rf "$scratch"
  case $rc in
    0) ;;
    2) return 0 ;;
    *) return "$rc" ;;
  esac
  gitlore_advance_live "$mempath" memory || return 1
  printf 'gitlore: memory — recorded %s, which a take staged, in its own bookkeeping commit ahead of this one.\n' "$names" >&2
}

# The work of gitlore_commit_staged_takes once its scratch directory exists, in
# that function's locals; the caller removes the scratch directory. Returns 2
# after its message when the compose cannot settle the take alone.
gitlore_commit_takes_in_scratch() {
  local store f gitdir blob="" mode="" err rec msg tree new rc=0
  store="$scratch/store"
  # The scratch store is memory at HEAD: its files the compose reads, its tiers
  # below, and HEAD readable through memory's objects.
  if ! { git init -q "$store" \
      && printf '%s\n' "$objects" > "$store/.git/objects/info/alternates" \
      && git -C "$store" update-ref HEAD "$base"; }; then
    return 1
  fi
  for f in MEMORY.md .gitmodules .gitlore-tiers; do
    git -C "$mempath" rev-parse -q --verify "$base:$f" >/dev/null || continue
    git -C "$mempath" cat-file blob "$base:$f" > "$store/$f" || return 1
  done
  # No tier's working tree reaches the compose: every tier holds its carrier
  # at the commit it is recorded at, a taken tier at its staged sha and any
  # other at the pin HEAD records. A taken tier also gets a gitfile naming its
  # repository, for the compose to read its history and HEAD (the staged sha).
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    [ -e "$abs/$tier/.git" ] || continue
    mkdir -p "$store/$tier" || return 1
    # A taken tier's staged sha, as the first loop recorded it.
    pin=""
    while IFS= read -r rec; do
      [ "${rec#* }" != "$tier" ] || { pin=${rec%% *}; break; }
    done <<<"$records"
    if [ -n "$pin" ]; then
      # The gitdir may carry the real checkout's worktree, so the compose runs
      # only commit-reading git commands there.
      gitdir=$(git -C "$abs/$tier" rev-parse --absolute-git-dir) || return 1
      printf 'gitdir: %s\n' "$gitdir" > "$store/$tier/.git" || return 1
    else
      pin=$(git -C "$mempath" rev-parse -q --verify "$base:$tier") || continue
    fi
    git -C "$abs/$tier" rev-parse -q --verify "$pin:MEMORY.md" >/dev/null || continue
    git -C "$abs/$tier" cat-file blob "$pin:MEMORY.md" > "$store/$tier/MEMORY.md" \
      || return 1
  done < <(gitlore_tier_paths "$store")

  # Its report names the scratch path, so it is not relayed.
  if ! gitlore_compose_up "$store" "$takes" HEAD: >/dev/null; then
    printf 'gitlore: the root index could not take the lines of %s apart from root'\''s own changes, so this commit also records the moves the take staged.\n' "$names" >&2
    return 2
  fi
  if [ -f "$store/MEMORY.md" ]; then
    blob=$(git -C "$mempath" hash-object -w --no-filters -- "$store/MEMORY.md") \
      || return 1
    mode=$(git -C "$mempath" ls-tree "$base" -- MEMORY.md)
    mode=${mode%% *}
  fi

  # A scratch index on memory's own repository, read from the captured commit:
  # the commit moves HEAD and touches neither the real index nor the working
  # tree. The message is read with that index holding the captured commit, so
  # its ranges start at its gitlinks. The ref moves only from the captured
  # sha: a commit that landed meanwhile makes the move fail, and nothing is
  # recorded here. `-m`, not `-F -`: gitlore_git's lock retry cannot re-read
  # stdin.
  err=$({
    export GIT_INDEX_FILE="$scratch/index"
    git -C "$mempath" read-tree "$base" || exit 1
    # The subject always prints first, so a failure in the per-tier body is
    # cosmetic and does not abort the approved commit.
    msg=$(gitlore_bookkeeping_message "$mempath" "$names" "$takes") || :
    while IFS= read -r rec; do
      [ -n "$rec" ] || continue
      git -C "$mempath" update-index --cacheinfo "160000,${rec%% *},${rec#* }" || exit 1
    done <<<"$records"
    if [ -n "$blob" ]; then
      git -C "$mempath" update-index --cacheinfo "$mode,$blob,MEMORY.md" || exit 1
    fi
    tree=$(git -C "$mempath" write-tree) || exit 1
    new=$(gitlore_git -C "$mempath" commit-tree "$tree" -p "$base" -m "$msg") || exit 1
    # Not gitlore_git: a moved HEAD reads as "cannot lock ref", which its retry
    # would wait out. A HEAD still at the captured sha means the ref failed for
    # another reason: a lock error (a concurrent commit holding HEAD.lock while
    # it renames the ref into place) is retried on gitlore_git's schedule; any
    # other error goes to the failure branch with git's message.
    read -r -a schedule <<< "$(gitlore_git_retry_schedule)"
    i=0
    while ! uerr=$(LC_ALL=C git -C "$mempath" update-ref -m "commit: $names bookkeeping" HEAD "$new" "$base" 2>&1); do
      [ "$(git -C "$mempath" rev-parse -q --verify HEAD)" = "$base" ] || exit 3
      if gitlore_git_is_lock_error "$uerr" && [ "$i" -lt "${#schedule[@]}" ]; then
        sleep "${schedule[$i]}"
        i=$((i + 1))
      else
        printf '%s\n' "$uerr"
        exit 1
      fi
    done
  } 2>&1) || rc=$?
  case $rc in
    0) ;;
    3)
      printf 'gitlore: memory moved while the take was being recorded, so this commit also records the moves the take staged.\n' >&2
      return 2
      ;;
    *)
      local failed="gitlore: the bookkeeping commit for the moves a take staged ($names) failed, and nothing was committed."
      gitlore_say_for_agent_or_user \
        "$failed $(gitlore_see_git_message "$(gitlore_script_line commit-memory.sh)") It reads the approved summary on stdin." \
        "$failed git said:
$err" >&2
      return 1
      ;;
  esac
}
