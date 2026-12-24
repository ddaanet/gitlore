#!/usr/bin/env bash
# The hostile-path fixture shared by the printed_command_quoting suites.

# The fixture root moves to a path holding a space, `"`, `$` and a backtick;
# called first in a test.
hostile_repo() {
  # shellcheck disable=SC2016 # the literal `"`, `$` and backtick are the point
  reroot_repo "$BATS_TEST_TMPDIR/outer dir"'/proj "q" $HOME `id` dir'
}
