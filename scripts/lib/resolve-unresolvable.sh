#!/usr/bin/env bash
# Unresolvable pins: a recorded commit that the repository which should hold it
# lacks, whether memory's gitlink on a tier or the parent's pin on memory. It is
# an integrity error at every level: nothing composes over it and nothing is
# recorded under it, so the pin never moves backward silently. SessionStart and
# /gitlore:resolve report it, naming the commit, the remote that lacks it, and
# the repo `.gitmodules` names when that is a different one. The remedy is per
# level: the checkout that recorded a tier gitlink publishes it with
# /gitlore:push, or /gitlore:resolve reverts the memory commit that recorded it
# when that checkout is gone; a parent pin means the memory holding it has not
# been merged upstream, which no command here changes.
# Part of lib/resolve.sh; source that, not this file.

# Print the commit memory's index records for tier $2 when this checkout of the
# tier does not hold it, and nothing otherwise. Local only: whether the remote
# holds it is the caller's fetch. The index, not HEAD, as the pin guard reads it:
# a staged gitlink is what the next memory commit records.
# Args: $1 = memory worktree path, $2 = tier path.
gitlore_tier_pin_absent() {
  local mempath="$1" tier="$2" pin
  # `git -C` into an unmaterialized submodule answers for the enclosing repo.
  [ -e "$mempath/$tier/.git" ] || return 0
  pin=$(git -C "$mempath" rev-parse -q --verify ":$tier") || return 0
  git -C "$mempath/$tier" rev-parse -q --verify "$pin^{commit}" >/dev/null && return 0
  printf '%s\n' "$pin"
}

# Print the commit memory's `origin/live` records for tier $2 when this checkout
# of the tier does not hold it, and nothing otherwise: the lost gitlink a take
# refuses, whether or not HEAD records it too. Read only when memory's HEAD and
# `live` both sit under `origin/live`, so the remedy is a fast-forward; a fork is
# the gates' to prepare. Local only: the fetches are the caller's.
# Args: $1 = memory worktree path, $2 = tier path.
gitlore_remote_pin_absent() {
  local mempath="$1" tier="$2" pin ref=refs/remotes/origin/live
  [ -e "$mempath/$tier/.git" ] || return 0
  pin=$(git -C "$mempath" rev-parse -q --verify "$ref:$tier") || return 0
  # HEAD already sits there: nothing to bring, so the revert owns the pin. A
  # HEAD behind it gets the fast-forward even when it records the pin too, since
  # a revert on the local `live` would fork it from the remote's.
  [ "$(git -C "$mempath" rev-parse HEAD)" != "$(git -C "$mempath" rev-parse "$ref")" ] || return 0
  git -C "$mempath" merge-base --is-ancestor HEAD "$ref" || return 0
  if git -C "$mempath" rev-parse -q --verify refs/heads/live >/dev/null; then
    git -C "$mempath" merge-base --is-ancestor refs/heads/live "$ref" || return 0
  fi
  git -C "$mempath/$tier" rev-parse -q --verify "$pin^{commit}" >/dev/null && return 0
  printf '%s\n' "$pin"
}

# Print the commit memory's local `live` records for tier $2 when this checkout
# of the tier does not hold it, and nothing otherwise: the lost gitlink root's
# catch-up of HEAD onto its own `live` refuses (D59), which another checkout of
# the store recorded and memory's remote never received. Read only when HEAD
# sits strictly under `live`, so the remedy is the checkout of `live`. Local
# only: the tier's fetch is the caller's.
# Args: $1 = memory worktree path, $2 = tier path.
gitlore_live_pin_absent() {
  local mempath="$1" tier="$2" pin ref=refs/heads/live
  [ -e "$mempath/$tier/.git" ] || return 0
  gitlore_live_ahead_of_head "$mempath" || return 0
  pin=$(git -C "$mempath" rev-parse -q --verify "$ref:$tier") || return 0
  git -C "$mempath/$tier" rev-parse -q --verify "$pin^{commit}" >/dev/null && return 0
  printf '%s\n' "$pin"
}

# Fetch memory's remote `live` into `origin/live`, as a take does before it
# reads it; a store with no remote has none to read, and a remote with no `live`
# yet holds nothing more. Return 1 when the fetch failed, so the remote was
# never read and `origin/live` may be stale: git's message is in
# GITLORE_FETCH_OUT.
# Args: $1 = memory worktree path.
gitlore_fetch_memory_live() {
  local rc=0
  gitlore_store_has_no_remote "$1" && return 0
  gitlore_fetch_live "$1" retry -q --no-recurse-submodules || rc=$?
  [ "$rc" -eq 0 ] || [ "$rc" -eq 2 ]
}

