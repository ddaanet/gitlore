#!/usr/bin/env bats
# setup_tmp_repo keeps the developer's git config out of a fixture.
bats_require_minimum_version 1.5.0

load helpers/setup

teardown() { teardown_tmp_repo; }

@test "a global core.hooksPath and alias in the caller's HOME do not reach a fixture" {
  export HOME="$BATS_TEST_TMPDIR/devhome"
  mkdir -p "$HOME"
  unset GIT_CONFIG_GLOBAL
  printf '[core]\n\thooksPath = %s/devhooks\n[alias]\n\tdevalias = status\n' "$HOME" > "$HOME/.gitconfig"
  setup_tmp_repo
  run git config --get core.hooksPath
  [ "$status" -ne 0 ]
  run git config --get alias.devalias
  [ "$status" -ne 0 ]
}

@test "a global core.hooksPath named by GIT_CONFIG_GLOBAL does not reach a fixture" {
  printf '[core]\n\thooksPath = %s/devhooks\n' "$BATS_TEST_TMPDIR" > "$BATS_TEST_TMPDIR/dev-global"
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/dev-global"
  setup_tmp_repo
  run git config --get core.hooksPath
  [ "$status" -ne 0 ]
  [ "$GIT_CONFIG_NOSYSTEM" = 1 ]
}

@test "the fixture still commits under the test identity" {
  setup_tmp_repo
  git commit -q --allow-empty -m x
  [ "$(git log -1 --pretty=%an)" = Test ]
  [ "$(git config --global user.email)" = test@example.com ]
}
