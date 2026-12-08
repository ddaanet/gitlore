#!/usr/bin/env bats
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup

WIRE_LEFTHOOK="$PLUGIN_ROOT/scripts/hook-manager/wire-lefthook.sh"
WIRE_HUSKY="$PLUGIN_ROOT/scripts/hook-manager/wire-husky.sh"

# setup() creates a bare tmp repo only; individual tests seed their own
# fixtures so lefthook and husky tests remain independent.
setup() {
  setup_tmp_repo
}
teardown() { teardown_tmp_repo; }

# ---------------------------------------------------------------------------
# lefthook tests — each seeds lefthook.yml before calling the script
# ---------------------------------------------------------------------------

@test "wire-lefthook adds the gitlore command under pre-push only" {
  cat > lefthook.yml <<'EOF'
pre-commit:
  commands:
    eslint:
      run: eslint {staged_files}
EOF
  run bash "$WIRE_LEFTHOOK"
  [ "$status" -eq 0 ]
  grep -q '# gitlore: managed' lefthook.yml
  grep -qF 'git rev-parse --git-common-dir' lefthook.yml
  grep -q 'gitlore-pre-push' lefthook.yml
  run ! grep -q 'gitlore-pre-commit' lefthook.yml
}

@test "wire-lefthook is idempotent (marker present → no change)" {
  cat > lefthook.yml <<'EOF'
pre-commit:
  commands:
    eslint:
      run: eslint {staged_files}
EOF
  bash "$WIRE_LEFTHOOK"
  cp lefthook.yml lefthook.yml.before
  bash "$WIRE_LEFTHOOK"
  diff lefthook.yml lefthook.yml.before
}

@test "wire-lefthook writes sentinel file" {
  cat > lefthook.yml <<'EOF'
pre-commit:
  commands:
    eslint:
      run: eslint {staged_files}
EOF
  mkdir -p .claude
  bash "$WIRE_LEFTHOOK"
  [ -f .claude/gitlore-hook-setup ]
  [ "$(cat .claude/gitlore-hook-setup)" = "lefthook install" ]
}

@test "wire-lefthook preserves existing pre-commit commands" {
  cat > lefthook.yml <<'EOF'
pre-commit:
  commands:
    eslint:
      run: eslint {staged_files}
EOF
  bash "$WIRE_LEFTHOOK"
  grep -q 'eslint' lefthook.yml
  run ! grep -q 'gitlore-pre-commit' lefthook.yml
  grep -q 'gitlore-pre-push' lefthook.yml
}

@test "wire-lefthook works with .lefthook.yml filename" {
  cat > .lefthook.yml <<'EOF'
pre-commit:
  commands:
    eslint:
      run: eslint {staged_files}
EOF
  run bash "$WIRE_LEFTHOOK"
  [ "$status" -eq 0 ]
  grep -q '# gitlore: managed' .lefthook.yml
}

@test "wire-lefthook exits 1 when no config found" {
  run bash "$WIRE_LEFTHOOK"
  [ "$status" -eq 1 ]
}

# ---------------------------------------------------------------------------
# husky tests — start from clean state (no lefthook.yml)
# ---------------------------------------------------------------------------

@test "wire-husky appends the guarded exec line to .husky/pre-push only" {
  mkdir .husky
  : > .husky/pre-commit
  : > .husky/pre-push
  run bash "$WIRE_HUSKY"
  [ "$status" -eq 0 ]
  [ ! -s .husky/pre-commit ]
  grep -q '# gitlore: managed' .husky/pre-push
  grep -qF 'git rev-parse --git-common-dir' .husky/pre-push
  grep -q 'gitlore-pre-push' .husky/pre-push
}

@test "wire-husky creates a missing pre-push file and no pre-commit file" {
  mkdir .husky
  bash "$WIRE_HUSKY"
  [ -f .husky/pre-push ]
  [ ! -e .husky/pre-commit ]
}

@test "wire-husky is idempotent" {
  mkdir .husky
  bash "$WIRE_HUSKY"
  [ -f .husky/pre-push ]
  cp .husky/pre-push .husky/pre-push.before
  bash "$WIRE_HUSKY"
  diff .husky/pre-push .husky/pre-push.before
}

