#!/usr/bin/env bats
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
WIRE_LEFTHOOK="$PLUGIN_ROOT/scripts/hook-manager/wire-lefthook.sh"
WIRE_HUSKY="$PLUGIN_ROOT/scripts/hook-manager/wire-husky.sh"
WIRE_OVERCOMMIT="$PLUGIN_ROOT/scripts/hook-manager/wire-overcommit.sh"
WIRE_DIRECT="$PLUGIN_ROOT/scripts/hook-manager/wire-direct.sh"

setup() {
  setup_tmp_repo
}
teardown() { teardown_tmp_repo; }

# ---------------------------------------------------------------------------
# real pushes — each wiring, driven by the manager that runs it, must hand
# git's pre-push stdin to the gitlore wrapper. lefthook and overcommit are
# required tools: a missing one fails the test with its install command.
# ---------------------------------------------------------------------------

# require_tool <name> <install command> — fail, never skip, when it is absent.
require_tool() {
  command -v "$1" >/dev/null && return 0
  printf 'gitlore tests: %s is not on PATH, and the hook-manager push tests need it: %s\n' "$1" "$2" >&2
  return 1
}

# A bare remote, one commit to push, and the common-dir wrapper replaced by a
# stub that records its stdin. REF_LINE is what git hands a pre-push hook for
# the push; PUSH_TMP is the TMPDIR the push runs under, so a temp file the hook
# leaves behind is visible.
setup_push_fixture() {
  git init -q --bare "$BATS_TEST_TMPDIR/remote.git"
  git remote add origin "$BATS_TEST_TMPDIR/remote.git"
  echo seed > f && git add f && git commit -q -m seed
  stub="$(git rev-parse --git-common-dir)/gitlore-pre-push"
  printf '#!/bin/sh\ncat > "%s"\n' "$BATS_TEST_TMPDIR/gitlore.in" > "$stub"
  chmod +x "$stub"
  REF_LINE="refs/heads/main $(git rev-parse HEAD) refs/heads/main 0000000000000000000000000000000000000000"
  PUSH_TMP="$BATS_TEST_TMPDIR/push-tmp"
  mkdir -p "$PUSH_TMP"
}

# A user pre-push body that drains stdin with a `while read` loop and records
# what it read. Written to $1, with the shebang $2 (empty for none).
write_draining_hook() {
  {
    [ -z "$2" ] || printf '%s\n' "$2"
    # shellcheck disable=SC2016  # $line is the hook's own, expanded at hook time
    printf 'while read -r line; do printf "%%s\\n" "$line" >> "%s"; done\n' "$BATS_TEST_TMPDIR/user.in"
  } > "$1"
}

push_and_assert_stdin() {
  local out rc=0
  out=$(TMPDIR="$PUSH_TMP" git push -q origin main 2>&1) || rc=$?
  # Shown only when the test fails: the manager's own account of the push.
  printf '%s\n' "$out"
  [ "$rc" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/gitlore.in" ]
  [ "$(cat "$BATS_TEST_TMPDIR/gitlore.in")" = "$REF_LINE" ]
  [ -z "$(find "$PUSH_TMP" -mindepth 1 -maxdepth 1 -print)" ]
}

@test "lefthook-wired push hands git's ref line to the gitlore wrapper" {
  require_tool lefthook 'brew install lefthook (or: go install github.com/evilmartians/lefthook/v2@latest)'
  isolate_home
  setup_push_fixture
  cat > lefthook.yml <<'EOF'
pre-commit:
  commands:
    eslint:
      run: eslint {staged_files}
EOF
  bash "$WIRE_LEFTHOOK"
  lefthook install
  push_and_assert_stdin
}

@test "overcommit-wired push succeeds and hands git's ref line to the gitlore wrapper" {
  require_tool overcommit 'gem install --user-install overcommit'
  # The gem dirs as overcommit's ruby sees them under the real HOME, which
  # isolate_home moves: the user gem dir is derived from it. Exported, not
  # prefixed, because the hook git spawns runs overcommit too. Bound: `ruby` on
  # PATH is assumed to be the interpreter overcommit's binstub names.
  GEM_PATH=$(ruby -e 'print Gem.path.join(":")')
  export GEM_PATH
  isolate_home
  setup_push_fixture
  printf 'PrePush: {}\n' > .overcommit.yml
  bash "$WIRE_OVERCOMMIT"
  overcommit --install
  overcommit --sign
  overcommit --sign pre-push
  push_and_assert_stdin
}

@test "direct-wired push hands git's ref line to a stdin-draining user hook and the gitlore line" {
  setup_push_fixture
  write_draining_hook .git/hooks/pre-push '#!/bin/sh'
  chmod +x .git/hooks/pre-push
  bash "$WIRE_DIRECT"
  push_and_assert_stdin
  [ "$(cat "$BATS_TEST_TMPDIR/user.in")" = "$REF_LINE" ]
}

# Husky 9 points core.hooksPath at `.husky/_`, whose per-hook script runs the
# user's `.husky/pre-push` as `sh -e` with stdin inherited; the user file needs
# no shebang and no exec bit. The shim below stands in for that runner.
@test "husky-wired push hands git's ref line to a stdin-draining user hook and the gitlore line" {
  setup_push_fixture
  mkdir -p .husky/_
  write_draining_hook .husky/pre-push ''
  # shellcheck disable=SC2016  # $0 and $@ are the shim's own, expanded at hook time
  printf '#!/bin/sh\nexec sh -e "$(dirname "$0")/../pre-push" "$@"\n' > .husky/_/pre-push
  chmod +x .husky/_/pre-push
  git config core.hooksPath .husky/_
  bash "$WIRE_HUSKY"
  push_and_assert_stdin
  [ "$(cat "$BATS_TEST_TMPDIR/user.in")" = "$REF_LINE" ]
}

# `exec 9>lockfile; flock 9` is the usual lock idiom, and fd 9 its usual number;
# the body also closes fd 3 the way a hook tidying its fds might. The redirect
# goes through `eval`, because both wirings refuse a body with a line starting
# `exec`. The lock file sits outside PUSH_TMP, which must stay empty.
@test "husky-wired push hands git's ref line to the gitlore line when the user hook reopens fd 9" {
  setup_push_fixture
  mkdir -p .husky/_
  write_draining_hook .husky/pre-push ''
  printf 'eval '"'"'exec 9>"%s" 3>&-'"'"'\n' "$BATS_TEST_TMPDIR/lockf" >> .husky/pre-push
  # shellcheck disable=SC2016  # $0 and $@ are the shim's own, expanded at hook time
  printf '#!/bin/sh\nexec sh -e "$(dirname "$0")/../pre-push" "$@"\n' > .husky/_/pre-push
  chmod +x .husky/_/pre-push
  git config core.hooksPath .husky/_
  bash "$WIRE_HUSKY"
  push_and_assert_stdin
  [ "$(cat "$BATS_TEST_TMPDIR/user.in")" = "$REF_LINE" ]
}

# A user body that rejects the push exits before the gitlore line, which would
# otherwise remove the saved stdin; the block's EXIT trap removes it instead.
@test "direct-wired user hook that rejects the push leaves no saved-stdin file" {
  setup_push_fixture
  printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-push
  chmod +x .git/hooks/pre-push
  bash "$WIRE_DIRECT"
  run env TMPDIR="$PUSH_TMP" git push -q origin main
  [ "$status" -ne 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/gitlore.in" ]
  [ -z "$(find "$PUSH_TMP" -mindepth 1 -maxdepth 1 -print)" ]
}
