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
  [ -z "${CLAUDECODE:-}" ] || gitlore_save_git_output "$1"
}

# A fragment that follows a caller's message, so the message is stated once: the
# agent reads where git's output was saved, the user reads the output.
# Args: $1 = git's output, $2 = what separates it from "git said:" in the user's
# text, a space by default.
gitlore_git_said() {
  gitlore_say_for_agent_or_user "$(gitlore_git_output_ref "$1")" "git said:${2- }$1"
}

# The same sentence whoever runs the script, for a hook that writes the user's
# and the agent's text in one output.
# The userinfo of a `scheme://` url is dropped, up to an `@` with no `/` before
# it: git prints it when it cannot read a password (`https://TOKEN@host`), and
# the agent reads the file. LC_ALL=C because git's output can hold any byte.
# Args: $1 = git's full output.
gitlore_save_git_output() {
  local file
  if file=$(mktemp "${TMPDIR:-/tmp}/gitlore-git.XXXXXX") && printf '%s\n' "$1" | LC_ALL=C sed -E 's|(://)[^/[:space:]]*@|\1|g' > "$file"; then
    printf "Git's full output is in %s." "$file"
  else
    printf "Git's full output could not be saved."
  fi
}
