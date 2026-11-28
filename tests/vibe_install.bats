#!/usr/bin/env bats
# scripts/vibe/install.sh: the Mistral Vibe wiring. The repository arm writes
# what the CC SessionStart does per session — hooksDir, the mask exclude, the
# AGENTS.md store line — and the plugin arm installs from a release snapshot,
# never a live checkout.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/vibe

setup() {
  setup_vibe_fixture
  INSTALL="$PLUGIN_ROOT/scripts/vibe/install.sh"
}

teardown() { teardown_tmp_repo; }

# The installed plugin for --plugin mode: the checkout itself ships the same
# scripts/git-hooks layout the dist snapshot does.
fake_plugin() { echo "$PLUGIN_ROOT"; }

@test "wiring: pins hooksDir at the plugin's git-hooks dir" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  run git -C "$TMP_REPO" config gitlore.hooksDir
  [ "$output" = "$PLUGIN_ROOT/scripts/git-hooks" ]
}

@test "refuses a clone whose memory submodule is not materialized, wiring nothing" {
  # A clone without --recurse-submodules: the gitlink and .gitmodules stay,
  # the store directory is empty.
  find "$TMP_REPO/memory" -mindepth 1 -delete
  run --separate-stderr bash "$INSTALL" --plugin "$(fake_plugin)"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"'memory' is registered as a submodule but not checked out here."* ]]
  [[ "$stderr" == *"git submodule update --init -- memory"* ]]
  [ ! -e "$TMP_REPO/AGENTS.md" ]
  [ ! -e "$TMP_REPO/.vibe/hooks.toml" ]
  run git -C "$TMP_REPO" config --get gitlore.hooksDir
  [ "$status" -ne 0 ]
}

@test "wiring: writes the managed store line into AGENTS.md once, idempotently" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  grep -Fqx '<!-- gitlore: managed -->' "$TMP_REPO/AGENTS.md"
  grep -Fx 'gitlore: the memory store is at memory — skills and commands that open it or run a command on it use this path; resolve it against the repository root.' "$TMP_REPO/AGENTS.md"
  cp "$TMP_REPO/AGENTS.md" "$BATS_TEST_TMPDIR/first"
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  cmp "$TMP_REPO/AGENTS.md" "$BATS_TEST_TMPDIR/first"
}

@test "wiring: replaces a stale managed block instead of accreting a second" {
  printf 'the loader line.\n\n<!-- gitlore: managed -->\ngitlore: the memory store is at .claude/memory — skills and commands that open it or run a command on it use this path; resolve it against the repository root.\n' > "$TMP_REPO/AGENTS.md"
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  run awk '
    /<!-- gitlore: managed -->/ { n++ }
    /gitlore: the memory store is at / { lines++ }
    END { print n, lines }
  ' "$TMP_REPO/AGENTS.md"
  [ "$output" = "1 1" ]
  grep -Fqx 'gitlore: the memory store is at memory — skills and commands that open it or run a command on it use this path; resolve it against the repository root.' "$TMP_REPO/AGENTS.md"
  grep -Fx 'the loader line.' "$TMP_REPO/AGENTS.md"
}

@test "wiring: writes the mask block into the memory store's exclude" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  run git -C "$TMP_REPO/memory" rev-parse --git-path info/exclude
  # git-path answers absolutely for a linked submodule directory.
  grep -Fq 'sandbox masks' "$output"
}