# The verbatim commands that bring memory's `live` and HEAD to `origin/live`,
# one `gitlore:` line each. `push .` is fast-forward checked.
# Args: $1 = memory worktree path.
gitlore_fast_forward_to_remote_lines() {
  local mempath="$1" repo
  repo=$(git rev-parse --show-toplevel)
  printf 'gitlore:   cd %q && git -C %q push -q . refs/remotes/origin/live:refs/heads/live\n' "$repo" "$mempath"
  printf 'gitlore:   cd %q && git -C %q checkout -q --detach live' "$repo" "$mempath"
}

# The verbatim command that moves memory's HEAD onto its local `live`, as one
# `gitlore:` line with no trailing newline.
# Args: $1 = memory worktree path.
gitlore_catch_up_to_live_line() {
  printf 'gitlore:   cd %q && git -C %q checkout -q --detach live' "$(git rev-parse --show-toplevel)" "$1"
}

# The verbatim command that reverts the memory commit recording tier $1's lost
# pin, as one `gitlore:` line with no trailing newline.
# Args: $1 = tier path.
gitlore_revert_pin_line() {
  printf 'gitlore:   cd %q && bash %q revert-pin %q' "$(git rev-parse --show-toplevel)" \
    "${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}/scripts/resolve.sh" "$1"
}

# The report line for tier $2, whose recorded commit $3 neither the checkout nor
# its remote holds, for channel $4. Carries the push remedy and the revert, and
# no command that needs the commit: a checkout of it or a merge that fetches it
# both fail. The urls — the tier's remote, and the one `.gitmodules` records
# when that is a different repo — are text a contributor's PR or the user's
# config chose: the `user` line shows them, their userinfo stripped, and the
# `agent` line says the user has them.
# Args: $1 = memory worktree path, $2 = tier path, $3 = the recorded commit,
# $4 = `user` or `agent`, $5 = `remote` when memory's `origin/live` ahead of
# HEAD records the commit, `live` when memory's local `live` ahead of HEAD does
# (default: memory's own index does).
gitlore_unresolvable_tier_report() {
  local mempath="$1" tier="$2" pin="$3" channel="$4" source="${5-local}" remote recorded where
  local who=memory composes="Nothing composes"
  local remedy="/gitlore:resolve reverts the memory commit that recorded it"
  remote=$(git -C "$mempath/$tier" config --get remote.origin.url || true)
  if [ -z "$remote" ]; then
    where="this checkout of the tier does not hold, and the tier has no remote"
  elif [ "$channel" = agent ]; then
    where="neither this checkout of the tier nor its remote holds (the user has the remote's url)"
  else
    where="neither this checkout of the tier nor its remote $(gitlore_url_for_display "$remote") holds"
  fi
  recorded=$(gitlore_gitmodules_url "$mempath/.gitmodules" "$tier")
  if [ -n "$recorded" ] && { [ -z "$remote" ] || ! gitlore_same_repo_url "$remote" "$recorded"; }; then
    if [ "$channel" = agent ]; then
      where="$where; $mempath/.gitmodules names a different repo for the tier (the user has its url)"
    else
      where="$where; $mempath/.gitmodules names $(gitlore_url_for_display "$recorded") for the tier, a different repo"
    fi
  fi
  case "$source" in
    remote)
      who="memory's remote"
      composes="A take of it is refused, and nothing composes"
      remedy="bring memory's live and HEAD to the remote's, then revert the memory commit that recorded it, which /gitlore:resolve does not do for you"
      ;;
    live)
      who="memory's local live, ahead of HEAD,"
      composes="Catching HEAD up onto it is refused, and nothing composes"
      remedy="bring memory's HEAD onto its live, then revert the memory commit that recorded it, which /gitlore:resolve does not do for you"
      ;;
  esac
  printf "gitlore: %s records tier '%s' at %s, a commit %s. %s over it. The checkout that recorded it publishes it with /gitlore:push; if that checkout no longer exists, %s.\n" \
    "$who" "$tier" "${pin:0:12}" "$where" "$composes" "$remedy"
}

