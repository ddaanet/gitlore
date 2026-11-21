#!/usr/bin/env bash
# Commit the memory store and its dirty tiers from the sectioned summary, and
# fast-forward each committed store's local `live`: the FR11 commit path,
# including the compose check and the pin guard. It never prepares or takes a
# merge; a `live` that cannot fast-forward is reported.
# Part of lib/resolve.sh; source that, not this file.

# Say that a store has forked from its local `live` after a commit. Not an
# error: the commit stands and the next act is named. $1 = the store's label.
gitlore_report_forked() {
  local label="$1"
  printf 'gitlore: %s committed. Local live has diverged. Run /gitlore:merge to reconcile them, or /gitlore:push to reconcile and publish.\n' "$label" >&2
}

# Fast-forward a store's local `live` to its HEAD. Returns 0 when live advanced,
# was already there, or cannot fast-forward because the two have forked (reported
# by gitlore_report_forked). Returns 1 when the store is behind its own live, or
# the update fails for a reason other than divergence.
# Args: $1 = store worktree, $2 = label for messages, $3 = tier name ("" for memory).
gitlore_advance_live() {
  local store="$1" label="$2" tier="${3-}" push_err live head
  gitlore_ensure_live "$store" || return 1
  live=$(git -C "$store" rev-parse live)
  head=$(git -C "$store" rev-parse HEAD)
  [ "$head" = "$live" ] && return 0
  # Capture, don't discard: a failure for any reason other than divergence (a
  # ref lock, a corrupt object) must not be read as a fork.
  if push_err=$(gitlore_git -C "$store" push -q . HEAD:live 2>&1); then
    return 0
  fi
  case "$push_err" in
    *"(fetch first)"*|*"(non-fast-forward)"*) ;;
    *)
      gitlore_say_for_agent_or_user \
        "gitlore: $label could not advance its local 'live', and not because of divergence. git said:
$push_err" \
        "gitlore: $label could not advance its local 'live'. git said:
$push_err" >&2
      return 1
      ;;
  esac
  case "$(gitlore_classify_refusal "$store" HEAD live)" in
    diverged)
      gitlore_report_forked "$label"
      return 0
      ;;
    behind)
      # HEAD behind its own live: a checkout or take owns that, not a commit.
      gitlore_check_head_live_agree "$store" "$label" "$tier" || true
      return 1
      ;;
  esac
  gitlore_say_for_agent_or_user \
    "gitlore: $label could not advance its local 'live', though neither side has diverged. git said:
$push_err" \
    "gitlore: $label could not advance its local 'live'. git said:
$push_err" >&2
  return 1
}

# Make a store's missing local `live` from HEAD, as SessionStart does for
# memory: `submodule update --init` creates no branch, so a tier in any checkout
# but the one that mounted it has none, and HEAD is the commit memory records.
# Never from `origin/live`, which may be ahead of it. Args: $1 = store worktree.
gitlore_ensure_live() {
  git -C "$1" show-ref --verify --quiet refs/heads/live && return 0
  gitlore_git -C "$1" branch live HEAD
}

# Whether the staged MEMORY.md of the memory worktree $1 changes a link into the
# tier $2. Captured rather than `grep -q`: an early exit would SIGPIPE the diff
# under the caller's pipefail.
# Args: $1 = memory worktree, $2 = tier name.
gitlore_staged_index_links_into() {
  local hits
  hits=$(git -C "$1" diff --cached -U0 -- MEMORY.md | grep -E '^[-+]' | grep -vE '^(\+\+\+|---) ' | grep -F -- "]($2/" || true)
  [ -n "$hits" ]
}

# Commit the memory store's own changes: every change left after the tiers
# committed, staged with `add -A` so the moved tier gitlinks ride along, a
# yielded tier's excepted, which stays where root records it. Under a
# `== memory ==` section that section is the message; with none, the commit is
# the canned index commit naming the tiers whose pointers it carries.
# Returns 1 on a failed stage or commit. Args: $1 = memory worktree, $2 =
# summary, $3 = the yielded tiers, one per line.
gitlore_commit_root() {
  local mempath="$1" summary="$2" yielded="$3" tier body names="" canned
  local pathspec=(.)
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    pathspec+=(":(exclude,literal)$tier")
  done <<<"$yielded"
  # Checked explicitly, for the same reason as the tier loop: a caller that
  # tests this function's status suspends errexit.
  gitlore_git -C "$mempath" add -A -- "${pathspec[@]}" || return 1
  # Nothing staged: a store whose only change was a tier already committed, with
  # no pointer left to record. Nothing to commit is not a failure.
  if git -C "$mempath" diff --cached --quiet; then
    return 0
  fi
  body=$(gitlore_summary_section "$summary" memory)
  if [ -n "${body//[[:space:]]/}" ]; then
    gitlore_git -C "$mempath" commit -q -m "$body" || return 1
    return 0
  fi
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    if [ -n "$(git -C "$mempath" diff --cached --name-only -- "$tier")" ] \
      || gitlore_staged_index_links_into "$mempath" "$tier"; then
      names="${names:+$names, }$tier"
    fi
  done < <(gitlore_tier_paths "$mempath")
  canned="Index lines${names:+ from $names}"
  gitlore_git -C "$mempath" commit -q -m "$canned" || return 1
}

