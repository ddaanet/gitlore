#!/usr/bin/env bash
# The gitlore wiring appended to a user's existing pre-push hook, shared by
# wire-direct.sh and wire-husky.sh. Sourced, never executed.
#
# A user's hook body that reads stdin (a `while read` loop over the pushed refs)
# drains git's ref lines before the appended gitlore line runs, and the wrapper
# then sees none, so its pin and url checks skip. The block inserted at the top
# saves stdin to a temp file, keeps its path in $gitlore_stdin and reopens it on
# fd 0 for the user's body; the gitlore line reopens it again, removes it and
# execs the wrapper. A path, not a spare fd: a body may reopen or close any fd
# (`exec 9>lockfile; flock 9`), and the wrapper would read whatever it found
# there. An EXIT trap removes the file when the body exits before the gitlore
# line; the final `exec` runs no trap, so the line removes it itself.
# Residual: a body that changes $gitlore_stdin, deletes the file, or replaces
# the EXIT trap and then exits early is not covered. POSIX sh: husky
# runs the file as `sh -e`, and a hand-rolled hook may be dash.

# Inserts the stdin block right after a first-line `#!` (at the top when there
# is none) and appends the managed line that reopens the saved file, removes it
# and execs the wrapper. Rewrites the file in place, which keeps its mode.
# Args: $1 = existing hook file.
gitlore_hook_append_pre_push() {
  local f="$1" content head="" body nl='
'
  # The trailing `x` keeps command substitution from eating a final newline.
  content=$(cat "$f"; printf x)
  content=${content%x}
  body=$content
  case $content in
    '#!'*"$nl"*) head=${content%%"$nl"*}$nl; body=${content#*"$nl"} ;;
    '#!'*) head=$content$nl; body="" ;;
  esac
  # shellcheck disable=SC2016  # literal hook text; the hook expands it
  printf '%s%s%s\n# gitlore: managed\n%s %s\n' \
    "$head" "$GITLORE_HOOK_STDIN_BLOCK" "$body" \
    'exec <"$gitlore_stdin" && rm -f "$gitlore_stdin" &&' \
    "$GITLORE_PRE_PUSH_EXEC" > "$f"
}

# Succeeds when the hook body has a non-comment line whose first token is
# `exec`: a gitlore line appended after it would never run (D25). A heuristic,
# not a shell parse. Args: $1 = existing hook file.
gitlore_hook_execs() {
  grep -qE '^[[:space:]]*exec([[:space:]]|$)' "$1"
}

# Prints the D25 refusal for an existing hook that execs: the file, and the
# line to interpose by hand. The caller exits 1. Args: $1 = hook file.
gitlore_hook_refuse_exec() {
  {
    echo "gitlore: '$1' already contains an 'exec' — appending would be unreachable dead code."
    echo "Interpose the gitlore line before that exec yourself (or drop 'exec' there and chain '|| exit 1'), then re-run /gitlore:install:"
    echo
    echo "  exec \"\$(git rev-parse --git-common-dir)/gitlore-pre-push\" \"\$@\""
  } >&2
}

# shellcheck disable=SC2016  # $(...) and $@ are literal; the hook expands them
GITLORE_PRE_PUSH_EXEC='exec "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"'

# shellcheck disable=SC2016  # literal hook text; the hook expands it
GITLORE_HOOK_STDIN_BLOCK='# gitlore: managed (keeps git'"'"'s stdin for the gitlore line at the end)
gitlore_stdin=$(mktemp "${TMPDIR:-/tmp}/gitlore-stdin.XXXXXX") || exit 1
cat > "$gitlore_stdin" || { rm -f "$gitlore_stdin"; exit 1; }
trap '\''rm -f "$gitlore_stdin"'\'' EXIT
exec <"$gitlore_stdin"
'