@test "wiring: default writes the managed hook block into the repository's .vibe/hooks.toml" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  grep -Fqx '# BEGIN gitlore: managed (replaced by scripts/vibe/install.sh)' "$TMP_REPO/.vibe/hooks.toml"
  grep -Fqx '[[hooks]]' "$TMP_REPO/.vibe/hooks.toml"
  # Five hooks: the D93 store line, the D94 index-sync pre/post and compose
  # adapters, the D95 upgrade notice.
  grep -Fqx 'name = "gitlore:subagent-store-line"' "$TMP_REPO/.vibe/hooks.toml"
  for n in gitlore:index-sync-pre gitlore:index-sync-post gitlore:index-compose gitlore:plugin-upgrade; do
    grep -Fqx "name = \"$n\"" "$TMP_REPO/.vibe/hooks.toml"
  done
  grep -Fqx 'type = "pre_tool"' "$TMP_REPO/.vibe/hooks.toml"
  grep -Fqx 'type = "post_tool"' "$TMP_REPO/.vibe/hooks.toml"
  grep -Fqx 'match = "task"' "$TMP_REPO/.vibe/hooks.toml"
  # The unquoted heredoc's `\$` → `$` collapse is what keeps these lines
  # TOML-valid and the regexes live; pin both spellings.
  grep -Fqx 'match = "re:^(edit|write_file|bash)$"' "$TMP_REPO/.vibe/hooks.toml"
  grep -Fqx 'match = "re:^(read_file|edit|write_file|bash)$"' "$TMP_REPO/.vibe/hooks.toml"
  grep -Fqx "command = \"'$PLUGIN_ROOT/scripts/vibe-hooks/subagent-store-line.sh'\"" "$TMP_REPO/.vibe/hooks.toml"
  grep -Fqx '# END gitlore: managed' "$TMP_REPO/.vibe/hooks.toml"
  cp "$TMP_REPO/.vibe/hooks.toml" "$BATS_TEST_TMPDIR/first"
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  cmp "$TMP_REPO/.vibe/hooks.toml" "$BATS_TEST_TMPDIR/first"
}

@test "wiring: hook-block replacement keeps foreign hooks beside the managed one" {
  mkdir -p "$TMP_REPO/.vibe"
  printf '%s\n\n[[hooks]]\nname = "user-lint"\ntype = "post_tool"\ncommand = "lint"\n' 'their guard' \
    > "$TMP_REPO/.vibe/hooks.toml"
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  grep -Fqx 'their guard' "$TMP_REPO/.vibe/hooks.toml"
  grep -Fqx 'name = "user-lint"' "$TMP_REPO/.vibe/hooks.toml"
  run grep -c 'name = "gitlore:subagent-store-line"' "$TMP_REPO/.vibe/hooks.toml"
  [ "$output" = 1 ]
}

@test "wiring: --user writes the hook block into the Vibe home and keeps an existing repo block" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)" --user
  grep -Fqx 'name = "gitlore:subagent-store-line"' "$VIBE_HOME/hooks.toml"
  grep -Fqx 'name = "gitlore:subagent-store-line"' "$TMP_REPO/.vibe/hooks.toml"
}

@test "wiring: a plain run keeps an existing user-wide block, which another repository relies on" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)" --user
  [ -f "$VIBE_HOME/hooks.toml" ]
  before=$(cat "$VIBE_HOME/hooks.toml")
  run --separate-stderr bash "$INSTALL" --plugin "$(fake_plugin)"
  [ "$status" -eq 0 ]
  [ "$(cat "$VIBE_HOME/hooks.toml")" = "$before" ]
  grep -Fqx 'name = "gitlore:subagent-store-line"' "$TMP_REPO/.vibe/hooks.toml"
  [[ "$output$stderr" != *removed* ]]
}

@test "wiring: an unterminated managed block refuses and nothing is lost" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  # A merge conflict or a hand edit can leave BEGIN without its END; the
  # lines after the loose marker are foreign and must survive the refusal.
  local hooks_file="$TMP_REPO/.vibe/hooks.toml"
  sed '/# END gitlore: managed/d' "$hooks_file" > "$hooks_file.tmp"
  printf '\n[[hooks]]\nname = "foreign-after-the-block"\n' >> "$hooks_file.tmp"
  mv "$hooks_file.tmp" "$hooks_file"
  run ! bash "$INSTALL" --plugin "$(fake_plugin)"
  grep -Fqx 'name = "foreign-after-the-block"' "$hooks_file"
  grep -Fq '# BEGIN gitlore: managed' "$hooks_file"
}

@test "wiring: a repo without the memory submodule wires no hooks user-wide either" {
  plain="$BATS_TEST_TMPDIR/plain-repo"
  git init -q "$plain"
  run -0 bash -c "cd '$plain' && bash '$INSTALL' --plugin '$(fake_plugin)' --user"
  [ ! -e "$VIBE_HOME/hooks.toml" ]
  [ ! -e "$plain/.vibe" ]
  [ -z "$(git -C "$plain" config gitlore.hooksDir || true)" ]
  [[ "$output" == *"registers no gitlore-memory submodule"* ]]
}