@test "wire-husky writes sentinel" {
  mkdir .husky .claude
  bash "$WIRE_HUSKY"
  [ "$(cat .claude/gitlore-hook-setup)" = "npm install" ]
}

# ---------------------------------------------------------------------------
# overcommit tests
# ---------------------------------------------------------------------------

WIRE_OVERCOMMIT="$PLUGIN_ROOT/scripts/hook-manager/wire-overcommit.sh"

@test "wire-overcommit adds the gitlore PrePush entry and no PreCommit one" {
  cat > .overcommit.yml <<'EOF'
PreCommit:
  RuboCop:
    enabled: true
EOF
  run bash "$WIRE_OVERCOMMIT"
  [ "$status" -eq 0 ]
  grep -q '# gitlore: managed' .overcommit.yml
  # One wrapper reference: the PrePush one, so nothing is wired under PreCommit.
  [ "$(grep -c 'git rev-parse --git-common-dir' .overcommit.yml)" -eq 1 ]
  grep -q 'gitlore-pre-push' .overcommit.yml
  [ "$(cat .claude/gitlore-hook-setup)" = "overcommit --install" ]
}

@test "overcommit command array forwards appended files to the wrapper as \$@ (D11 verification)" {
  cat > .overcommit.yml <<'EOF'
PreCommit:
  RuboCop:
    enabled: true
EOF
  bash "$WIRE_OVERCOMMIT"

  # Reproduce overcommit's invocation: it exec's the command array directly
  # (no shell) and appends staged files as extra argv. We swap the embedded
  # wrapper path for a capture stub, then run the array + files and check the
  # stub saw the files — spaces intact — as positional args.
  cap="$TMP_REPO/cap.sh"
  printf '#!/usr/bin/env sh\nprintf "%%s\\n" "$@"\n' > "$cap"
  chmod +x "$cap"

  run python3 - "$cap" <<'PY'
import sys, subprocess, yaml
cap = sys.argv[1]
cmd = yaml.safe_load(open('.overcommit.yml'))['PrePush']['Gitlore']['command']
cmd = [c.replace('"$(git rev-parse --git-common-dir)/gitlore-pre-push"', '"%s"' % cap) for c in cmd]
out = subprocess.run(cmd + ['a.rb', 'b c.rb'], capture_output=True, text=True)
sys.stdout.write(out.stdout)
PY
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "a.rb" ]
  [ "${lines[1]}" = "b c.rb" ]
}

# ---------------------------------------------------------------------------
# direct tests
# ---------------------------------------------------------------------------

WIRE_DIRECT="$PLUGIN_ROOT/scripts/hook-manager/wire-direct.sh"
EMIT="$PLUGIN_ROOT/scripts/emit-wrappers.sh"

@test "wire-direct installs the .git/hooks/pre-push stub and no pre-commit hook" {
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  [ -x .git/hooks/pre-push ]
  [ ! -e .git/hooks/pre-commit ]
  grep -qF 'git rev-parse --git-common-dir' .git/hooks/pre-push
  grep -q 'gitlore-pre-push' .git/hooks/pre-push
  grep -q '# gitlore: managed' .git/hooks/pre-push
  [ "$(cat .claude/gitlore-hook-setup)" = "direct" ]
}

# The shim wire-direct used to write for pre-commit, byte for byte. .git/hooks
# is not a published boundary, so the one this tool wrote is removed.
@test "wire-direct removes a .git/hooks/pre-commit shim byte-identical to the one it used to write" {
  # shellcheck disable=SC2016  # the shim text is literal; git expands it at hook time
  printf '#!/usr/bin/env sh\n# gitlore: managed\nexec "$(git rev-parse --git-common-dir)/gitlore-pre-commit" "$@"\n' > .git/hooks/pre-commit
  chmod +x .git/hooks/pre-commit
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  [ ! -e .git/hooks/pre-commit ]
  [ -x .git/hooks/pre-push ]
}

