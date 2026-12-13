#!/usr/bin/env bats
# SessionStart reports a clone with no gitlore.hookVerified record (D104).
# enable_gitlore sets the record for the other suites; these unset it.
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/cc-hook-session-start

NOTICE="no record that this clone's pre-push gate has run"

# SessionStart over a memory fixture, the record as $1 (empty: absent).
session_start_with_record() {
  make_parent_with_memory
  enable_gitlore
  git config --local --unset gitlore.hookVerified || true
  [ -z "$1" ] || git config --local gitlore.hookVerified "$1"
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
}

@test "a clone with no record is told on both channels, with a reachable remedy on each" {
  session_start_with_record ""
  assert_report_on_both_channels "$NOTICE"
  sys=$(jq -r '.systemMessage' <<<"$output")
  ctx=$(jq -r '.hookSpecificOutput.additionalContext' <<<"$output")
  root=$(printf '%q' "$PLUGIN_ROOT/bin/gitlore-verify-hook")
  [[ "$sys" == *"/gitlore:install"* ]] || false
  [[ "$sys" == *"$root"* ]] || false
  [[ "$ctx" == *"/gitlore:install"* ]] || false
  # shellcheck disable=SC2016  # literal backticks around the command name
  [[ "$ctx" == *'`gitlore-verify-hook`'*"sandbox disabled"* ]] || false
}

# A push records nothing from a command sandbox or behind a hook that drained
# stdin, so the remedy is the verifier and no channel promises a push clears it.
@test "the notice does not offer a push as its remedy" {
  session_start_with_record ""
  assert_lacks_on_both_channels "git push\` that"
  assert_lacks_on_both_channels "clears"
}

@test "a clone with the record gets no notice" {
  session_start_with_record true
  assert_lacks_on_both_channels "$NOTICE"
}

# Another repo's record, or one set by hand for every repo, says nothing here.
@test "a global gitlore.hookVerified does not silence the notice" {
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/global"
  git config --global gitlore.hookVerified true
  git config --global user.email t@t
  git config --global user.name t
  git config --global protocol.file.allow always
  session_start_with_record ""
  assert_report_on_both_channels "$NOTICE"
}
