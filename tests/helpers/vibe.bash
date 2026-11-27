#!/usr/bin/env bash
# Shared setup for the Vibe suites: a run dir, an isolated VIBE_HOME and a
# tmp repo with a memory store. Call from setup(); pass "pin" to also pin
# gitlore.hooksDir at the plugin's git-hooks dir, as the install does.

# shellcheck disable=SC2034   # BATS_RUN_TMPDIR is read by callers' @test bodies
setup_vibe_fixture() {
  BATS_RUN_TMPDIR="$BATS_TEST_TMPDIR/run"
  mkdir -p "$BATS_RUN_TMPDIR"
  VIBE_HOME="$BATS_TEST_TMPDIR/vibehome"
  export VIBE_HOME
  setup_tmp_repo
  make_parent_with_memory
  if [ "${1-}" = pin ]; then
    git -C "$TMP_REPO" config --local gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
  fi
}