@test "wiring: a repo without the memory submodule wires nothing" {
  plain="$BATS_TEST_TMPDIR/plain-repo"
  git init -q "$plain"
  run -0 bash -c "cd '$plain' && bash '$INSTALL' --plugin '$(fake_plugin)'"
  [ -z "$(git -C "$plain" config gitlore.hooksDir || true)" ]
  [ ! -e "$plain/AGENTS.md" ]
  [[ "$output" == *"registers no gitlore-memory submodule"* ]]
}

@test "wiring: a linked worktree is refused with the main worktree named" {
  git -C "$TMP_REPO" worktree add -q "$BATS_TEST_TMPDIR/linked"
  run bash -c "cd '$BATS_TEST_TMPDIR/linked' && bash '$INSTALL' --plugin '$(fake_plugin)'"
  [ "$status" -ne 0 ]
  [[ "$output" == *"from the main worktree"* ]]
}

@test "wiring: --plugin without gitlore scripts is refused" {
  empty="$BATS_TEST_TMPDIR/not-a-plugin"
  mkdir -p "$empty"
  run bash "$INSTALL" --plugin "$empty"
  [ "$status" -ne 0 ]
}

# A release-snapshot origin: three dist tags, whose version order differs from
# the lexical one (0.0.10 sorts below 0.0.2 as text), and a default-branch
# HEAD past the newest tag, so only a tag-aware install lands on a tag.
make_dist_origin() {
  origin="$BATS_TEST_TMPDIR/origin.git"
  # --no-tags: a release tag on the checkout's HEAD would land on the commit
  # dist-v0.0.1 tags below, and describe --exact-match could name it instead.
  git clone -q --depth 1 --no-tags "file://$PLUGIN_ROOT" "$origin"
  git -C "$origin" config user.name tester
  git -C "$origin" config user.email tester@example.invalid
  git -C "$origin" tag dist-v0.0.1
  git -C "$origin" commit -q --allow-empty -m 'snapshot 2'
  git -C "$origin" tag dist-v0.0.2
  git -C "$origin" commit -q --allow-empty -m 'snapshot 10'
  git -C "$origin" tag dist-v0.0.10
  git -C "$origin" commit -q --allow-empty -m 'unreleased work'
  plain="$BATS_TEST_TMPDIR/plain-repo"
  git init -q "$plain"
}

# Nothing of the repository wiring exists after a refused install.
assert_nothing_wired() {
  [ ! -e "$TMP_REPO/AGENTS.md" ]
  [ ! -e "$TMP_REPO/.vibe/hooks.toml" ]
  [ -z "$(git -C "$TMP_REPO" config gitlore.hooksDir || true)" ]
}

@test "plugin: bootstraps the installation from the newest release snapshot" {
  make_dist_origin
  run -0 bash -c "cd '$plain' && GITLORE_VIBE_ORIGIN='$origin' bash '$INSTALL'"
  # One fixed directory below the Vibe home: the stable path the brief asks for.
  [ -f "$VIBE_HOME/plugins/gitlore/plugin.json" ]
  [[ "$output" == *"registers no gitlore-memory submodule"* ]]
  # The newest tag by version order, not the default-branch HEAD.
  run git -C "$VIBE_HOME/plugins/gitlore" describe --tags --exact-match
  [ "$output" = "dist-v0.0.10" ]
  [ "$(git -C "$VIBE_HOME/plugins/gitlore" rev-parse HEAD)" != "$(git -C "$origin" rev-parse HEAD)" ]
}

@test "plugin: a bootstrap with no dist tag in the origin refuses and wires nothing" {
  bare_origin="$BATS_TEST_TMPDIR/origin.git"
  git clone -q --depth 1 "file://$PLUGIN_ROOT" "$bare_origin"
  run ! env GITLORE_VIBE_ORIGIN="$bare_origin" bash "$INSTALL"
  [[ "$output" == *"dist-v"* ]]
  [ ! -e "$VIBE_HOME/plugins/gitlore" ]
  assert_nothing_wired
}

@test "plugin: a bootstrap from a missing origin fails with git's message and wires nothing" {
  run ! env GITLORE_VIBE_ORIGIN="$BATS_TEST_TMPDIR/nope.git" bash "$INSTALL"
  [[ "$output" == *"nope.git"* ]]
  assert_nothing_wired
}

@test "plugin: a bootstrap --tag that does not exist fails and wires nothing" {
  make_dist_origin
  run ! env GITLORE_VIBE_ORIGIN="$origin" bash "$INSTALL" --tag dist-v7.7.7
  [[ "$output" == *"dist-v7.7.7"* ]]
  assert_nothing_wired
}

