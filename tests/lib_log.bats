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