# /gitlore:resolve's check: report every unresolvable pin under this parent on
# stderr and return 1, or return 0 when there is none. A recorded commit the
# module lacks gets one fetch of the module's `live` first, since a commit only
# its remote holds is a take's business, not an integrity error. When memory's
# own fetch fails, the verdicts that read memory's remote — the parent's pin
# and a tier pin only `origin/live` records — are withheld, not given over a
# remote never read: the caller's reachability probe reports it. A tier pin
# memory's index or local `live` records needs only the tier's fetch, and is
# reported, but with no repair, which `revert-pin` would refuse; the user gets
# git's message with it.
# Args: $1 = memory worktree path.
gitlore_resolve_check_pins() {
  local mempath="$1" tier pin found=0 revert source who step ff rc
  local ahead memfetch=ok memfetch_err="" stash pop restore refusal target
  # Saved at once: the tier fetches below overwrite GITLORE_FETCH_OUT.
  gitlore_fetch_memory_live "$mempath" || { memfetch=failed; memfetch_err=$GITLORE_FETCH_OUT; }
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    # A source whose fetch brought its commit settles nothing about the next.
    for source in local remote live; do
      [ "$source" != remote ] || [ "$memfetch" = ok ] || continue
      rc=0
      pin=$(gitlore_tier_pin_lost "$mempath" "$tier" "$source") || rc=$?
      [ "$rc" -eq 1 ] || break
    done
    [ "$rc" -ne 1 ] || continue
    # Memory's remote is ahead and records a lost pin too, this one or a later
    # one: the fast-forward leads, or the revert would fork `live` from it.
    if [ "$source" = local ] && [ "$memfetch" = ok ]; then
      ahead=$(gitlore_remote_pin_absent "$mempath" "$tier")
      [ -z "$ahead" ] || { source=remote; pin=$ahead; }
    fi
    # The index's pin carried on by a local `live` ahead of HEAD: the revert
    # refuses off `live` and the catch-up refuses onto it, so the checkout leads.
    if [ "$source" = local ] && gitlore_live_ahead_of_head "$mempath" \
      && [ "$(git -C "$mempath" rev-parse -q --verify "live:$tier" || true)" = "$pin" ]; then
      source=live
    fi
    if [ "$rc" -eq 2 ]; then
      found=1
      case "$source" in
        local) who=memory ;;
        remote) who="memory's remote" ;;
        live) who="memory's local live" ;;
      esac
      echo "gitlore: $who records tier '$tier' at ${pin:0:12}, a commit this checkout of the tier does not hold, and the fetch from the tier's remote failed, so whether the remote holds it cannot be told. Nothing composes over it; make the remote reachable, then run /gitlore:resolve again." >&2
      continue
    fi
    found=1
    if refusal=$(gitlore_staged_gitlink_refusal "$mempath" "$tier" "Nothing was changed."); then
      revert=$'\n'"$refusal"
    elif [ "$memfetch" = failed ]; then
      [ -z "$memfetch_err" ] || gitlore_say_for_agent_or_user \
        "gitlore: $(gitlore_see_git_message "$(gitlore_git_line "$mempath" fetch origin "$GITLORE_LIVE_REFSPEC")")" \
        "$memfetch_err" >&2
      memfetch_err=""
      revert=$'\n'"gitlore: fetching memory's remote 'live' failed, so no repair is printed here: revert-pin would refuse. Make memory's remote reachable, then run /gitlore:resolve again."
    else
      step="" ff="" stash="" pop="" restore=""
      target=refs/heads/live
      case "$source" in
        remote)
          target=refs/remotes/origin/live
          step="bring memory's live and HEAD to the remote's, then "
          ff="$(gitlore_fast_forward_to_remote_lines "$mempath")"$'\n'
          ;;
        live)
          step="bring memory's HEAD onto its live, then "
          ff="$(gitlore_catch_up_to_live_line "$mempath")"$'\n'
          ;;
      esac
      # The checkout of `live` refuses over memory's changes that `live`
      # touches, so they are set aside around the whole sequence, as
      # revert-pin's own uncommitted-changes remedy does.
      if [ "$source" != local ] && gitlore_memory_has_changes "$mempath"; then
        step="set memory's uncommitted changes aside, ${step}"
        gitlore_set_aside_lines "$mempath" "$target"
        stash=$GITLORE_ASIDE pop=$GITLORE_RESTORE
        [ -z "$pop" ] || restore=", then restore the changes: run the last line whether or not the ones before it went through, since the changes stay set aside until it runs"
      fi
      revert="
