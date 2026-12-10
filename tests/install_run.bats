#!/usr/bin/env bats
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/gh-mock

RUN_INSTALL="$PLUGIN_ROOT/scripts/install/run.sh"

setup() {
  setup_tmp_repo
  isolate_home
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  install_gh_mock
  export GH_MOCK_STDOUT_API_USER="alice"
  export GH_MOCK_REMOTE_URL="$TMP_REPO/.fake-gh-remote.git"
  git init -q --bare "$GH_MOCK_REMOTE_URL"
}
teardown() { teardown_tmp_repo; }

@test "install's writes outside the repo land under the test's HOME, none under the real one" {
  # Guards the isolation itself. If setup stopped redirecting HOME, XDG_DATA_HOME
  # or GITLORE_HOME, the real home would receive the direnv record or the shim and
  # the isolated one would stay empty — a deterministic miss, with no scan of the
  # real home to race other sessions.
  [[ "$HOME" == "$BATS_TEST_TMPDIR"/* ]]
  [[ "$XDG_DATA_HOME" == "$BATS_TEST_TMPDIR"/* ]]
  [[ "$XDG_CONFIG_HOME" == "$BATS_TEST_TMPDIR"/* ]]
  [[ "$GITLORE_HOME" == "$BATS_TEST_TMPDIR"/* ]]
  run bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  if command -v direnv >/dev/null 2>&1; then
    [ -n "$(find "$XDG_DATA_HOME/direnv/allow" -type f -print -quit)" ]
  else
    [ -x "$GITLORE_HOME/bin/claude" ]
  fi
}

@test "install creates gitlore-memory submodule at requested path" {
  run bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  [ -d memory ]
  run git config --file .gitmodules submodule.gitlore-memory.path
  [ "$output" = "memory" ]
}

@test "install works with a multi-component mempath (.claude/memory is a documented, supported layout)" {
  # The gitfile's "gitdir:" target is relative to the gitfile's own location, so
  # it depends on how many path components mempath has — a fixed one-component
  # "../" breaks for a nested path.
  run bash "$RUN_INSTALL" .claude/memory
  [ "$status" -eq 0 ]
  [ -f .claude/memory/.git ]
  [[ "$(cat .claude/memory/.git)" == "gitdir: ../../.git/modules/gitlore-memory" ]]
  # The gitfile resolves: an ordinary git command in the submodule must not error.
  git -C .claude/memory rev-parse HEAD
  [ "$(git -C .claude/memory rev-parse HEAD)" = "$(git -C .claude/memory rev-parse live)" ]
}

@test "install creates the live trunk and leaves memory detached at it" {
  bash "$RUN_INSTALL" memory
  run git -C memory branch --list live
  [[ "$output" == *live* ]]
  # Branch model (D17): no per-parent-branch working branch is created, and HEAD
  # is detached at live rather than attached to any branch.
  run git -C memory symbolic-ref -q HEAD
  [ "$status" -ne 0 ]
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
}

@test "install writes settings.json keys" {
  bash "$RUN_INSTALL" memory
  [ "$(jq -r '.gitlore.enabled' .claude/settings.json)" = "true" ]
  # D58: no precommit command is recorded, so only `enabled` is written; a memory commit is the agent's act.
  [ "$(jq -c '.gitlore | keys' .claude/settings.json)" = '["enabled"]' ]
}

@test "install takes no precommit-command argument: the second argument is the remote mode" {
  # The old second argument was the precommit command; remote mode and url
  # moved down one place. "local" in second position is the local-only mode.
  # The parent has an origin and the gh mock creates a remote, so auto mode
  # would replace the placeholder: only "local" read as the mode keeps it.
  git remote add origin "https://github.com/acme/project.git"
  log="$TMP_REPO/gh-calls.log"
  GH_MOCK_LOG="$log" bash "$RUN_INSTALL" memory local
  url=$(git config --file .gitmodules submodule.gitlore-memory.url)
  [[ "$url" == *"gitlore-placeholder"* ]]
}

@test "install emits the gate wrapper and leaves wiring the parent hook to the agent" {
  bash "$RUN_INSTALL" memory
  [ -x .git/gitlore-pre-push ]
  [ ! -e .git/hooks/pre-push ]
  [ ! -e .git/hooks/pre-commit ]
}

@test "install's output is enough to meet the hook contract: the verifier passes once the gate line is written" {
  bash "$RUN_INSTALL" memory local
  git commit -q --no-verify --allow-empty -m base
  verify="$PLUGIN_ROOT/bin/gitlore-verify-hook"
  run "$verify"
  [ "$status" -eq 1 ]
  [[ "$output" == *"hook never ran"* ]]
  # shellcheck disable=SC2016  # literal hook text; the hook expands it
  printf '#!/usr/bin/env sh\n"$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"\n' > .git/hooks/pre-push
  chmod +x .git/hooks/pre-push
  run "$verify"
  [ "$status" -eq 0 ]
}

@test "install refuses when memory path exists with content" {
  mkdir memory && touch memory/unrelated.txt
  run bash "$RUN_INSTALL" memory
  [ "$status" -ne 0 ]
}

@test "install refuses a path other than the recorded one, writing nothing" {
  bash "$RUN_INSTALL" "my notes" local
  git commit -q --no-verify -m "install gitlore"
  live=$(git -C "my notes" rev-parse live)
  before=$(find . -type f -exec cksum {} + | LC_ALL=C sort)
  run bash "$RUN_INSTALL" memory local
  [ "$status" -eq 2 ]
  [ ! -e memory ]
  [ "$(git -C "my notes" rev-parse live)" = "$live" ]
  [ "$(find . -type f -exec cksum {} + | LC_ALL=C sort)" = "$before" ]
  prefix="gitlore: nothing was installed: .gitmodules records the memory store at 'my notes', not 'memory'. Run instead: "
  [ "$output" = "${prefix}bash $(printf '%q' "$RUN_INSTALL") my\\ notes local" ]
  # The command it names runs as printed.
  run bash -c "${output#"$prefix"}"
  [ "$status" -eq 0 ]
  [ ! -e memory ]
}

@test "install leaves every hook manager's files and the repo's own hook byte for byte" {
  # A python3 that fails any import: wiring a YAML config would need it.
  stub="$BATS_TEST_TMPDIR/nopython"
  mkdir -p "$stub" .husky
  printf '#!/bin/sh\nexit 1\n' > "$stub/python3"
  chmod +x "$stub/python3"
  # One at a time: each is what a repo with that one system holds.
  for hook in lefthook.yml .overcommit.yml .husky/pre-push .git/hooks/pre-push; do
    printf '#!/bin/sh\nexec npm test\n' > "$hook"
    case "$hook" in *.yml) printf 'pre-commit: {}\n' > "$hook" ;; esac
    before=$(cksum "$hook")
    run env PATH="$stub:$PATH" bash "$RUN_INSTALL" memory local
    [ "$status" -eq 0 ]
    [ "$(cksum "$hook")" = "$before" ]
    rm "$hook"
    [ "$hook" != .husky/pre-push ] || rmdir .husky
  done
}

@test "install with no path argument uses the recorded path" {
  bash "$RUN_INSTALL" .claude/memory local
  run bash "$RUN_INSTALL"
  [ "$status" -eq 0 ]
  [ ! -e memory ]
  [ "$(git config --file .gitmodules submodule.gitlore-memory.path)" = .claude/memory ]
}

@test "the recorded-path check treats mempath as a literal, not a pattern" {
  bash "$RUN_INSTALL" memory
  for other in mem.ry 'mem*'; do
    run bash "$RUN_INSTALL" "$other"
    [ "$status" -eq 2 ]
    [[ "$output" == *"records the memory store at 'memory', not '$other'"* ]] || false
  done
}

@test "install resumes cleanly after partial prior run (module store absorbed, .gitmodules missing)" {
  # Simulate the state left by a partial install where steps 1-4 of init-submodule.sh
  # completed (gitdir absorbed, gitfile in place) but step 5 (.gitmodules write) was
  # interrupted (e.g. by a sandbox restriction).
  git init -q memory
  git -C memory config user.email "gitlore@local"
  git -C memory config user.name  "gitlore"
  echo "# Memory" > memory/MEMORY.md
  git -C memory add -A
  git -C memory commit -q -m "Initial memory"
  mkdir -p .git/modules/gitlore-memory
  cp -a memory/.git/. .git/modules/gitlore-memory/
  rm -rf memory/.git
  printf 'gitdir: ../.git/modules/gitlore-memory\n' > memory/.git
  git config -f .git/modules/gitlore-memory/config core.worktree "../../../memory"
  # .gitmodules intentionally absent — this is the partial-install state

  run bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  [ -f .gitmodules ]
  git config --file .gitmodules submodule.gitlore-memory.path | grep -qx memory
}

@test "install stages all artifacts it claims to leave staged" {
  bash "$RUN_INSTALL" memory
  staged=$(git diff --cached --name-only | LC_ALL=C sort | paste -sd, -)
  [ "$staged" = ".claude/settings.json,.envrc,.gitignore,.gitlore/bin/claude,.gitmodules,memory" ]
  [ -x .gitlore/bin/claude ]
}

@test "install stages memory as gitlink (mode 160000)" {
  bash "$RUN_INSTALL" memory
  run git ls-files --stage memory
  [[ "$output" == 160000\ * ]]
}

@test "install does not emit the embedded-git-repository advice" {
  # Paired over one fixture. The advice is git's, not gitlore's, so the only
  # way to pin that the refuted string is still live — and that a nested store
  # in THIS repo reaches the producer at all — is to stage one the plain way
  # first. Install then differs in exactly one thing, registering the store as a
  # gitlink, and must come out silent.
  git init -q -b main nested
  git -C nested config user.email test@example.com
  git -C nested config user.name Test
  printf 'x\n' > nested/f
  git -C nested add f
  git -C nested commit -qm x
  run --separate-stderr git add nested
  [[ "$output$stderr" == *"$GITLORE_T_EMBEDDED_REPO"* ]]
  git rm -q --cached -rf nested   # -f: the repo has no HEAD to compare against
  rm -rf nested

  output=$(bash "$RUN_INSTALL" memory 2>&1)
  [[ "$output" != *"$GITLORE_T_EMBEDDED_REPO"* ]]
}

@test "install is idempotent" {
  bash "$RUN_INSTALL" memory
  run bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
}

@test "install runs from a repo root reached through a symlink" {
  # git reports the toplevel with its symlinks resolved. A root-check against
  # the shell's logical `$PWD` refuses a caller standing exactly where it is
  # telling them to stand — macOS `$TMPDIR` is such a path, and so is a
  # symlinked home or checkout.
  link="$TMP_REPO.link"
  ln -s "$TMP_REPO" "$link"
  cd "$link"
  run bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  [ -d memory ]
  cd "$TMP_REPO"
  rm -f "$link"
}

@test "install refuses to run from a linked worktree" {
  git commit -q --allow-empty -m "base"
  wt="$TMP_REPO.wt"
  git worktree add -q "$wt"
  cd "$wt"
  run bash "$RUN_INSTALL" memory
  [ "$status" -ne 0 ]
  [[ "$output" == *"linked worktree"* ]]
  cd "$TMP_REPO"
  git worktree remove --force "$wt" 2>/dev/null || rm -rf "$wt"
}

@test "init-submodule refuses an unchecked-out registered submodule" {
  bash "$RUN_INSTALL" memory
  git commit --no-verify -q -m "install gitlore"
  # Registered in .gitmodules but not checked out here: empty dir, no .git.
  # Without the guard, git -C memory ops escape up to the parent repo.
  rm -rf memory && mkdir memory
  run bash "$PLUGIN_ROOT/scripts/install/init-submodule.sh" memory
  [ "$status" -ne 0 ]
  [[ "$output" == *"not checked out"* ]]
  # Escape-to-parent symptom: a 'live' branch leaking into the parent repo.
  run git show-ref --verify --quiet refs/heads/live
  [ "$status" -ne 0 ]
}

@test "install removes .gitmodules from .gitignore when present" {
  printf '.bash_profile\n.gitmodules\n.mcp.json\n' > .gitignore
  git add .gitignore
  git commit -q -m "Ignore sandbox artifacts"
  run bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  run grep -qx '\.gitmodules' .gitignore
  [ "$status" -ne 0 ]
  grep -qx '\.bash_profile' .gitignore  # other entries preserved
  staged=$(git diff --cached --name-only)
  [[ "$staged" == *".gitmodules"* ]]
}

@test "run.sh self-locates CLAUDE_PLUGIN_ROOT when unset in env" {
  unset CLAUDE_PLUGIN_ROOT
  run --separate-stderr bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  [ -f .claude/settings.json ]
  [ -d memory ]
}

@test "preflight warns when CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS is unset" {
  unset CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/install/preflight.sh"
  [ "$status" -eq 0 ]
  # The exact name the silent case refutes. A disjunction here would let the
  # warning drop the variable name and still satisfy this, leaving the negative
  # below watching a string nothing emits.
  [[ "$output$stderr" == *"CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS"* ]]
}

@test "preflight is silent when CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1" {
  export CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/install/preflight.sh"
  [ "$status" -eq 0 ]
  [[ "$output$stderr" != *"AGENT_TEAMS"* ]]
}

@test "install does not leave a stray blank line in .gitignore" {
  printf 'node_modules\n' > .gitignore
  bash "$RUN_INSTALL" memory
  # Verify the entries we expect are present
  grep -qx '.claude/settings.local.json' .gitignore
  grep -qx 'node_modules' .gitignore
  # Verify there are no empty lines (lines matching nothing — a line with only whitespace)
  run grep -qE '^\s*$' .gitignore
  [ "$status" -ne 0 ]
}

@test "run.sh's sandbox re-run line carries the mode and url it was given" {
  chmod 555 .git
  run --separate-stderr bash "$RUN_INSTALL" memory local
  [ "$status" -eq 3 ]
  [[ "$stderr" == *"  bash $(printf '%q' "$RUN_INSTALL") memory local" ]] || { chmod 755 .git; false; }
  run --separate-stderr bash "$RUN_INSTALL" memory url "https://example.com/a b.git"
  chmod 755 .git   # restore for teardown
  [ "$status" -eq 3 ]
  [[ "$stderr" == *"  bash $(printf '%q' "$RUN_INSTALL") memory url $(printf '%q' "https://example.com/a b.git")" ]]
}

@test "run.sh fails loudly with a paste-able command when repo root is unwritable" {
  # Make the git common dir unwritable so the probe trips before any mutation.
  chmod 555 .git
  run --separate-stderr bash "$RUN_INSTALL" memory
  chmod 755 .git   # restore for teardown
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"sandbox"* ]]
  [[ "$stderr" == *"$RUN_INSTALL"* ]]
  # Nothing was created before the loud failure.
  [ ! -d memory ]
  [ ! -f .claude/settings.json ]
}

@test "install refuses a leftover .git/modules/gitlore-memory when .gitmodules has no entry" {
  # A submodule removed earlier (entry and worktree gone), its git dir left behind.
  # Step 4 would copy the fresh store's git dir over that one.
  bash "$RUN_INSTALL" memory
  git commit --no-verify -q -m "install gitlore"
  old_head=$(cat .git/modules/gitlore-memory/HEAD)
  git rm -q -f --cached memory
  rm -rf memory .gitmodules
  printf 'marker\n' > .git/modules/gitlore-memory/leftover-marker
  before=$(find .git/modules/gitlore-memory -type f | LC_ALL=C sort)

  run bash "$RUN_INSTALL" store
  [ "$status" -ne 0 ]
  [[ "$output" == *".git/modules/gitlore-memory"* ]] || false
  [[ "$output" == *"rm -rf"* ]] || false
  # The old git dir is untouched and nothing was initialised at the new path.
  [ "$(cat .git/modules/gitlore-memory/HEAD)" = "$old_head" ]
  [ "$(find .git/modules/gitlore-memory -type f | LC_ALL=C sort)" = "$before" ]
  [ -f .git/modules/gitlore-memory/leftover-marker ]
  [ ! -e store ]
}

@test "the install command states the wiring contract: the gate command, and the verifier by plugin path" {
  cmd="$PLUGIN_ROOT/commands/install.md"
  # shellcheck disable=SC2016  # literal text the command file holds
  grep -qF '"$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"' "$cmd"
  # shellcheck disable=SC2016  # CC expands the variable, not this test
  grep -qF '"${CLAUDE_PLUGIN_ROOT}/bin/gitlore-verify-hook"' "$cmd"
  [ -x "$PLUGIN_ROOT/bin/gitlore-verify-hook" ]
}
