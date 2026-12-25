#!/usr/bin/env bash
# Branch a message based on whether we're being run inside a Claude Code session.

# Args: $1 = agent-targeted text; $2 = user-targeted text, $1 when absent.
# Output goes to stdout for easy capture in tests. Hook scripts redirect to stderr
# at the call site when failing.
gitlore_say_for_agent_or_user() {
  local agent_msg="$1"
  local user_msg="${2-$1}"
  if [ -n "${CLAUDECODE:-}" ]; then
    printf '%s\n' "$agent_msg"
  else
    printf '%s\n' "$user_msg"
  fi
}

# git's own error text can carry text a remote chose, so a report built on it
# goes to the user only. The agent's arm holds this sentence in its place.
# Args: $1 = a command line that shows git's message.
gitlore_see_git_message() {
  printf "The user can see git's message by running \`%s\` in their own terminal." "$1"
}

# A `git` command line over the store $1, runnable from any directory.
# Args: $1 = a directory, $2... = git's arguments.
gitlore_git_line() {
  local dir
  dir=$(CDPATH='' cd -- "$1" && pwd) || dir="$1"
  shift
  printf 'git -C %q' "$dir"
  printf ' %q' "$@"
}

# The command line that runs gitlore script $1 again from this repository.
# Args: $1 = a file name under scripts/.
gitlore_script_line() {
  printf 'cd %q && bash %q' "$(git rev-parse --show-toplevel)" \
    "${PLUGIN_ROOT:-${CLAUDE_PLUGIN_ROOT:-}}/scripts/$1"
}