# Commit the memory store and its dirty tiers from the summary, then advance each
# committed store's local `live`. The caller has checked the summary's sections
# and that something has changes.
# A tier the pin guard yields (gitlore_pin_yield_tiers) is left where root
# records it, and each one is named with /gitlore:merge as the next step.
# Returns 0 on success. Returns 1 after emitting a directive when a stale merge
# state is present, the compose or pin guard refuses, or a commit or a
# fast-forward fails for a reason other than divergence.
# Args: $1 = memory worktree path, $2 = the summary text, $3 = 1 when root
# holds changes beyond the ones that only carry a tier's (commit-memory.sh's
# root_content), which is when a take's staged moves land apart (D88).
gitlore_sync_memory_to_live() {
  local mempath="$1" summary="$2" root_content="${3:-0}"

  # Stale merge-state precheck: never commit on top of a half-finished merge.
  gitlore_guard_stale_merge_state "$mempath" || return 1

  local tier
  # A tier holding a prepared merge makes memory dirty by construction, so every
  # tier gets its stale-merge guard before the first write into any of them.
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    # `git -C` into an unmaterialized submodule walks up to the enclosing repo.
    [ -e "$mempath/$tier/.git" ] || continue
    gitlore_guard_stale_merge_state "$mempath/$tier" || return 1
  done < <(gitlore_tier_paths "$mempath")

  # The `add -A` below records each tier where it stands, so a tier off its pin
  # aborts here instead. One ahead of it holds lines the root index has not
  # taken, which the `add -A` would record uncomposed, so the refusal names the
  # take, which composes them into the root index and records the gitlink.
  # Where the take would refuse for uncommitted changes, in the memory root or
  # in a mounted tier (gitlore_take_refused), the guard yields instead, and the
  # tiers it yields are read here, before any tier commit moves a tier off its
  # pin, and kept out of the `add -A`.
  # The declaration stays on its own line: folded into `local pin_problems=$(…)`
  # the status read is `local`'s, always 0, and the refusal is swallowed.
  local pin_problems yielded
  if ! pin_problems=$(gitlore_compose_check_pins "$mempath"); then
    local pin_header="gitlore: a tier was moved off the commit the memory store records for it, so the commit was aborted rather than record the move:
$pin_problems"
    # The agent arm names no remedy of its own: every branch of
    # gitlore_compose_check_pins already printed the one its cause takes, and
    # $pin_problems can carry several tiers with different causes.
    gitlore_say_for_agent_or_user \
      "$pin_header
gitlore: Follow the remedy on each line above, then retry the commit." \
      "$pin_header
gitlore: Open this project in Claude Code and ask it to repair the memory store, then retry." >&2
    return 1
  fi
  yielded=$(gitlore_pin_yield_tiers "$mempath")

  # The commit writes no index: a store whose indexes a compose pass would
  # change aborts, so composition has landed (gitlore-compose, or a batch)
  # before the tiers' gitlinks move.
  local compose_result compose_rc=0
  compose_result=$(gitlore_compose_pending "$mempath") || compose_rc=$?
  case "$compose_rc" in
    0)
      if [ -n "$compose_result" ]; then
        gitlore_say_compose_pending "$compose_result" >&2
        return 1
      fi
      ;;
    1)
      # A refusal writes nothing (D31, D36): projecting root's older text over
      # an unadopted carrier would destroy approved upstream facts. The commit
      # aborts only on a problem it would publish: a rule 1, 4 or 6 problem in
      # root's MEMORY.md or a tier carrier, when that file has uncommitted
      # changes. The same problems in a file with none report and let the commit
      # go ahead.
      local refusal="gitlore: tier composition refused — the memory indexes were left untouched:
