#!/usr/bin/env bash
# Run SessionStart in a fixture repo as a launched, enabled session does.
# Defines no setup or teardown, so a suite with its own lifecycle can load it.

# shellcheck disable=SC2034   # used by callers' @test bodies
SESSION_START="$PLUGIN_ROOT/scripts/cc-hooks/session-start.sh"

# Enable gitlore in the fixture repo, as a launched session in a clone whose
# pre-push gate has run sees it: without the record every session reports it.
enable_gitlore() {
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  git config --local gitlore.hookVerified true
}

# Run SessionStart in the fixture as a launched, enabled session does.
# shellcheck disable=SC2154   # $status is bats' `run` capture
start_session() {
  enable_gitlore
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
}
