#!/usr/bin/env bats
# A tier that is listed but not checked out when the push's first pass reaches
# it is skipped there; a session start in another process can run
# `submodule update --init` on it before the second pass, which then meets a
# checkout with no local `live`. The push has to leave that tier alone.
#
# The init is staged from a `git` shim on PATH that runs it once, right after
# the first pass finishes: beta's first-pass turn is a skip, and the shim runs
# the init just before the second walk lists the tiers again.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/push-fixtures

PRE_PUSH="$PLUGIN_ROOT/scripts/git-hooks/pre-push"

# Two published tiers, beta listed but with no checkout, and a shim that
# initialises beta once alpha's first-pass push has returned.
# Sets $beta_remote_live (beta's remote `live` before the push).
stage_init_between_walks() {
  local shimdir="$BATS_TEST_TMPDIR/shim"
  take_base_store alpha beta
  # Unchecked out as a fresh clone is: the module dir goes too, since it keeps
  # the `live` the fixture made and a real init would clone without one.
  git -C memory submodule deinit -q -f beta
  rm -rf "$(git -C memory rev-parse --absolute-git-dir)/modules/beta"
  [ ! -e memory/beta/.git ]
  beta_remote_live=$(git --git-dir="$TMP_REPO/.bare-beta.git" rev-parse live)

  SHIM_REAL_GIT=$(command -v git)
  SHIM_STATE="$BATS_TEST_TMPDIR"
  SHIM_MEMORY="$TMP_REPO/memory"
  export SHIM_REAL_GIT SHIM_STATE SHIM_MEMORY
  mkdir -p "$shimdir"
  cat > "$shimdir/git" <<'SHIM'
#!/bin/bash
# After alpha's first-pass push, the next listing of .gitmodules is the second
# walk's: init beta just before it.
if [ -e "$SHIM_STATE/alpha-pushed" ] && [ ! -e "$SHIM_STATE/init-ran" ]; then
  case "$*" in
    "config --file memory/.gitmodules "*)
      : > "$SHIM_STATE/init-ran"
      "$SHIM_REAL_GIT" -C "$SHIM_MEMORY" -c protocol.file.allow=always \
        submodule update -q --init beta || exit 97 ;;
  esac
fi
"$SHIM_REAL_GIT" "$@"; rc=$?
case "$*" in
  "-C "*"memory/alpha push --porcelain origin "*":refs/heads/live") : > "$SHIM_STATE/alpha-pushed" ;;
  # Every probe of beta's `live`, with its status: the skip's own probe is the
  # one the test expects, and it fails.
  "-C "*"memory/beta rev-parse -q --verify live")
    printf '%s\n' "$rc" >> "$SHIM_STATE/beta-live-probes" ;;
esac
exit $rc
SHIM
  chmod +x "$shimdir/git"
  PATH="$shimdir:$PATH"
}

# Args: $1 = what the push printed, both streams.
assert_beta_left_alone() {
  local printed="$1"
  # The init ran between the walks, so the second pass met the checkout.
  [ -e "$BATS_TEST_TMPDIR/init-ran" ]
  [ -e memory/beta/.git ]
  # Beta's `live` was probed once, by the second pass, and was absent: a beta
  # given `live` in the first pass never reaches the skip.
  [ "$(cat "$BATS_TEST_TMPDIR/beta-live-probes")" = 1 ]
  [ "$(git --git-dir="$TMP_REPO/.bare-beta.git" rev-parse live)" = "$beta_remote_live" ]
  [[ "$printed" != *"push origin live"* ]]
  [[ "$printed" != *"src refspec"* ]]
  [[ "$printed" != *"pushing tier"* ]]
}

@test "push-memory: a tier initialised between the two walks, with no live, is skipped" {
  stage_init_between_walks

  run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  assert_beta_left_alone "$output$stderr"
}

@test "pre-push: a tier initialised between the two walks, with no live, is skipped" {
  stage_init_between_walks

  run --separate-stderr bash "$PRE_PUSH"
  [ "$status" -eq 0 ]
  assert_beta_left_alone "$output$stderr"
}