@test "plugin: a bootstrap from a tree with no origin fails and wires nothing" {
  copy="$BATS_TEST_TMPDIR/no-origin"
  mkdir -p "$copy"
  cp -R "$PLUGIN_ROOT/scripts" "$copy/scripts"
  git init -q "$copy"
  run ! bash "$copy/scripts/vibe/install.sh"
  [[ "$output" == *"origin"* ]]
  assert_nothing_wired
}

@test "plugin: --tag updates an existing installation onto the named snapshot" {
  make_dist_origin
  GITLORE_VIBE_ORIGIN="$origin" bash -c "cd '$plain' && bash '$INSTALL'" > /dev/null
  run git -C "$VIBE_HOME/plugins/gitlore" describe --tags --exact-match
  [ "$output" = "dist-v0.0.10" ]
  run -0 bash -c "cd '$plain' && GITLORE_VIBE_ORIGIN='$origin' bash '$INSTALL' --tag dist-v0.0.1"
  [ -f "$VIBE_HOME/plugins/gitlore/plugin.json" ]
  run git -C "$VIBE_HOME/plugins/gitlore" describe --tags --exact-match
  [ "$output" = "dist-v0.0.1" ]
}

@test "plugin: an update --tag that does not exist fails and wires nothing" {
  make_dist_origin
  GITLORE_VIBE_ORIGIN="$origin" bash -c "cd '$plain' && bash '$INSTALL'" > /dev/null
  run ! bash "$INSTALL" --tag dist-v7.7.7
  [[ "$output" == *"dist-v7.7.7"* ]]
  assert_nothing_wired
  run git -C "$VIBE_HOME/plugins/gitlore" describe --tags --exact-match
  [ "$output" = "dist-v0.0.10" ]
}

@test "plugin: an update of an installation whose origin is gone fails and wires nothing" {
  make_dist_origin
  GITLORE_VIBE_ORIGIN="$origin" bash -c "cd '$plain' && bash '$INSTALL'" > /dev/null
  git -C "$VIBE_HOME/plugins/gitlore" remote remove origin
  run ! bash "$INSTALL" --tag dist-v0.0.1
  assert_nothing_wired
}

@test "script: runs bare, through its own shebang and exec bit" {
  [ -x "$INSTALL" ]
  run -0 "$INSTALL" --plugin "$(fake_plugin)"
  [ -f "$TMP_REPO/AGENTS.md" ]
}

@test "wiring: the closing notice says to relaunch with vibe -c, not to reload" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  [[ "$output" == *'vibe -c'* ]]
  [[ "$output" != *'/reload-plugins'* ]]
}

@test "wiring: hook commands survive a Vibe home with a space, a quote and a backslash" {
  VIBE_HOME=$(printf '%s/%s' "$BATS_TEST_TMPDIR" 'sp ace'\''q"b\s')
  export VIBE_HOME
  plug="$VIBE_HOME/plugins/gitlore"
  mkdir -p "$plug/scripts/git-hooks" "$plug/scripts/vibe-hooks"
  : > "$plug/scripts/git-hooks/pre-push"
  for n in subagent-store-line index-sync-pre index-sync-post index-compose plugin-upgrade; do
    printf '#!/bin/sh\necho "ran-%s"\n' "$n" > "$plug/scripts/vibe-hooks/$n.sh"
    chmod +x "$plug/scripts/vibe-hooks/$n.sh"
  done
  run -0 bash "$INSTALL"
  # The file parses as TOML, and each command, run through sh -c as a foreign
  # hook is, executes its own script.
  cmds="$BATS_TEST_TMPDIR/cmds"
  python3 -I -c '
import sys, tomllib
with open(sys.argv[1], "rb") as f:
    hooks = tomllib.load(f)["hooks"]
assert len(hooks) == 5, len(hooks)
for h in hooks:
    sys.stdout.write(h["command"] + "\0")
' "$TMP_REPO/.vibe/hooks.toml" > "$cmds"
  n=0
  while IFS= read -r -d '' c; do
    run -0 sh -c "$c"
    [[ "$output" == ran-* ]]
    n=$((n + 1))
  done < "$cmds"
  [ "$n" -eq 5 ]
}
