#!/usr/bin/env bash
# One store's push and what it published: the push itself, the record of its
# result, and whether the store's gitdir can take the refs that follow.
# Part of lib/resolve.sh; source that, not this file.

# Start this run's push record: a fresh file named by GITLORE_PUSH_RECORD,
# removed when the script exits. Every entry point that reaches
# gitlore_push_live calls this first. Call it bare: in a `$(...)` the trap fires
# with the subshell. Its EXIT trap replaces any the caller owns, so a caller
# with its own removes the record there instead.
gitlore_start_push_record() {
  GITLORE_PUSH_RECORD=$(mktemp "${TMPDIR:-/tmp}/gitlore-pushed.XXXXXX")
  trap 'rm -f "$GITLORE_PUSH_RECORD"' EXIT
}

# Push a commit of store $1 to its origin's `live`: the sha $2 names, `live`'s
# when it names none (a tier's push; memory's sends its HEAD). The push names a
# sha, not the branch: `live` is shared by every worktree of the store and can
# advance during the push, and the remote, the record and `origin/live` must
# name one commit.
# On success, record what the remote took
# and set the store's `origin/live` to it: an origin `submodule sync` made has
# no fetch refspec, so the push moves no tracking ref, and the ancestry checks
# would read the store as unpublished. A store whose gitdir is read-only keeps
# its stale `origin/live`, so the record is what says a publish happened.
# Without `-q`: it drops the porcelain status line of a successful push.
# Prints git's output on failure, for the caller's `$(...)` capture.
# Args: $1 = store worktree path, $2 = the sha to send (default: `live`'s).
gitlore_push_live() {
  local store="$1" out new="${2-}"
  # A store with no `live` leaves `new` empty; the source is then the name, and
  # the push fails and says so.
  [ -n "$new" ] || new=$(git -C "$store" rev-parse -q --verify refs/heads/live) || new=""
  if out=$(gitlore_git -C "$store" push --porcelain origin "${new:-live}:refs/heads/live" 2>&1); then
    gitlore_record_push "$store" "$new" "$out"
    if gitlore_store_writable "$store"; then
      git -C "$store" update-ref refs/remotes/origin/live "$new"
    fi
    return 0
  fi
  printf '%s\n' "$out"
  return 1
}

# Append "<old> <new> <store path>" to the file GITLORE_PUSH_RECORD names, for
# one successful push: <old> is the remote's tip before it, "-" for a branch it
# created, <new> itself when the remote was up to date. A file, since tier
# pushes run inside `$(...)`. The path goes last and may contain spaces.
# Args: $1 = store, $2 = the sha pushed, $3 = `git push --porcelain` output.
gitlore_record_push() {
  local store="$1" new="$2" flag refs summary old
  while IFS=$'\t' read -r flag refs summary; do
    case "$refs" in *:refs/heads/live) ;; *) continue ;; esac
    case "$flag" in
      "=") old="$new" ;;
      "*") old="-" ;;
      *) old=$(git -C "$store" rev-parse --verify "${summary%%..*}^{commit}") ;;
    esac
    printf '%s %s %s\n' "$old" "$new" "$store" >> "$GITLORE_PUSH_RECORD"
  done <<<"$3"
}

# Print "<old> <new>" for what this run's pushes took store $1's remote from and
# to, across every push of it; nothing when none succeeded.
# Args: $1 = store, spelled as it was pushed.
gitlore_pushed_range() {
  local line rest first="" last=""
  while IFS= read -r line; do
    rest=${line#* }
    [ "${rest#* }" = "$1" ] || continue
    [ -n "$first" ] || first=${line%% *}
    last=${rest%% *}
  done < "$GITLORE_PUSH_RECORD"
  [ -z "$first" ] || printf '%s %s\n' "$first" "$last"
}

# Whether store $1's refs and FETCH_HEAD can be written. A command sandbox can
# mount the gitdir read-only while the remote stays writable; a fetch or
# update-ref there fails with git's error and changes nothing.
# Args: $1 = store worktree path.
gitlore_store_writable() {
  local dir
  dir=$(git -C "$1" rev-parse --git-common-dir) || return 1
  # Relative output is relative to the store, not to this process's cwd.
  case "$dir" in /*) ;; *) dir="$1/$dir" ;; esac
  [ -w "$dir" ]
}
