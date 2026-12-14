#!/usr/bin/env bats
# bin/gitlore-verify-hook pushes a throwaway ref through the hooks the repo
# really runs and reads what scripts/git-hooks/pre-push recorded under
# GITLORE_VERIFY_HOOK. Fixtures live in temp dirs; the checkout is never probed.
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/gate-hook

VERIFY="$PLUGIN_ROOT/bin/gitlore-verify-hook"
PRE_PUSH="$PLUGIN_ROOT/scripts/git-hooks/pre-push"
EMIT="$PLUGIN_ROOT/scripts/emit-wrappers.sh"

setup() {
  setup_tmp_repo
  # The probe's temp remote is created under TMPDIR: pointing it at a directory
  # of the test's own lets a test see what the run left behind.
  SCRATCH="$BATS_TEST_TMPDIR/scratch"
  mkdir -p "$SCRATCH"
  export TMPDIR="$SCRATCH"
  git commit -q --allow-empty -m init
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
  bash "$EMIT"
  HOOK=.git/hooks/pre-push
}
teardown() { teardown_tmp_repo; }

# write_hook <path> <body line>...: an executable sh hook.
write_hook() {
  local path="$1"
  shift
  { printf '#!/usr/bin/env sh\n'; printf '%s\n' "$@"; } > "$path"
  chmod +x "$path"
}

# A hook that records the remote url git hands it, then runs $1 ($2 optional).
url_recording_hook() {
  # shellcheck disable=SC2016  # $2 is the hook's own argument
  write_hook "$HOOK" "printf '%s\\n' \"\$2\" > \"$BATS_TEST_TMPDIR/url\"" "$@"
}