gitlore: once no checkout holds it, ${step}revert the memory commit that recorded it on live, keeping it in history${restore}:
${stash}${ff}$(gitlore_revert_pin_line "$tier")${pop}"
    fi
    gitlore_say_for_agent_or_user \
      "$(gitlore_unresolvable_tier_report "$mempath" "$tier" "$pin" agent "$source")$revert" \
      "$(gitlore_unresolvable_tier_report "$mempath" "$tier" "$pin" user "$source")$revert" >&2
  done < <(gitlore_tier_paths "$mempath")

  # The fetch above already brought memory's `live`, or failed and left whether
  # the remote holds the parent's pin untold.
  [ "$memfetch" = ok ] || { [ "$found" -eq 0 ]; return; }
  pin=$(gitlore_parent_pin_absent "$mempath")
  if [ -n "$pin" ]; then
    found=1
    gitlore_say_for_agent_or_user \
      "$(gitlore_unresolvable_parent_report "$mempath" "$pin" agent)" \
      "$(gitlore_unresolvable_parent_report "$mempath" "$pin" user)" >&2
  fi
  [ "$found" -eq 0 ]
}

# Print the commit memory records for tier $2 — in its index for $3 = `local`,
# in `origin/live` for `remote`, in its local `live` ahead of HEAD for `live` —
# when this checkout of the tier lacks it and, after one fetch of the tier's
# `live`, still lacks it. Returns 0 when the pin is lost, printing it; 1 when
# it is not, printing nothing, whether the checkout held it already or the fetch
# brought it; 2 when the fetch failed, printing the commit the checkout lacks.
# Args: $1 = memory worktree path, $2 = tier path, $3 = `local`, `remote` or
# `live`.
gitlore_tier_pin_lost() {
  local mempath="$1" tier="$2" source="$3" absent=gitlore_tier_pin_absent pin
  case "$source" in
    remote) absent=gitlore_remote_pin_absent ;;
    live) absent=gitlore_live_pin_absent ;;
  esac
  pin=$("$absent" "$mempath" "$tier")
  [ -n "$pin" ] || return 1
  if ! gitlore_tier_fetch_live "$mempath/$tier"; then
    printf '%s\n' "$pin"
    return 2
  fi
  pin=$("$absent" "$mempath" "$tier")
  [ -n "$pin" ] || return 1
  printf '%s\n' "$pin"
}

# Print what a take refused for uncommitted changes says instead of asking for a
# commit, when memory's `origin/live` or local `live` ahead of HEAD records a
# lost tier pin, and nothing otherwise. A memory commit there forks HEAD from
# that `live`, and no repair is printed over a fork. A pin whose tier fetch
# failed counts: the commit forks all the same, and /gitlore:resolve says which
# remote to make reachable. Memory's own fetch is the caller's.
# Args: $1 = memory worktree path.
gitlore_lost_pin_advice() {
  local mempath="$1" tier source who pin
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    for source in remote live; do
      pin=$(gitlore_tier_pin_lost "$mempath" "$tier" "$source") || :
      [ -n "$pin" ] || continue
      who="memory's remote"
      [ "$source" = remote ] || who="memory's local live"
      printf "Commit nothing in memory yet: %s records tier '%s' at %s, a commit this checkout of the tier does not hold, and a memory commit now would fork memory from it, where no repair is printed. Run /gitlore:resolve, which prints the repair, then /gitlore:merge again.\n" \
        "$who" "$tier" "${pin:0:12}"
      return 0
    done
  done < <(gitlore_tier_paths "$mempath")
}

# Fetch the remote's `live` into tier checkout $1's `origin/live`
# (`GITLORE_LIVE_REFSPEC`), giving the user git's message on a failure.
# Return 1 when the fetch failed, so the remote was never read; a tier with no
# remote, or a remote with no `live` yet, holds nothing more and returns 0.
# Args: $1 = tier checkout path.
gitlore_tier_fetch_live() {
  local tierpath="$1" rc=0
  [ -n "$(git -C "$tierpath" config --get remote.origin.url || true)" ] || return 0
  gitlore_fetch_live "$tierpath" retry -q --no-recurse-submodules || rc=$?
  [ "$rc" -ne 0 ] || return 0
  [ -z "$GITLORE_FETCH_OUT" ] || gitlore_say_for_agent_or_user \
    "gitlore: fetching 'live' from the remote of the tier at $tierpath failed. $(gitlore_see_git_message "$(gitlore_git_line "$tierpath" fetch origin "$GITLORE_LIVE_REFSPEC")")" \
    "$GITLORE_FETCH_OUT" >&2
  [ "$rc" -eq 2 ]
}
