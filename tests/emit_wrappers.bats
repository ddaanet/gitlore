#!/usr/bin/env bats

load helpers/setup

EMIT="$PLUGIN_ROOT/scripts/emit-wrappers.sh"

setup()    { setup_tmp_repo; }
teardown() {
  [ -n "${WT:-}" ] && rm -rf "$WT"
  teardown_tmp_repo
}

@test "emit-wrappers writes the pre-push wrapper, executable" {
  run bash "$EMIT"
  [ "$status" -eq 0 ]
  [ -x .git/gitlore-pre-push ]
}

# The exit-0 stub an earlier version wrote, byte for byte. Fails as well when
# emission writes the stub again.
@test "emit-wrappers deletes a gitlore-pre-commit stub an earlier version left" {
  printf '#!/usr/bin/env sh\n# Kept so hook-manager configs that still name this file keep working; it does nothing.\nexit 0\n' > .git/gitlore-pre-commit
  chmod +x .git/gitlore-pre-commit
  run bash "$EMIT"
  [ "$status" -eq 0 ]
  [ ! -e .git/gitlore-pre-commit ]
  [ -x .git/gitlore-pre-push ]
}

# The line gitlore once printed for pasting into a pre-commit hook.
write_stub_and_exec_hook() {
  printf '#!/usr/bin/env sh\nexit 0\n' > .git/gitlore-pre-commit
  chmod +x .git/gitlore-pre-commit
  # shellcheck disable=SC2016  # the line is literal; the hook expands it when it runs
  printf '#!/usr/bin/env sh\nexec "$(git rev-parse --git-common-dir)/gitlore-pre-commit" "$@"\n' > "$1"
  chmod +x "$1"
}

@test "emit-wrappers keeps the stub while a pre-commit hook names it, and the commit passes" {
  write_stub_and_exec_hook .git/hooks/pre-commit
  run bash "$EMIT"
  [ "$status" -eq 0 ]
  [ -x .git/gitlore-pre-commit ]
  run git commit --allow-empty -q -m x
  [ "$status" -eq 0 ]
}

@test "emit-wrappers keeps the stub while a pre-commit hook under core.hooksPath names it" {
  mkdir -p "$TMP_REPO/my hooks"
  git config core.hooksPath "$TMP_REPO/my hooks"
  write_stub_and_exec_hook "$TMP_REPO/my hooks/pre-commit"
  run bash "$EMIT"
  [ "$status" -eq 0 ]
  [ -x .git/gitlore-pre-commit ]
  run git commit --allow-empty -q -m x
  [ "$status" -eq 0 ]
}

@test "wrapper exits 0 with hint when gitlore.hooksDir unset" {
  bash "$EMIT"
  run .git/gitlore-pre-push
  [ "$status" -eq 0 ]
  [[ "$output" == *"gitlore skipped"* ]]
  # "gitlore skipped" alone is emitted by BOTH branches: drop the -z guard and
  # an empty HOOKS_DIR falls through to the stale branch, which says the plugin
  # was upgraded when it was never installed. Pin the discriminator...
  [[ "$output" == *"not installed"* ]]
  # ...and the recovery act, which is the only thing this exit-0 path gives the
  # user (NFR8/D5). Token, not sentence: rewording stays free.
  [[ "$output" == *"marketplace"* ]]
}

@test "wrapper execs the real hook when gitlore.hooksDir set" {
  bash "$EMIT"
  fake="$TMP_REPO/fakehooks"
  mkdir -p "$fake"
  cat > "$fake/pre-push" <<'EOF'
#!/usr/bin/env bash
echo "real-hook-ran"
exit 0
EOF
  chmod +x "$fake/pre-push"
  git config gitlore.hooksDir "$fake"
  run .git/gitlore-pre-push
  [ "$status" -eq 0 ]
  [[ "$output" == *"real-hook-ran"* ]]
}

@test "wrapper exits 0 with hint when gitlore.hooksDir is set but GC'd" {
  bash "$EMIT"
  # Point hooksDir at a directory that does not contain the hook (simulates a
  # plugin upgrade that GC'd the old version's cache before SessionStart re-pins).
  git config gitlore.hooksDir "$TMP_REPO/gone-cache/scripts/git-hooks"
  run .git/gitlore-pre-push
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [[ "${lines[0]}" == *"gitlore skipped: hooks dir is stale"* ]]
  # The recovery act for this branch, naming this repo, on one line.
  [ "${lines[1]}" = "Run (cd '$TMP_REPO' && claude -p ping) outside the sandbox, then push again." ]
}

# Print the command the stale hint names, from the shim output in $1.
stale_remedy_command() {
  local line
  line=$(printf '%s\n' "$1" | grep '^Run (cd ')
  line=${line#Run }
  printf '%s\n' "${line% outside the sandbox, then push again.}"
}

@test "the stale hint's command runs verbatim from a path with a space and starts claude in the repo" {
  spaced="$TMP_REPO/with space"
  git init -q "$spaced"
  ( cd "$spaced" && bash "$EMIT" )
  git -C "$spaced" config gitlore.hooksDir "$TMP_REPO/gone-cache/scripts/git-hooks"
  run bash -c 'cd "$1" && .git/gitlore-pre-push' _ "$spaced"
  [ "$status" -eq 0 ]
  cmd=$(stale_remedy_command "$output")
  [ -n "$cmd" ]
  stub="$TMP_REPO/stub-bin"
  mkdir -p "$stub"
  # shellcheck disable=SC2016  # the stub expands these when it runs
  printf '#!/bin/sh\necho "claude $* in $(pwd -P)"\n' > "$stub/claude"
  chmod +x "$stub/claude"
  run env PATH="$stub:$PATH" sh -c "cd / && $cmd"
  [ "$status" -eq 0 ]
  [ "$output" = "claude -p ping in $spaced" ]
}

@test "the stale hint names the worktree the push runs in, not the one that emitted the shim" {
  echo seed > f && git add f && git commit -q -m seed
  WT="$TMP_REPO-wt"
  git worktree add -q -b feat "$WT" >/dev/null
  ( cd "$WT" && bash "$EMIT" )
  git config gitlore.hooksDir "$TMP_REPO/gone-cache/scripts/git-hooks"
  run .git/gitlore-pre-push
  [ "$status" -eq 0 ]
  [[ "$output" == *"(cd '$TMP_REPO' && claude -p ping)"* ]]
  [[ "$output" != *"$WT"* ]]
}

@test "emit-wrappers is idempotent" {
  bash "$EMIT"
  cp .git/gitlore-pre-push .git/gitlore-pre-push.before
  bash "$EMIT"
  diff .git/gitlore-pre-push .git/gitlore-pre-push.before
}

@test "emit-wrappers in a linked worktree writes to the shared common dir, not the gitlink file" {
  echo seed > f && git add f && git commit -q -m seed
  WT="$TMP_REPO-wt"
  git worktree add -q -b feat "$WT" >/dev/null
  ( cd "$WT" && bash "$EMIT" )
  # The wrapper must land in the shared common dir (= the main worktree's .git),
  # NOT next to the gitlink file (which would fail to write).
  [ -x "$TMP_REPO/.git/gitlore-pre-push" ]
}