@test "wire-direct leaves a user's own pre-commit hook untouched" {
  printf '#!/bin/sh\necho user hook\n' > .git/hooks/pre-commit
  chmod +x .git/hooks/pre-commit
  cp .git/hooks/pre-commit .git/hooks/pre-commit.before
  bash "$WIRE_DIRECT"
  diff .git/hooks/pre-commit .git/hooks/pre-commit.before
  [ -x .git/hooks/pre-push ]
}

# What the old wire-direct appended to an existing hook, byte for byte:
# "\n# gitlore: managed\nexec \"$(git rev-parse --git-common-dir)/gitlore-pre-commit\" \"$@\"\n".
# .git/hooks is not a published boundary, so the block it wrote goes; the user's
# own lines stay.
@test "wire-direct strips the block the old version appended to a user's pre-commit hook" {
  printf '#!/bin/sh\necho user hook\n' > .git/hooks/pre-commit
  # shellcheck disable=SC2016  # the block text is literal; git expands it at hook time
  printf '\n# gitlore: managed\nexec "$(git rev-parse --git-common-dir)/gitlore-pre-commit" "$@"\n' >> .git/hooks/pre-commit
  chmod +x .git/hooks/pre-commit
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  [ -x .git/hooks/pre-commit ]
  grep -q 'echo user hook' .git/hooks/pre-commit
  run ! grep -q 'gitlore-pre-commit' .git/hooks/pre-commit
  run ! grep -q 'gitlore: managed' .git/hooks/pre-commit
}

# The line the manual wiring once printed for pasting. A pre-commit consisting
# of an optional first-line `#!` shebang, this line and an optional final
# newline is gitlore's own text and is removed; anything else stays byte for byte.
# shellcheck disable=SC2016  # the line is literal; git expands it at hook time
PASTED='exec "$(git rev-parse --git-common-dir)/gitlore-pre-commit" "$@"'

@test "wire-direct removes a pre-commit holding only the pasted exec line and a final newline" {
  printf '%s\n' "$PASTED" > .git/hooks/pre-commit
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  [ ! -e .git/hooks/pre-commit ]
  [ -x .git/hooks/pre-push ]
}

@test "wire-direct removes a pre-commit holding only the pasted exec line, no final newline" {
  printf '%s' "$PASTED" > .git/hooks/pre-commit
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  [ ! -e .git/hooks/pre-commit ]
}

@test "wire-direct removes a pre-commit holding a shebang and the pasted exec line" {
  printf '#!/bin/sh\n%s\n' "$PASTED" > .git/hooks/pre-commit
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  [ ! -e .git/hooks/pre-commit ]
}

# Plants a pre-commit built from a printf format around the pasted line, and a
# copy to compare against. Each body contains the line but is not the whole form.
plant_pre_commit() {
  # shellcheck disable=SC2059  # the format is the test's own literal
  printf "$1" "$PASTED" > .git/hooks/pre-commit
  cp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
}

@test "wire-direct keeps a pre-commit with a command before the pasted line" {
  plant_pre_commit 'echo before\n%s\n'
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  cmp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
}

@test "wire-direct keeps a pre-commit with a command after the pasted line" {
  plant_pre_commit '%s\necho after\n'
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  cmp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
}

@test "wire-direct keeps a pre-commit with a shebang, the pasted line and one more command" {
  plant_pre_commit '#!/bin/sh\n%s\necho after\n'
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  cmp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
}

@test "wire-direct keeps a pre-commit with a leading comment that is not a shebang" {
  plant_pre_commit '# my hook\n%s\n'
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  cmp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
}

@test "wire-direct keeps a pre-commit with a blank line between shebang and pasted line" {
  plant_pre_commit '#!/bin/sh\n\n%s\n'
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  cmp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
}

@test "wire-direct keeps a pre-commit with a trailing blank line after the pasted line" {
  plant_pre_commit '%s\n\n'
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  cmp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
}

@test "wire-direct keeps a pre-commit whose exec line has a changed argument" {
  # shellcheck disable=SC2016  # the line is literal; git expands it at hook time
  printf 'exec "$(git rev-parse --git-common-dir)/gitlore-pre-commit"\n' > .git/hooks/pre-commit
  cp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
  run bash "$WIRE_DIRECT"
  [ "$status" -eq 0 ]
  cmp .git/hooks/pre-commit "$BATS_TEST_TMPDIR/before"
}

