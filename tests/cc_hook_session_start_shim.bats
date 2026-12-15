#!/usr/bin/env bats
# SessionStart reports an installed launcher shim, per-repo or global, that
# differs from the plugin's, with the copy command to run verbatim, and
# rewrites neither.
# shellcheck disable=SC2154,SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/cc-hook-session-start

setup() {
  setup_tmp_repo
  isolate_home
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  export HOME="$BATS_TEST_TMPDIR/fake home"
  export GITLORE_HOME="$HOME/.gitlore"
  mkdir -p "$HOME"
  make_parent_with_memory
}

# An outdated shim at $1: the plugin's with one line changed.
install_old_shim() {
  mkdir -p "$(dirname "$1")"
  { cat "$PLUGIN_ROOT/scripts/install/launcher-shim"; echo '# outdated'; } > "$1"
  chmod 755 "$1"
}

# The copy command the user's line prints, one indented line after `run:`.
printed_copy_command() {
  jq -r '.systemMessage | split("\n\n") | map(select(contains("launcher shim")))[0] | split("\n")[-1] | ltrimstr("  ")' <<<"$output"
}

assert_copy_notice() {
  local shim="$1" before cmd
  before=$(cksum < "$shim")
  start_session
  [ "$(cksum < "$shim")" = "$before" ]
  jq -e --arg p "$shim" '[.systemMessage | split("\n\n")[] | select(contains("launcher shim"))] | length == 1 and (.[0] | contains($p))' <<<"$output"
  jq -e --arg p "$shim" '[.hookSpecificOutput.additionalContext | split("\n\n")[] | select(contains("launcher shim"))] | length == 1 and (.[0] | contains($p))' <<<"$output"
  cmd=$(printed_copy_command)
  [[ "$cmd" == tmp=\$\(mktemp\ * ]]
  # Verbatim, from an unrelated directory: what the reader does with it.
  (cd / && eval "$cmd")
  cmp -s "$shim" "$PLUGIN_ROOT/scripts/install/launcher-shim"
  [ -x "$shim" ]
}

@test "a per-repo shim that differs from the plugin's is reported with a copy command" {
  install_old_shim "$TMP_REPO/.gitlore/bin/claude"
  assert_copy_notice "$TMP_REPO/.gitlore/bin/claude"
}

@test "a global shim that differs from the plugin's is reported with a copy command" {
  install_old_shim "$GITLORE_HOME/bin/claude"
  assert_copy_notice "$GITLORE_HOME/bin/claude"
}

@test "shims identical to the plugin's, or absent, are not reported" {
  start_session
  assert_memory_in_sync "$output"
  assert_lacks_on_both_channels "launcher shim"
  mkdir -p .gitlore/bin "$GITLORE_HOME/bin"
  cp "$PLUGIN_ROOT/scripts/install/launcher-shim" .gitlore/bin/claude
  cp "$PLUGIN_ROOT/scripts/install/launcher-shim" "$GITLORE_HOME/bin/claude"
  start_session
  assert_memory_in_sync "$output"
  assert_lacks_on_both_channels "launcher shim"
}

@test "the printed copy replaces a symlinked shim and leaves its target alone" {
  install_old_shim "$BATS_TEST_TMPDIR/dotfiles-claude"
  mkdir -p .gitlore/bin
  ln -s "$BATS_TEST_TMPDIR/dotfiles-claude" .gitlore/bin/claude
  before=$(cksum < "$BATS_TEST_TMPDIR/dotfiles-claude")
  start_session
  cmd=$(printed_copy_command)
  (cd / && eval "$cmd")
  [ "$(cksum < "$BATS_TEST_TMPDIR/dotfiles-claude")" = "$before" ]
  [ ! -L .gitlore/bin/claude ]
  cmp -s .gitlore/bin/claude "$PLUGIN_ROOT/scripts/install/launcher-shim"
}

@test "the printed copy does not write through a planted symlink beside the shim" {
  install_old_shim .gitlore/bin/claude
  printf 'precious\n' > "$BATS_TEST_TMPDIR/victim"
  ln -s "$BATS_TEST_TMPDIR/victim" .gitlore/bin/claude.new
  start_session
  cmd=$(printed_copy_command)
  (cd / && eval "$cmd")
  [ "$(cat "$BATS_TEST_TMPDIR/victim")" = precious ]
  cmp -s .gitlore/bin/claude "$PLUGIN_ROOT/scripts/install/launcher-shim"
}
