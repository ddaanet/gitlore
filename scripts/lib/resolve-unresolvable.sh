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
# refuses and only the remote records. Read only when memory's HEAD and `live`
# both sit under `origin/live`, so the remedy is a fast-forward; a fork is the
# gates' to prepare. Local only: the fetches are the caller's.
# Args: $1 = memory worktree path, $2 = tier path.
gitlore_remote_pin_absent() {
  local mempath="$1" tier="$2" pin ref=refs/remotes/origin/live
  [ -e "$mempath/$tier/.git" ] || return 0
  pin=$(git -C "$mempath" rev-parse -q --verify "$ref:$tier") || return 0
  # Already recorded by memory's HEAD, which the fast-forward would move to
  # `origin/live`: nothing to bring, so the revert owns it. HEAD, not the index,
  # since a staged gitlink leaves the commit HEAD records unchanged.
  [ "$pin" != "$(git -C "$mempath" rev-parse -q --verify "HEAD:$tier" || true)" ] || return 0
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
  local mempath="$1" tier="$2" pin live ref=refs/heads/live
  [ -e "$mempath/$tier/.git" ] || return 0
  live=$(git -C "$mempath" rev-parse -q --verify "$ref") || return 0
  [ "$live" != "$(git -C "$mempath" rev-parse HEAD)" ] || return 0
  git -C "$mempath" merge-base --is-ancestor HEAD "$live" || return 0
  pin=$(git -C "$mempath" rev-parse -q --verify "$ref:$tier") || return 0
  # Already recorded here: the index check and the revert own it.
  [ "$pin" != "$(git -C "$mempath" rev-parse -q --verify ":$tier" || true)" ] || return 0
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

# Exit 0 when memory holds a change a checkout of another commit can refuse
# over: anything staged, a tier gitlink included, or a change or untracked file
# in its worktree. A tier's own worktree is left out: a checkout without
# submodule recursion never writes it.
# Args: $1 = memory worktree path.
gitlore_memory_has_changes() {
  [ -n "$(git -C "$1" status --porcelain --ignore-submodules=all)" ] \
    || ! git -C "$1" diff --cached --quiet --ignore-submodules=none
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

# The verbatim commands that set memory's changes aside before a sequence and
# restore them after it: GITLORE_ASIDE, each line ending in a newline, and
# GITLORE_RESTORE, each line opening with one. `git stash` does not see a
# staged tier gitlink: alongside other changes its index tree carries the
# gitlink, but with nothing else to save it saves nothing. It saves nothing for
# an untracked nested repository either. The stash is pushed under a message
# unique to this report and the restore pops the entry carrying it, so when the
# push saved nothing the restore pops nothing, never an older stash. A gitlink
# staged alone is unstaged instead, and restaged at the commit it was staged at;
# a checkout without submodule recursion never writes the tier's worktree.
# Args: $1 = memory worktree path, $2 = the pop subcommand (`pop` or
# `pop --index`).
gitlore_set_aside_lines() {
  local mempath="$1" pop="$2" enter mem meta path nmode nsha tag
  local unstage="" restage=""
  enter="cd $(printf '%q' "$(git rev-parse --show-toplevel)")"
  mem=$(printf '%q' "$mempath")
  if [ -n "$(git -C "$mempath" status --porcelain --ignore-submodules=all)" ]; then
    tag="gitlore-resolve-$$-$RANDOM-$(date +%s)"
    GITLORE_ASIDE="gitlore:   $enter && git -C $mem stash push -u -m $tag"$'\n'
    GITLORE_RESTORE=$'\n'"gitlore:   $enter && r=\$(git -C $mem stash list --format='%gd %gs' | grep -F $tag | cut -d' ' -f1) && { [ -z \"\$r\" ] || git -C $mem stash $pop \"\$r\"; }"
    return 0
  fi
  # Each record is `:<mode> <mode> <sha> <sha> <status>` and the path, both
  # NUL-terminated; the first carries no path, so splitting it is safe.
  while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
    read -r _ nmode _ nsha _ <<<"$meta"
    [ "$nmode" = 160000 ] || continue
    unstage="$unstage $(printf '%q' "$path")"
    restage="$restage --cacheinfo 160000,$nsha,$(printf '%q' "$path")"
  done < <(git -C "$mempath" diff-index --cached -z --ignore-submodules=none HEAD --)
  GITLORE_ASIDE="gitlore:   $enter && git -C $mem reset -q --$unstage"$'\n'
  GITLORE_RESTORE=$'\n'"gitlore:   $enter && git -C $mem update-index --add$restage"
}

# Print the commit the parent's index records for memory when the memory store
# does not hold it, and nothing otherwise. Run from the parent's root.
# Args: $1 = memory worktree path.
gitlore_parent_pin_absent() {
  local mempath="$1" pin
  pin=$(git rev-parse -q --verify ":$mempath") || return 0
  git -C "$mempath" rev-parse -q --verify "$pin^{commit}" >/dev/null && return 0
  printf '%s\n' "$pin"
}

# The report line for tier $2, whose recorded commit $3 neither the checkout nor
# its remote holds, for channel $4. Carries the push remedy and the revert, and
# no command that needs the commit: a checkout of it or a merge that fetches it
# both fail. The urls — the tier's remote, and the one `.gitmodules` records
# when that is a different repo — are text a contributor's PR or the user's
# config chose: the `user` line shows them, their userinfo stripped, and the
# `agent` line says the user has them.
# Args: $1 = memory worktree path, $2 = tier path, $3 = the recorded commit,
# $4 = `user` or `agent`, $5 = `remote` when only memory's `origin/live` records
# the commit, `live` when only memory's local `live` ahead of HEAD does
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

# The report line for the parent's pin $2 on memory, which memory's remote does
# not hold, for channel $3. No command and no url change: whether to accept
# another repo's url belongs to the multi-repo design, not to this report. The
# urls go to the `user` line only, as in the tier report. A placeholder
# .gitmodules url draws no different-repo clause: it names no repository.
# Args: $1 = memory worktree path, $2 = the recorded commit, $3 = `user` or `agent`.
gitlore_unresolvable_parent_report() {
  local mempath="$1" pin="$2" channel="$3" remote recorded where noremote=0
  remote=$(git -C "$mempath" config --get remote.origin.url || true)
  gitlore_store_has_no_remote "$mempath" && noremote=1
  if [ "$noremote" -eq 1 ]; then
    where="a commit this memory store does not hold, and memory has no remote"
  elif [ "$channel" = agent ]; then
    where="a commit memory's remote does not hold (the user has the remote's url)"
  else
    where="a commit memory's remote $(gitlore_url_for_display "$remote") does not hold"
  fi
  recorded=$(gitlore_gitmodules_url .gitmodules "$mempath")
  if [ -n "$recorded" ] && ! gitlore_is_placeholder_url "$recorded" \
    && { [ "$noremote" -eq 1 ] || ! gitlore_same_repo_url "$remote" "$recorded"; }; then
    if [ "$channel" = agent ]; then
      where="$where; .gitmodules names a different repo for memory (the user has its url)"
    else
      where="$where; .gitmodules names $(gitlore_url_for_display "$recorded") for memory, a different repo"
    fi
  fi
  printf 'gitlore: this repository records memory at %s, %s. The memory holding it has not been merged upstream, so its facts are not in this checkout.\n' \
    "${pin:0:12}" "$where"
}

# Print the url .gitmodules file $1 records for the submodule at path $2, or
# nothing. `-z` keeps a name or path with spaces in one record.
# Args: $1 = .gitmodules file, $2 = submodule path.
gitlore_gitmodules_url() {
  local file="$1" want="$2" rec key name
  # C for the function's span, since bash 3.2 ignores a locale assigned in front
  # of a builtin: a NUL-delimited `read` under a multibyte locale overshoots in
  # bash 5.0-5.3 (BP#65).
  local LC_ALL=C
  [ -f "$file" ] || return 0
  while IFS= read -r -d '' rec; do
    [ "${rec#*$'\n'}" = "$want" ] || continue
    key=${rec%%$'\n'*}
    name=${key#submodule.}
    name=${name%.path}
    git config --file "$file" --get "submodule.$name.url" || true
    return 0
  done < <(git config --file "$file" -z --get-regexp '^submodule\..*\.path$')
  return 0
}

# Exit 0 when urls $1 and $2 name one repository. By D64 `.gitmodules` records
# a GitHub repo in its https form while the module's own remote can stay on ssh,
# so both go through the same https form, then lose their userinfo — a login or
# a credential names no other repo — before a trailing `/` and `.git` are
# dropped. Any other pair compares as written.
gitlore_same_repo_url() {
  local a b
  a=$(gitlore_url_without_userinfo "$(gitlore_github_https_url "$1")" none)
  b=$(gitlore_url_without_userinfo "$(gitlore_github_https_url "$2")" none)
  a=${a%/}
  a=${a%.git}
  b=${b%/}
  b=${b%.git}
  [ "$a" = "$b" ]
}

# /gitlore:resolve's check: report every unresolvable pin under this parent on
# stderr and return 1, or return 0 when there is none. A recorded commit the
# module lacks gets one fetch of the module's `live` first, since a commit only
# its remote holds is a take's business, not an integrity error. When memory's
# own fetch fails, the verdicts that read memory's remote — the parent's pin
# and a tier pin only `origin/live` records — are withheld, not given over a
# remote never read: the caller's reachability probe reports it. A tier pin
# memory's index records needs only the tier's fetch, and stands.
# Args: $1 = memory worktree path.
gitlore_resolve_check_pins() {
  local mempath="$1" tier pin found=0 repo root revert source who step ff rc
  local memfetch=ok stash="" pop="" restore=""
  repo=$(git rev-parse --show-toplevel)
  root="${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}"
  gitlore_fetch_memory_live "$mempath" || memfetch=failed
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    rc=0
    source=local
    pin=$(gitlore_tier_pin_lost "$mempath" "$tier" local) || rc=$?
    if [ "$rc" -eq 1 ] && [ "$memfetch" = ok ]; then
      rc=0
      source=remote
      pin=$(gitlore_tier_pin_lost "$mempath" "$tier" remote) || rc=$?
    fi
    if [ "$rc" -eq 1 ]; then
      rc=0
      source=live
      pin=$(gitlore_tier_pin_lost "$mempath" "$tier" live) || rc=$?
    fi
    [ "$rc" -ne 1 ] || continue
    who=memory step="" ff="" stash="" pop="" restore=""
    case "$source" in
      remote)
        who="memory's remote"
        step="bring memory's live and HEAD to the remote's, then "
        ff="$(gitlore_fast_forward_to_remote_lines "$mempath")"$'\n'
        ;;
      live)
        who="memory's local live"
        step="bring memory's HEAD onto its live, then "
        ff="$(gitlore_catch_up_to_live_line "$mempath")"$'\n'
        ;;
    esac
    if [ "$source" != local ]; then
      # The checkout of `live` refuses over memory's changes that `live`
      # touches, so they are set aside around the whole sequence, as revert-pin's
      # own uncommitted-changes remedy does.
      if gitlore_memory_has_changes "$mempath"; then
        step="set memory's uncommitted changes aside, ${step}"
        restore=", then restore the changes: run the last line whether or not the ones before it went through, since the changes stay set aside until it runs, and review the result, since the restore can conflict with what the revert undoes"
        gitlore_set_aside_lines "$mempath" "pop --index"
        stash=$GITLORE_ASIDE pop=$GITLORE_RESTORE
      fi
    fi
    if [ "$rc" -eq 2 ]; then
      found=1
      echo "gitlore: $who records tier '$tier' at ${pin:0:12}, a commit this checkout of the tier does not hold, and the fetch from the tier's remote failed, so whether the remote holds it cannot be told. Nothing composes over it; make the remote reachable, then run /gitlore:resolve again." >&2
      continue
    fi
    [ -n "$pin" ] || continue
    found=1
    revert="gitlore: once no checkout holds it, ${step}revert the memory commit that recorded it on live, keeping it in history${restore}:
${stash}${ff}gitlore:   cd $(printf '%q' "$repo") && bash $(printf '%q' "$root/scripts/resolve.sh") revert-pin $(printf '%q' "$tier")${pop}"
    gitlore_say_for_agent_or_user \
      "$(gitlore_unresolvable_tier_report "$mempath" "$tier" "$pin" agent "$source")
$revert" \
      "$(gitlore_unresolvable_tier_report "$mempath" "$tier" "$pin" user "$source")
$revert" >&2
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
# `live`, still lacks it. Returns 1 when the
# checkout holds it, so nothing was fetched; 2 when the fetch failed, printing
# the commit the checkout lacks; 0 otherwise, printing nothing when the fetch
# brought the commit.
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
  "$absent" "$mempath" "$tier"
}

# Fetch the remote's `live` into tier checkout $1's `origin/live`
# (`GITLORE_LIVE_REFSPEC`), passing git's message through.
# Return 1 when the fetch failed, so the remote was never read; a tier with no
# remote, or a remote with no `live` yet, holds nothing more and returns 0.
# Args: $1 = tier checkout path.
gitlore_tier_fetch_live() {
  local tierpath="$1" rc=0
  [ -n "$(git -C "$tierpath" config --get remote.origin.url || true)" ] || return 0
  gitlore_fetch_live "$tierpath" retry -q --no-recurse-submodules || rc=$?
  [ "$rc" -ne 0 ] || return 0
  [ -z "$GITLORE_FETCH_OUT" ] || printf '%s\n' "$GITLORE_FETCH_OUT" >&2
  [ "$rc" -eq 2 ]
}
