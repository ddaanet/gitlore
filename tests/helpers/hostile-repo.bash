#!/usr/bin/env bash
# The hostile-path fixture shared by the printed_command_quoting suites.

# The fixture root moves to a path holding a space, `"`, `$` and a backtick;
# called first in a test.
hostile_repo() {
  local outer="$BATS_TEST_TMPDIR/outer dir"
  mkdir -p "$outer"
  rm -rf "$TMP_REPO"
  # shellcheck disable=SC2016,SC2089 # the literal `"`, `$` and backtick are the point
  TMP_REPO="$outer"'/proj "q" $HOME `id` dir'
  MEMORY_REMOTE="$TMP_REPO/.memory-remote.git"
  # shellcheck disable=SC2090 # a path, never word-split or re-parsed
  export MEMORY_REMOTE
  mkdir "$TMP_REPO"
  cd "$TMP_REPO" || return 1
  git init -q -b main
  git config user.email "test@example.com"
  git config user.name "Test"
}
