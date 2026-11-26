#!/usr/bin/env bats
# scripts/vibe/install.sh: the Mistral Vibe wiring. The repository arm writes
# what the CC SessionStart does per session — hooksDir, the mask exclude, the
# AGENTS.md store line — and the plugin arm installs from a release snapshot,
# never a live checkout.
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures

setup() {
  BATS_RUN_TMPDIR="$BATS_TEST_TMPDIR/run"
  mkdir -p "$BATS_RUN_TMPDIR"
  VIBE_HOME="$BATS_TEST_TMPDIR/vibehome"
  export VIBE_HOME
  setup_tmp_repo
  make_parent_with_memory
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
  grep -Fqx "command = \"$PLUGIN_ROOT/scripts/vibe-hooks/subagent-store-line.sh\"" "$TMP_REPO/.vibe/hooks.toml"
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

@test "wiring: --user writes the hook block into the Vibe home and removes the repo block" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)" --user
  grep -Fqx 'name = "gitlore:subagent-store-line"' "$VIBE_HOME/hooks.toml"
  [ ! -e "$TMP_REPO/.vibe/hooks.toml" ]
}

@test "wiring: a plain run after --user moves the hook block back to the repository" {
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)" --user
  [ -f "$VIBE_HOME/hooks.toml" ]
  run -0 bash "$INSTALL" --plugin "$(fake_plugin)"
  [ ! -e "$VIBE_HOME/hooks.toml" ]
  grep -Fqx 'name = "gitlore:subagent-store-line"' "$TMP_REPO/.vibe/hooks.toml"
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

@test "plugin: bootstraps the installation from the newest release snapshot" {
  origin="$BATS_TEST_TMPDIR/origin.git"
  git clone -q --no-hardlinks "$PLUGIN_ROOT" "$origin"
  # plugin.json is tracked on dev (1bae97b7), so the clone's HEAD already has
  # the manifest the dist tree carries; tag it as the fixture's snapshot.
  git -C "$origin" tag dist-v9.9.9
  plain="$BATS_TEST_TMPDIR/plain-repo"
  git init -q "$plain"
  run -0 bash -c "cd '$plain' && GITLORE_VIBE_ORIGIN='$origin' bash '$INSTALL'"
  # One fixed directory below the Vibe home: the stable path the brief asks for.
  [ -f "$VIBE_HOME/plugins/gitlore/plugin.json" ]
  [[ "$output" == *"registers no gitlore-memory submodule"* ]]
  run git -C "$VIBE_HOME/plugins/gitlore" describe --tags --exact-match
  [ "$output" = "dist-v9.9.9" ]
}

@test "plugin: --tag updates an existing installation onto the named snapshot" {
  origin="$BATS_TEST_TMPDIR/origin.git"
  git clone -q --no-hardlinks "$PLUGIN_ROOT" "$origin"
  git -C "$origin" tag dist-v0.0.1
  git -C "$origin" commit -q --allow-empty -m 'newer snapshot' && git -C "$origin" tag dist-v0.0.2
  plain="$BATS_TEST_TMPDIR/plain-repo"
  git init -q "$plain"
  GITLORE_VIBE_ORIGIN="$origin" bash -c "cd '$plain' && bash '$INSTALL'" > /dev/null
  run -0 bash -c "cd '$plain' && GITLORE_VIBE_ORIGIN='$origin' bash '$INSTALL' --tag dist-v0.0.1"
  [ -f "$VIBE_HOME/plugins/gitlore/plugin.json" ]
  run git -C "$VIBE_HOME/plugins/gitlore" describe --tags --exact-match
  [ "$output" = "dist-v0.0.1" ]
}
