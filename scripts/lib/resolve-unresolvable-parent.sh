#!/usr/bin/env bash
# The parent's pin on memory when memory's store does not hold it: the check
# that finds it, the report line for it, and the `.gitmodules` url helpers the
# report shares with the tier report in resolve-unresolvable.sh.
# Part of lib/resolve.sh; source that, not this file.

# Print the commit the parent's index records for memory when the memory store
# does not hold it, and nothing otherwise. Run from the parent's root.
# Args: $1 = memory worktree path.
gitlore_parent_pin_absent() {
  local mempath="$1" pin
  pin=$(git rev-parse -q --verify ":$mempath") || return 0
  git -C "$mempath" rev-parse -q --verify "$pin^{commit}" >/dev/null && return 0
  printf '%s\n' "$pin"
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
