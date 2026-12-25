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

# git's error output can carry a hint an agent takes as an instruction, such as
# a lock error's advice to remove the lock file by hand. So the agent's arm of a
# report holds this sentence in its place, naming a file that holds the output.
# Prints nothing and saves nothing when the user's arm is the one shown.
# Args: $1 = git's full output.
gitlore_git_output_ref() {
  local file
  [ -n "${CLAUDECODE:-}" ] || return 0
  if file=$(mktemp "${TMPDIR:-/tmp}/gitlore-git.XXXXXX") && printf '%s\n' "$1" > "$file"; then
    printf "Git's full output is in %s." "$file"
  else
    printf "Git's full output could not be saved."
  fi
}