$compose_result"
      # A status read that fails aborts rather than reading as a clean index.
      local abort_files="" index_status
      if printf '%s\n' "$compose_result" \
        | gitlore_compose_problems_in "$mempath/MEMORY.md" >/dev/null; then
        index_status=$(git -C "$mempath" status --porcelain -- MEMORY.md) \
          || { gitlore_say_unreadable_index_status "$mempath/MEMORY.md" "$refusal"
               return 1; }
        [ -z "$index_status" ] || abort_files="$mempath/MEMORY.md"
      fi
      while IFS= read -r tier; do
        [ -n "$tier" ] || continue
        [ -e "$mempath/$tier/.git" ] || continue
        printf '%s\n' "$compose_result" \
          | gitlore_compose_problems_in "$mempath/$tier/MEMORY.md" >/dev/null \
          || continue
        index_status=$(git -C "$mempath/$tier" status --porcelain -- MEMORY.md) \
          || { gitlore_say_unreadable_index_status "$mempath/$tier/MEMORY.md" "$refusal"
               return 1; }
        [ -z "$index_status" ] \
          || abort_files="${abort_files:+$abort_files
}$mempath/$tier/MEMORY.md"
      done < <(gitlore_tier_paths "$mempath")
      if [ -n "$abort_files" ]; then
        gitlore_say_for_agent_or_user \
          "$refusal
gitlore: the commit was aborted because a problem is in an index file this commit changes — committing would publish it. The changed index files with problems:
$abort_files
Fix them by editing the lines above that name those files, then retry the commit." \
          "$refusal
gitlore: the commit was aborted because a problem is in an index file this commit changes. Open this project in Claude Code and ask it to repair the memory store, then retry." >&2
        return 1
      fi
      gitlore_say_for_agent_or_user \
        "$refusal
gitlore: the commit went ahead with the memory indexes as they stand. Fix the problems above by hand. This commit also stages each tier at the commit its worktree is on now${yielded:+, except one named below as left unrecorded}." \
        "$refusal
gitlore: the commit went ahead with the memory indexes as they stand. Open this project in Claude Code and ask it to repair the memory store." >&2
      ;;
    *)
      # Status 2: an index could not be read, so what a pass would change is
      # unknown. Nothing is written by the check, and nothing is committed.
      local unknown="gitlore: tier composition could not be checked, so what it would change is unknown:
$compose_result"
      gitlore_say_for_agent_or_user \
        "$unknown
gitlore: the commit was aborted rather than commit a memory store in an unknown state. Investigate that path (permissions, a missing file), then retry the commit." \
        "$unknown
gitlore: the commit was aborted rather than commit a memory store in an unknown state. Open this project in Claude Code and ask it to repair the memory store, then retry." >&2
      return 1
      ;;
  esac

  # A take's staged records land on their own first, before any tier commit
  # stages a gitlink of this run's, so the approved commit holds only root's
  # own changes and the moves this run makes. A root holding nothing else
  # keeps them: its commit is the section drafted for exactly those, or the
  # canned commit naming the tiers.
  if [ "$root_content" = 1 ]; then
    gitlore_commit_staged_takes "$mempath" "$yielded" || return 1
  fi

  # Tiers first: a tier commit moves its gitlink, and the root commit records
  # that move. Reversing the order would pin the tier SHA from before the commit.
  gitlore_sync_tiers_to_live "$mempath" "$summary" "$yielded" || return 1
  gitlore_commit_root "$mempath" "$summary" "$yielded" || return 1
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    printf "gitlore: tier '%s' is checked out off the commit the memory store records for it, so this commit recorded root's own changes and left the tier unrecorded. Run /gitlore:merge next, which takes the tier and records it.\n" "$tier" >&2
  done <<<"$yielded"
  gitlore_advance_live "$mempath" memory || return 1
  return 0
}

