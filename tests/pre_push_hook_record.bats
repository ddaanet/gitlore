#!/usr/bin/env bats
# scripts/git-hooks/pre-push records gitlore.hookVerified when git's ref lines
# reach it (D104). The repo has no memory, so a clean run prints nothing.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup

PRE_PUSH="$PLUGIN_ROOT/scripts/git-hooks/pre-push"
REF_LINE='refs/heads/a aaaa refs/heads/a 0000'

setup() {
  setup_tmp_repo
  git commit -q --allow-empty -m init
}
teardown() { teardown_tmp_repo; }

recorded() { git config --local --get gitlore.hookVerified; }

feed_gate() { printf '%s\n' "$REF_LINE" | bash "$PRE_PUSH" origin url; }

@test "a real push through the wired hook records gitlore.hookVerified" {
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
  bash "$PLUGIN_ROOT/scripts/emit-wrappers.sh"
  # shellcheck disable=SC2016  # the hook expands it when git runs it
  printf '#!/usr/bin/env sh\nexec "$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"\n' > .git/hooks/pre-push
  chmod +x .git/hooks/pre-push
  git init -q --bare "$BATS_TEST_TMPDIR/remote.git"
  run ! recorded
  git push -q "$BATS_TEST_TMPDIR/remote.git" HEAD:refs/heads/probe
  [ "$(recorded)" = true ]
}

@test "a gate whose stdin was drained records nothing" {
  run bash "$PRE_PUSH" origin url </dev/null
  [ "$status" -eq 0 ]
  run ! recorded
}

# Inside a repo, where a write would succeed: the second run proves it.
@test "the verify probe records nothing" {
  GITLORE_VERIFY_HOOK="$BATS_TEST_TMPDIR/rec" run feed_gate
  [ "$status" -eq 0 ]
  [ -s "$BATS_TEST_TMPDIR/rec" ]
  run ! recorded
  run feed_gate
  [ "$status" -eq 0 ]
  [ "$(recorded)" = true ]
}

@test "a refused record neither fails the push nor prints" {
  : > .git/config.lock
  run --separate-stderr feed_gate
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -z "$stderr" ]
  run ! recorded
}