@test "wire-direct is idempotent and preserves existing user hooks" {
  printf '#!/bin/sh\necho user hook\n' > .git/hooks/pre-push
  chmod +x .git/hooks/pre-push
  bash "$WIRE_DIRECT"
  grep -q 'echo user hook' .git/hooks/pre-push
  grep -q 'gitlore-pre-push' .git/hooks/pre-push
  # Second run: no duplicate lines.
  cp .git/hooks/pre-push .git/hooks/pre-push.before
  bash "$WIRE_DIRECT"
  diff .git/hooks/pre-push .git/hooks/pre-push.before
}

@test "wire-direct refuses to append after an existing hook body that execs" {
  printf '#!/bin/sh\nexec just prepush\n' > .git/hooks/pre-push
  chmod +x .git/hooks/pre-push
  cp .git/hooks/pre-push .git/hooks/pre-push.before
  run --separate-stderr bash "$WIRE_DIRECT"
  [ "$status" -ne 0 ]
  # File untouched: no unreachable append landed.
  diff .git/hooks/pre-push .git/hooks/pre-push.before
  [[ "$stderr" == *"exec"* ]]
  [[ "$stderr" == *"pre-push"* ]]
}

@test "wire-direct stub resolves the wrapper from a linked worktree (D11)" {
  echo seed > f && git add f && git commit -q -m seed
  WT="$TMP_REPO-wt"
  git worktree add -q -b feat "$WT" >/dev/null 2>&1
  cd "$WT"
  bash "$EMIT"          # emit wrappers into the shared common dir
  bash "$WIRE_DIRECT"   # wire the stub via --git-path hooks/<hook>

  # A fake "real hook" the wrapper will exec, proving the whole chain resolves.
  fake="$WT/fakehooks" && mkdir -p "$fake"
  printf '#!/usr/bin/env sh\necho real-hook-ran\n' > "$fake/pre-push"
  chmod +x "$fake/pre-push"
  git config gitlore.hooksDir "$fake"

  hookfile=$(git rev-parse --git-path hooks/pre-push)
  run "$hookfile"
  [ "$status" -eq 0 ]
  [[ "$output" == *"real-hook-ran"* ]]
  rm -rf "$WT"
}

# ---------------------------------------------------------------------------
# manual tests
# ---------------------------------------------------------------------------

WIRE_MANUAL="$PLUGIN_ROOT/scripts/hook-manager/wire-manual.sh"

@test "wire-manual writes a manual sentinel without modifying any files" {
  ls > .before
  run bash "$WIRE_MANUAL"
  [ "$status" -eq 0 ]
  [ "$(cat .claude/gitlore-hook-setup)" = "manual" ]
  # No new files beyond the sentinel (.claude/ already excluded by ls default).
  ls > .after
  diff .before .after
}

@test "wire-manual lists detected managers when called with a list argument" {
  run --separate-stderr bash "$WIRE_MANUAL" "lefthook,husky"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"multiple hook managers detected"* ]]
  [[ "$stderr" == *"lefthook,husky"* ]]
}

@test "wire-manual instructions reference the common-dir wrapper path (D11)" {
  run --separate-stderr bash "$WIRE_MANUAL"
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"git rev-parse --git-common-dir"* ]]
  [[ "$stderr" == *"gitlore-pre-push"* ]]
  [[ "$stderr" != *"pre-commit"* ]]
}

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
# the body also closes fd 3 the way a hook tidying its fds might. Husky, because
# wire-direct refuses any body holding an `exec` line. The lock file sits
# outside PUSH_TMP, which must stay empty.
@test "husky-wired push hands git's ref line to the gitlore line when the user hook reopens fd 9" {
  setup_push_fixture
  mkdir -p .husky/_
  write_draining_hook .husky/pre-push ''
  printf 'exec 9>"%s" 3>&-\n' "$BATS_TEST_TMPDIR/lockf" >> .husky/pre-push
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