assert_remote_gone() {
  local url
  url=$(cat "$BATS_TEST_TMPDIR/url")
  [[ "$url" == "$SCRATCH"/* ]]
  [ ! -e "$url" ]
  [ -z "$(find "$SCRATCH" -mindepth 1 -print -quit)" ]
}

@test "verify-hook is discoverable and executable" {
  [ -x "$VERIFY" ]
  [ -x "$PRE_PUSH" ]
}

@test "verify-hook fails with 'hook never ran' when the repo has no pre-push hook" {
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"hook never ran"* ]]
}

@test "verify-hook fails with 'hook never ran' for a pre-push hook that is not executable" {
  write_hook "$HOOK" "$GATE"
  chmod -x "$HOOK"
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"hook never ran"* ]]
}

@test "verify-hook passes for a wired direct hook, and says the repo's hooks run for real" {
  write_hook "$HOOK" "$GATE"
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  [[ "$output" == *"hook ran"* ]]
  [[ "$output" == *"gitlore line reached"* ]]
  [[ "$output" == *"stdin holds the pushed ref"* ]]
  [[ "$output" == *"run for real"* ]]
}

@test "verify-hook fails with 'gitlore hooks not installed' when gitlore.hooksDir is unset" {
  write_hook "$HOOK" "$GATE"
  git config --unset gitlore.hooksDir
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"gitlore hooks not installed"* ]]
  [[ "$output" == *"Claude Code session in this repo, outside the sandbox"* ]]
  root=$(cd -P -- "$PLUGIN_ROOT" && pwd)
  [[ "$output" == *"bash $(printf '%q' "$root/scripts/vibe/install.sh")"* ]]
  [[ "$output" != *"gitlore line not reached"* ]]
}

@test "verify-hook fails with 'gitlore hooks not installed' when gitlore.hooksDir has no executable pre-push" {
  write_hook "$HOOK" "$GATE"
  git config gitlore.hooksDir "$BATS_TEST_TMPDIR/gone dir"
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"gitlore hooks not installed"* ]]
  [[ "$output" == *"gone dir"* ]]
  [[ "$output" != *"gitlore line not reached"* ]]
}

# The probe push must not consult the submodule or signing settings: with
# push.recurseSubmodules=check and a submodule commit no remote holds, a plain
# push aborts.
@test "verify-hook passes despite push.recurseSubmodules=check and an unpushed submodule commit" {
  write_hook "$HOOK" "$GATE"
  sub="$BATS_TEST_TMPDIR/sub"
  git init -q "$sub"
  git -C "$sub" commit -q --allow-empty -m s
  git -c protocol.file.allow=always submodule add -q "$sub" s
  git commit -q -m sub
  git -C s commit -q --allow-empty -m unpushed
  git add s
  git commit -q -m bump
  git config push.recurseSubmodules check
  git config push.gpgSign true
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  [[ "$output" == *"gitlore line reached"* ]]
}

# A push option the temp remote does not advertise fails the push: the probe
# resets push.pushOption.
@test "verify-hook passes despite a user push.pushOption" {
  write_hook "$HOOK" "$GATE"
  git config push.pushOption foo
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  [[ "$output" == *"gitlore line reached"* ]]
}

@test "verify-hook leaves no temp remote after a pass" {
  url_recording_hook "$GATE"
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  assert_remote_gone
}

@test "verify-hook leaves no temp remote after a failure" {
  url_recording_hook "exit 0"
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  assert_remote_gone
}

@test "verify-hook leaves the repo's refs as they were" {
  write_hook "$HOOK" "$GATE"
  before=$(git for-each-ref)
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  [ "$(git for-each-ref)" = "$before" ]
}

@test "verify-hook fails with 'gitlore line not reached' when an exit 0 precedes it" {
  write_hook "$HOOK" "exit 0" "$GATE"
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"gitlore line not reached"* ]]
}

@test "verify-hook fails with 'gitlore line not reached' when the body execs something else" {
  write_hook "$HOOK" "exec true" "$GATE"
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"gitlore line not reached"* ]]
}

@test "verify-hook fails with 'stdin empty' when the body drains stdin first" {
  write_hook "$HOOK" "cat > /dev/null" "$GATE"
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"stdin empty"* ]]
}

@test "verify-hook reports a failing hook as a failed push" {
  write_hook "$HOOK" "exit 1"
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"probe push failed"* ]]
  [[ "$output" == *"one cause"* ]]
}

@test "verify-hook passes for a hook under a core.hooksPath with a space" {
  mkdir -p "$TMP_REPO/my hooks"
  git config core.hooksPath "$TMP_REPO/my hooks"
  write_hook "$TMP_REPO/my hooks/pre-push" "$GATE"
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
}

@test "verify-hook fails under a core.hooksPath whose hook never reaches the gate" {
  mkdir -p "$TMP_REPO/my hooks"
  git config core.hooksPath "$TMP_REPO/my hooks"
  write_hook "$TMP_REPO/my hooks/pre-push" "exit 0" "$GATE"
  run bash "$VERIFY"
  [ "$status" -ne 0 ]
  [ "$status" -ne 99 ]
  [[ "$output" == *"gitlore line not reached"* ]]
}

@test "verify-hook passes from a linked worktree" {
  write_hook "$HOOK" "$GATE"
  WT="$BATS_TEST_TMPDIR/linked wt"
  git worktree add -q "$WT" -b linked
  cd "$WT"
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
}

# The wrapper forwards argv: the file's argv section holds what git passed.
@test "a wired hook's argv reaches the recorder through the wrapper" {
  write_hook "$HOOK" "$GATE"
  rec="$BATS_TEST_TMPDIR/rec"
  remote="$BATS_TEST_TMPDIR/remote dir.git"
  git init -q --bare "$remote"
  git remote add named "$remote"
  GITLORE_VERIFY_HOOK="$rec" run git push -q named HEAD:refs/heads/probe
  [ "$status" -eq 0 ]
  [ "$(sed -n '2,$p' "$rec" | tr '\n' '|')" = "--- argv ---|named|$remote|" ]
}

@test "pre-push with GITLORE_VERIFY_HOOK records stdin then argv and exits 0, running nothing else" {
  # Alone in a directory with no lib/ beside it and a non-repo cwd: anything the
  # hook ran past the short-circuit would fail on the missing libraries.
  lone="$BATS_TEST_TMPDIR/lone"
  mkdir -p "$lone" "$BATS_TEST_TMPDIR/cwd"
  cp "$PRE_PUSH" "$lone/pre-push"
  cd "$BATS_TEST_TMPDIR/cwd"
  rec="$BATS_TEST_TMPDIR/rec"
  # shellcheck disable=SC2016  # the inner shell expands $0
  run env GITLORE_VERIFY_HOOK="$rec" bash -c 'printf "%s\n" "refs/heads/a aaa refs/heads/a 000" | "$0" "origin" "some url"' "$lone/pre-push"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(cat "$rec")" = "$(printf '%s\n' 'refs/heads/a aaa refs/heads/a 000' '--- argv ---' 'origin' 'some url')" ]
}

@test "pre-push with GITLORE_VERIFY_HOOK and empty stdin records only the separator" {
  rec="$BATS_TEST_TMPDIR/rec"
  run env GITLORE_VERIFY_HOOK="$rec" bash "$PRE_PUSH" origin url </dev/null
  [ "$status" -eq 0 ]
  [ "$(cat "$rec")" = "$(printf '%s\n' '--- argv ---' 'origin' 'url')" ]
}

@test "pre-push with GITLORE_VERIFY_HOOK empty carries on to the gitlore work" {
  lone="$BATS_TEST_TMPDIR/lone"
  mkdir -p "$lone"
  cp "$PRE_PUSH" "$lone/pre-push"
  run env GITLORE_VERIFY_HOOK= bash "$lone/pre-push" </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"util.sh"* ]]
}

@test "pre-push without GITLORE_VERIFY_HOOK still passes a repo with no memory" {
  run env -u GITLORE_VERIFY_HOOK bash "$PRE_PUSH" </dev/null
  [ "$status" -eq 0 ]
}

# The temp remote: it takes a shallow push, and borrows the repo's objects.

# source_repo: a repo whose HEAD~1 holds a blob that HEAD no longer does.
source_repo() {
  SRC="$BATS_TEST_TMPDIR/source repo"
  git init -q "$SRC"
  git -C "$SRC" config uploadpack.allowFilter true
  local text
  for text in old new; do
    printf '%s\n' "$text" > "$SRC/f"
    git -C "$SRC" add f
    git -C "$SRC" commit -q -m "$text"
  done
}

# wire_clone <clone option>: a clone of source_repo, wired, as the cwd.
wire_clone() {
  CLONE="$BATS_TEST_TMPDIR/the clone"
  git -c protocol.file.allow=always clone -q "$1" "file://$SRC" "$CLONE"
  cd "$CLONE" || return
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
  bash "$EMIT"
  write_hook .git/hooks/pre-push "$GATE"
}

# A blob:none clone of source_repo with its promisor remote gone: any fetch of
# a missing blob fails.
offline_partial_clone() {
  source_repo
  wire_clone --filter=blob:none
  git remote set-url origin "file://$BATS_TEST_TMPDIR/gone"
  local missing
  missing=$(git rev-list --objects --missing=print --all)
  [[ "$missing" == *'?'* ]] || false
}

@test "verify-hook passes in a shallow clone" {
  source_repo
  wire_clone --depth=1
  [ "$(git rev-parse --is-shallow-repository)" = true ]
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  [[ "$output" == *"gitlore line reached"* ]]
}

@test "verify-hook passes in an offline partial clone" {
  offline_partial_clone
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  [[ "$output" == *"gitlore line reached"* ]]
}

@test "verify-hook passes from a linked worktree of an offline partial clone" {
  offline_partial_clone
  git worktree add -q --no-checkout --detach "$BATS_TEST_TMPDIR/linked wt"
  cd "$BATS_TEST_TMPDIR/linked wt"
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  [[ "$output" == *"gitlore line reached"* ]]
}

# The temp remote's template hook counts the objects the push left in it.
@test "verify-hook copies none of the repo's objects into the temp remote" {
  local template="$BATS_TEST_TMPDIR/template"
  mkdir -p "$template/hooks"
  write_hook "$template/hooks/post-receive" \
    "git count-objects -v > \"$BATS_TEST_TMPDIR/count\""
  write_hook "$HOOK" "$GATE"
  GIT_TEMPLATE_DIR="$template" run bash "$VERIFY"
  [ "$status" -eq 0 ]
  grep -qx 'count: 0' "$BATS_TEST_TMPDIR/count"
  grep -qx 'in-pack: 0' "$BATS_TEST_TMPDIR/count"
}

# gitlore.hookVerified, the record SessionStart reads (D104).

@test "a passing verify records gitlore.hookVerified" {
  write_hook "$HOOK" "$GATE"
  run bash "$VERIFY"
  [ "$status" -eq 0 ]
  [ "$(recorded)" = true ]
}

@test "a failing verify records nothing" {
  local body
  for body in "exit 0" "cat > /dev/null; $GATE" "exit 1"; do
    write_hook "$HOOK" "$body"
    run bash "$VERIFY"
    [ "$status" -eq 1 ]
    run ! recorded
  done
}

# A held config.lock refuses the write the way a sandbox does, root included.
@test "a verify whose record cannot be written does not print ok" {
  write_hook "$HOOK" "$GATE"
  : > .git/config.lock
  run bash "$VERIFY"
  [ "$status" -eq 1 ]
  [[ "$output" != *"gitlore-verify-hook: ok:"* ]] || false
  [[ "$output" == *"gitlore.hookVerified"* ]] || false
  [[ "$output" == *"outside the sandbox"* ]] || false
  run ! recorded
}