# Land the tier moves a take staged on a root holding other work
# (take-and-compose.md, step 4) in the take's own canned bookkeeping commit,
# ahead of the approved commit (D88): every tier, the yielded excepted, whose
# staged gitlink strictly descends the one HEAD records and is where the tier
# sits. Root's MEMORY.md is composed up for those tiers alone against HEAD, in a
# scratch store borrowing memory's objects, and the commit is made through a
# scratch index, so root's working tree and index stay as they are and the
# approved commit records the rest. A compose that cannot settle the take alone
# (a refusal, a chunk) commits nothing here, and the moves ride the approved
# commit, as the printed line says.
# Args: $1 = memory worktree, $2 = the yielded tiers, one per line. Returns 1
# after git's message when the bookkeeping commit fails.
gitlore_commit_staged_takes() {
  local mempath="$1" yielded="$2" tier pin staged takes="" records="" names=""
  local abs objects scratch store f rc=0 blob="" mode="" err
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    [ -e "$mempath/$tier/.git" ] || continue
    ! grep -Fqx -- "$tier" <<<"$yielded" || continue
    # `-q --verify` is silent on the expected misses: a tier HEAD does not
    # record yet (mid-mount), and no stage-0 entry.
    pin=$(git -C "$mempath" rev-parse -q --verify "HEAD:$tier") || continue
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
  store="$scratch/store"
  # The scratch store is memory at HEAD: its files the compose reads, its tiers
  # linked to the real ones, and HEAD readable through memory's objects.
  if ! { git init -q "$store" \
      && printf '%s\n' "$objects" > "$store/.git/objects/info/alternates" \
      && git -C "$store" update-ref HEAD "$(git -C "$mempath" rev-parse HEAD)"; }; then
    rm -rf "$scratch"
    return 1
  fi
  for f in MEMORY.md .gitmodules .gitlore-tiers; do
    git -C "$mempath" rev-parse -q --verify "HEAD:$f" >/dev/null || continue
    git -C "$mempath" cat-file blob "HEAD:$f" > "$store/$f" || { rm -rf "$scratch"; return 1; }
  done
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    [ -e "$abs/$tier/.git" ] || continue
    if ! { mkdir -p "$(dirname -- "$store/$tier")" && ln -s "$abs/$tier" "$store/$tier"; }; then
      rm -rf "$scratch"
      return 1
    fi
  done < <(gitlore_tier_paths "$store")

  # Its report names the scratch path, so it is not relayed.
  gitlore_compose_up "$store" "$takes" HEAD: >/dev/null || rc=$?
  if [ "$rc" -ne 0 ]; then
    rm -rf "$scratch"
    printf 'gitlore: the root index could not take the lines of %s apart from root'\''s own changes, so this commit also records the moves the take staged.\n' "$names" >&2
    return 0
  fi
  if [ -f "$store/MEMORY.md" ]; then
    blob=$(git -C "$mempath" hash-object -w --no-filters -- "$store/MEMORY.md") \
      || { rm -rf "$scratch"; return 1; }
    mode=$(git -C "$mempath" ls-tree HEAD -- MEMORY.md)
    mode=${mode%% *}
  fi

  # A scratch index on memory's own repository: the commit moves HEAD and
  # touches neither the real index nor the working tree. The message is read
  # with that index holding HEAD, so its ranges start at HEAD's gitlinks.
  # `-m`, not `-F -`: gitlore_git's lock retry cannot re-read stdin.
  if ! err=$({
    export GIT_INDEX_FILE="$scratch/index"
    git -C "$mempath" read-tree HEAD || exit 1
    msg=$(gitlore_bookkeeping_message "$mempath" "$names" "$takes") || :
    while IFS= read -r rec; do
      [ -n "$rec" ] || continue
      git -C "$mempath" update-index --cacheinfo "160000,${rec%% *},${rec#* }" || exit 1
    done <<<"$records"
    if [ -n "$blob" ]; then
      git -C "$mempath" update-index --cacheinfo "$mode,$blob,MEMORY.md" || exit 1
    fi
    gitlore_git -C "$mempath" commit -q -m "$msg" || exit 1
  } 2>&1); then
    rm -rf "$scratch"
    printf 'gitlore: the bookkeeping commit for the moves a take staged (%s) failed, and nothing was committed. git said:\n%s\n' "$names" "$err" >&2
    return 1
  fi
  rm -rf "$scratch"
  gitlore_advance_live "$mempath" memory || return 1
  printf 'gitlore: memory — recorded %s, which a take staged, in its own bookkeeping commit ahead of this one.\n' "$names" >&2
}

# Stage the memory gitlink into the superproject index (D58) when this run moved
# memory HEAD. A no-op run stages nothing. The staging is skipped during a replay
# (rebase, cherry-pick, revert): a replayed commit must keep the pointer it
# recorded, and the memory worktree does not move when the parent's HEAD does.
# Args: $1 = memory worktree path.
gitlore_stage_memory_pointer() {
  local mempath="$1" super top rel p name op err
  super=$(git -C "$mempath" rev-parse --show-superproject-working-tree)
  [ -n "$super" ] || return 0
  top=$(git -C "$mempath" rev-parse --show-toplevel)
  rel="${top#"$super"/}"
  # Marker list: path:operation. A merge is deliberately absent — it is authored now.
  for marker in rebase-merge:rebase rebase-apply:rebase \
                CHERRY_PICK_HEAD:cherry-pick REVERT_HEAD:revert; do
    name="${marker%%:*}"
    p=$(git -C "$super" rev-parse --git-path "$name")
    case "$p" in /*) ;; *) p="$super/$p" ;; esac
    if [ -e "$p" ]; then
      op="${marker##*:}"
      echo "gitlore: $op in progress — skipping the staging of the memory pointer; stage it yourself once the $op is done." >&2
      return 0
    fi
  done
  if ! err=$(git -C "$super" add -- "$rel" 2>&1); then
    echo "gitlore: memory was committed, but its pointer could not be staged in the parent (git: $err). The pointer floats until you stage it." >&2
  fi
}
