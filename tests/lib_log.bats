#!/usr/bin/env bats

load helpers/setup

@test "gitlore_say_for_agent_or_user prints agent text when CLAUDECODE set" {
  CLAUDECODE=1 run gitlore_say_for_agent_or_user "AGENT MESSAGE" "USER MESSAGE"
  [ "$status" -eq 0 ]
  [ "$output" = "AGENT MESSAGE" ]
}

@test "gitlore_say_for_agent_or_user prints user text when CLAUDECODE unset" {
  unset CLAUDECODE
  run gitlore_say_for_agent_or_user "AGENT MESSAGE" "USER MESSAGE"
  [ "$status" -eq 0 ]
  [ "$output" = "USER MESSAGE" ]
}

# `bash -u` so the absent second argument is read under nounset, as the scripts
# that source log.sh read it.
@test "gitlore_say_for_agent_or_user gives one argument to the user too" {
  unset CLAUDECODE
  run bash -uc 'source "$1/scripts/lib/log.sh"; gitlore_say_for_agent_or_user "ONE MESSAGE"' _ "$PLUGIN_ROOT"
  [ "$status" -eq 0 ]
  [ "$output" = "ONE MESSAGE" ]
}

@test "gitlore_say_for_agent_or_user keeps an empty user text empty" {
  unset CLAUDECODE
  run gitlore_say_for_agent_or_user "AGENT MESSAGE" ""
  [ "$status" -eq 0 ]
  [ "$output" = "" ]
}

# git prints the userinfo of a url whose password it cannot read, and a token
# is often given as the username.
@test "gitlore_save_git_output drops the userinfo of every url and keeps the rest" {
  local text="fatal: could not read Password for 'https://ghp_tok3n@github.com': No such device or address
fatal: clone of 'https://bob:p@tok3n@host:8443/a.git' and ssh://bob:tok3n@host/b.git failed
see https://git-scm.com/docs and mail a@b.example, path x/y@z"
  TMPDIR="$BATS_TEST_TMPDIR" run gitlore_save_git_output "$text"
  [ "$status" -eq 0 ]
  local re="Git's full output is in (.*)\."
  [[ "$output" =~ $re ]]
  [ "$(cat "${BASH_REMATCH[1]}")" = "fatal: could not read Password for 'https://github.com': No such device or address
fatal: clone of 'https://host:8443/a.git' and ssh://host/b.git failed
see https://git-scm.com/docs and mail a@b.example, path x/y@z" ]
}

# A path in git's output can hold any byte. Under a UTF-8 locale BSD sed aborts
# on one that is not UTF-8, and GNU sed stops matching at it.
@test "gitlore_save_git_output takes a byte that is not UTF-8" {
  local text=$'fatal: https://t\351k@host/a.git and caf\351.md'
  LC_ALL=C.UTF-8 TMPDIR="$BATS_TEST_TMPDIR" run gitlore_save_git_output "$text"
  [ "$status" -eq 0 ]
  local re="Git's full output is in (.*)\."
  [[ "$output" =~ $re ]]
  printf 'fatal: https://host/a.git and caf\351.md\n' | cmp - "${BASH_REMATCH[1]}"
}
