#!/usr/bin/env bash
# revert-pin: the way out of a tier pin no repository holds once the checkout
# that recorded it is gone. Part of lib/resolve.sh; source that, not this file.

# `resolve.sh revert-pin <tier>`: revert, on memory's `live`, the memory commit
# that recorded tier $2 at a commit no repository holds. A revert and never a
# reset, so the commit stays in history and the root lines it carried go with
# it; a holder found alive afterwards sits ahead of the reverted pin, and the
# compose re-adopts its lines. Publishing the revert is /gitlore:push's.
# Returns 1 after saying why on stderr when nothing was reverted.
# Args: $1 = memory worktree path, $2 = tier path.
gitlore_revert_lost_pin() {
  local mempath="$1" tier="$2" lost rec parents head live msg paths repo root rc step ff target restore
  local conflicted unmerged commit pin next
  if [ ! -e "$mempath/$tier/.git" ]; then
    echo "gitlore: tier '$tier' is not checked out in $mempath, so whether it holds its recorded commit cannot be told; nothing was reverted." >&2
    return 1
  fi
  if gitlore_any_store_mid_merge "$mempath"; then
    echo "gitlore: a merge is prepared in the memory store or a tier; land or abort it before reverting. Nothing was reverted." >&2
    return 1
  fi
  if gitlore_staged_gitlink_refusal "$mempath" "$tier" "Nothing was reverted." >&2; then
    return 1
  fi
  # The tiers' worktrees are left out: the lost tier is checked out off the
  # commit memory records by definition, and a revert writes no tier's worktree.
  # Another tier's staged gitlink is not: the revert refuses over it.
  if gitlore_memory_has_changes "$mempath"; then
    # A commit cannot clean the tree: it yields where the take would refuse for
    # uncommitted changes, so the remedy sets the changes aside instead. The revert
    # step can still refuse on a later check, so the restore runs either way.
    repo=$(git rev-parse --show-toplevel)
    root="${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
    # Over a lost gitlink on a local `live` ahead of HEAD the revert refuses
    # until HEAD is on `live`, and that checkout refuses over the changes, so it
    # runs inside the set-aside; so does the fast-forward to a remote ahead that
    # records one. A failed fetch leaves it to the revert's report.
    step="revert" ff="" target=HEAD
    if gitlore_fetch_memory_live "$mempath" \
      && lost=$(gitlore_tier_pin_lost "$mempath" "$tier" remote) && [ -n "$lost" ]; then
      step="bring memory's live and HEAD to the remote's, revert" target=refs/remotes/origin/live
      ff="$(gitlore_fast_forward_to_remote_lines "$mempath")"$'\n'
    elif lost=$(gitlore_tier_pin_lost "$mempath" "$tier" live) && [ -n "$lost" ]; then
      step="bring HEAD onto live, revert" target=refs/heads/live
      ff="$(gitlore_catch_up_to_live_line "$mempath")"$'\n'
    fi
    gitlore_set_aside_lines "$mempath" "$target"
    restore=""
    [ -z "$GITLORE_RESTORE" ] || restore=", then restore them: run the last line whether or not the ones before it went through, since the changes stay set aside until it runs; it restores only the stash the first line made, and nothing when that line saved nothing. After a revert the restore can conflict with what the revert undoes, so review the result"
    echo "gitlore: memory has uncommitted changes, and a memory commit yields where the take would refuse for uncommitted changes (D50), so it cannot clean the tree. Set them aside, ${step}${restore}. Nothing was reverted.
${GITLORE_ASIDE}${ff}gitlore:   cd $(printf '%q' "$repo") && bash $(printf '%q' "$root/scripts/resolve.sh") revert-pin $(printf '%q' "$tier")${GITLORE_RESTORE}" >&2
    return 1
  fi
  head=$(git -C "$mempath" rev-parse HEAD)
  live=$(git -C "$mempath" rev-parse -q --verify refs/heads/live) || live=""
  if [ "$head" != "$live" ]; then
    # A lost gitlink on a local `live` ahead of HEAD is one the take's catch-up
    # refuses, so /gitlore:merge cannot be the way there: the checkout is.
    rc=0
    lost=$(gitlore_tier_pin_lost "$mempath" "$tier" live) || rc=$?
    if [ "$rc" -eq 2 ]; then
      echo "gitlore: the fetch from the remote of tier '$tier' failed, so whether it holds the commit memory's live records for the tier (${lost:0:12}) cannot be told. Make the remote reachable and run this again. Nothing was reverted." >&2
      return 1
    fi
    if [ "$rc" -eq 0 ] && [ -n "$lost" ]; then
      repo=$(git rev-parse --show-toplevel)
      root="${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
      echo "gitlore: memory's live records tier '$tier' at ${lost:0:12}, a commit no repository holds, and memory's HEAD is behind live, where /gitlore:merge refuses to move it. Bring HEAD onto live, then run revert-pin again. Nothing was reverted.
$(gitlore_catch_up_to_live_line "$mempath")
gitlore:   cd $(printf '%q' "$repo") && bash $(printf '%q' "$root/scripts/resolve.sh") revert-pin $(printf '%q' "$tier")" >&2
      return 1
    fi
    echo "gitlore: memory's HEAD is not on its live; run /gitlore:merge first. Nothing was reverted." >&2
    return 1
  fi
  # A remote ahead of `live` that records a lost gitlink: a revert here would
  # miss it, or fork `live` from it, so the way out is the fast-forward, then
  # this again. A failed fetch leaves whether the remote records one untold, and
  # `origin/live` possibly stale.
  if ! gitlore_fetch_memory_live "$mempath"; then
    [ -z "$GITLORE_FETCH_OUT" ] || printf '%s\n' "$GITLORE_FETCH_OUT" >&2
    echo "gitlore: fetching memory's remote 'live' failed, so whether the remote records tier '$tier' at a commit memory's live does not have cannot be told. git said it above. Make the remote reachable and run this again. Nothing was reverted." >&2
    return 1
  fi
  if lost=$(gitlore_tier_pin_lost "$mempath" "$tier" remote) && [ -n "$lost" ]; then
    echo "gitlore: memory's remote records tier '$tier' at ${lost:0:12}, a commit no repository holds, and memory's live is behind it. Bring memory's live and HEAD to the remote's, then run revert-pin again. Nothing was reverted.
$(gitlore_fast_forward_to_remote_lines "$mempath")" >&2
    return 1
  fi
  if ! lost=$(git -C "$mempath" rev-parse -q --verify "live:$tier"); then
    echo "gitlore: memory's live records no commit for tier '$tier'; nothing was reverted." >&2
    return 1
  fi
  if ! gitlore_tier_fetch_live "$mempath/$tier"; then
    echo "gitlore: the fetch from the remote of tier '$tier' failed, so whether it holds the commit memory records for the tier (${lost:0:12}) cannot be told. Make the remote reachable and run this again. Nothing was reverted." >&2
    return 1
  fi
  if git -C "$mempath/$tier" rev-parse -q --verify "$lost^{commit}" >/dev/null; then
    echo "gitlore: tier '$tier' holds the commit memory records for it (${lost:0:12}), so there is nothing to revert. Run /gitlore:merge." >&2
    return 1
  fi
  # The commit that first set the gitlink to the one live records, back to the
  # last commit the tier holds. With several lost pins in a row, the most recent
  # to set it is the revert of the next one, and reverting that would put the
  # next one back.
  rec=""
  while IFS= read -r commit; do
    pin=$(git -C "$mempath" rev-parse -q --verify "$commit:$tier") || break
    [ "$pin" != "$lost" ] || rec=$commit
    ! git -C "$mempath/$tier" rev-parse -q --verify "$pin^{commit}" >/dev/null || break
  done < <(git -C "$mempath" log --format=%H live -- "$tier")
  if [ -z "$rec" ]; then
    echo "gitlore: no commit on memory's live records tier '$tier' at ${lost:0:12}; nothing was reverted." >&2
    return 1
  fi
  # `rev-list --parents` prints fixed-width hex ids and nothing else, so a word
  # count carries none of the usual splitting hazard.
  parents=$(git -C "$mempath" rev-list --parents -n 1 "$rec" | wc -w | tr -d ' ')
  if [ "$parents" -ne 2 ]; then
    echo "gitlore: tier '$tier' was recorded at ${lost:0:12} by merge commit ${rec:0:12}, which this does not revert. Revert it by hand with git revert -m 1. Nothing was reverted." >&2
    return 1
  fi
  # The revert is a three-way merge: base $rec, ours HEAD, theirs $rec^. Every
  # index it touches is redone entry-wise over git's line-wise result, the
  # cleanly merged ones too: a clean line-wise revert can re-add a path a later
  # commit added elsewhere, the duplicate pointer the compose check refuses.
  rc=0
  gitlore_git -C "$mempath" revert --no-commit "$rec" >&2 || rc=$?
  if ! git -C "$mempath" rev-parse -q --verify REVERT_HEAD >/dev/null; then
    echo "gitlore: git refused the revert of memory commit ${rec:0:12}, saying why above. Nothing was reverted." >&2
    return 1
  fi
  if ! conflicted=$(gitlore_merge_indexes "$mempath" "$rec" HEAD "$rec^"); then
    echo "gitlore: the entry-wise merge of memory's indexes could not run over the revert of memory commit ${rec:0:12}." >&2
    _gitlore_revert_pin_abandon "$mempath" "$rec" ""
    return 1
  fi
  unmerged=$(git -c core.quotePath=false -C "$mempath" diff --name-only --diff-filter=U)
  if [ -n "$unmerged$conflicted" ]; then
    echo "gitlore: the revert of memory commit ${rec:0:12} conflicts with later memory commits in these files:
$(printf '%s\n%s\n' "$unmerged" "$conflicted" | sed -e '/^$/d' -e 's/^/  /' | sort -u)
A revert that needs a conflict resolved by hand is beyond revert-pin." >&2
    _gitlore_revert_pin_abandon "$mempath" "$rec" "$conflicted"
    return 1
  fi
  # --continue rather than a commit: git drops the conflict list it wrote into
  # the message, which stays its default revert message.
  if ! gitlore_git -C "$mempath" revert --continue --no-edit >&2; then
    echo "gitlore: the commit of the revert of memory commit ${rec:0:12} failed, saying why above." >&2
    _gitlore_revert_pin_abandon "$mempath" "$rec" ""
    return 1
  fi
  gitlore_git -C "$mempath" push -q . HEAD:refs/heads/live >&2
  # Every path the whole commit changed, one per line, as git prints them: a
  # newline or control character comes out in git's quoted form, so a path
  # cannot add a line of its own; UTF-8 stays unescaped. Paths are local store
  # content, so both channels get them.
  paths=$(git -c core.quotePath=false -C "$mempath" diff-tree --no-commit-id --name-only -r "$rec" | sed 's/^/  /')
  repo=$(git rev-parse --show-toplevel)
  next="Run /gitlore:push to publish the revert."
  if pin=$(git -C "$mempath" rev-parse -q --verify "live:$tier") \
    && ! git -C "$mempath/$tier" rev-parse -q --verify "$pin^{commit}" >/dev/null; then
    next="Memory now records the tier at ${pin:0:12}, a commit the tier does not hold either: run /gitlore:resolve again."
  fi
  msg="gitlore: reverted memory commit ${rec:0:12}, which recorded tier '$tier' at ${lost:0:12}, on live; the commit stays in history. $next
The reverted commit changed these paths, the revert undoes them all:
$paths
See the full diff with: cd $(printf '%q' "$repo") && git -C $(printf '%q' "$mempath") show ${rec:0:12}"
  gitlore_say_for_agent_or_user "$msg" >&2
}

# Abandon the revert of commit $2 in progress in $1, leaving memory as it was,
# and say how that went on stderr. $3 lists, one per line, the indexes the
# entry-wise merge wrote conflicted: one git merged clean holds its staged
# result under the markers, and `revert --abort` refuses over a file whose
# worktree is ahead of its index, so the staged text goes back first. An
# unmerged one the abort resets itself.
_gitlore_revert_pin_abandon() {
  local mempath="$1" rec="$2" path
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    [ -z "$(git --literal-pathspecs -C "$mempath" ls-files -u -- "$path")" ] || continue
    gitlore_git --literal-pathspecs -C "$mempath" checkout -q -- "$path" >&2 || true
  done <<EOF
$3
EOF
  if gitlore_git -C "$mempath" revert --abort >&2; then
    echo "gitlore: the revert of memory commit ${rec:0:12} was abandoned and memory is as it was." >&2
  else
    echo "gitlore: abandoning the revert of memory commit ${rec:0:12} failed, saying why above, so memory is left mid-revert." >&2
  fi
}
