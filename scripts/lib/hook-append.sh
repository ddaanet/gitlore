#!/usr/bin/env bash
# The gitlore wiring appended to a user's existing pre-push hook, shared by
# wire-direct.sh and wire-husky.sh. Sourced, never executed.
#
# A user's hook body that reads stdin (a `while read` loop over the pushed refs)
# drains git's ref lines before the appended gitlore line runs, and the wrapper
# then sees none, so its pin and url checks skip. The block inserted at the top
# saves stdin to a temp file and opens it twice: on fd 0 for the user's body and
# on fd 9 for the gitlore line. Two opens, not a dup — a dup shares the file
# offset, so the body's reads would drain fd 9 as well. The file is removed as
# soon as both are open, so no temp file survives the hook. POSIX sh: husky runs
# the file as `sh -e`, and a hand-rolled hook may be dash.

# Inserts the stdin block right after a first-line `#!` (at the top when there
# is none) and appends the managed exec line reading fd 9. Rewrites the file in
# place, which keeps its mode.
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
  printf '%s%s%s\n# gitlore: managed\n%s <&9 9<&-\n' \
    "$head" "$GITLORE_HOOK_STDIN_BLOCK" "$body" "$GITLORE_PRE_PUSH_EXEC" > "$f"
}

# shellcheck disable=SC2016  # $(...) and $@ are literal; the hook expands them
GITLORE_PRE_PUSH_EXEC='exec "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"'

# shellcheck disable=SC2016  # literal hook text; the hook expands it
GITLORE_HOOK_STDIN_BLOCK='# gitlore: managed (keeps git'"'"'s stdin for the gitlore line at the end)
gitlore_stdin=$(mktemp "${TMPDIR:-/tmp}/gitlore-stdin.XXXXXX") || exit 1
cat > "$gitlore_stdin" || { rm -f "$gitlore_stdin"; exit 1; }
exec <"$gitlore_stdin" 9<"$gitlore_stdin"
rm -f "$gitlore_stdin"
unset gitlore_stdin
'
