#!/usr/bin/env bats
# SessionStart reports files left in Claude Code's default memory directory,
# which are outside git memory, and changes nothing there.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/divergence-fixtures
load helpers/cc-hook-session-start

setup() {
  setup_tmp_repo
  isolate_home
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  export HOME="$BATS_TEST_TMPDIR/fake home"
  STRAY="$HOME/.claude/projects/$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')/memory"
  mkdir -p "$(dirname "$STRAY")"
  make_parent_with_memory
}

# The name, size and checksum of every file under the directory, in order.
stray_state() { (cd "$STRAY" && find . -type f -exec cksum {} + | LC_ALL=C sort); }

# Run the hook, check the directory is as it was, and check the one notice on
# each channel counts "$1" (`1 file`, `2 files`) and names the directory.
assert_stray_notice() {
  local before
  before=$(stray_state)
  start_session
  [ "$(stray_state)" = "$before" ]
  jq -e --arg line "gitlore: $1 in $STRAY, outside git memory." \
    '[.systemMessage | split("\n\n")[] | select(contains("outside git memory"))] == [$line]' <<<"$output"
  jq -e --arg what "holds $1 outside the memory store" --arg dir "$STRAY" \
    '[.hookSpecificOutput.additionalContext | split("\n\n")[] | select(contains($what))]
     | length == 1 and (.[0] | contains($dir) and contains("gitlore:memory-writing"))' <<<"$output"
}

# The session reported as it does every time, and named the directory nowhere.
assert_no_stray_notice() {
  start_session
  assert_memory_in_sync "$output"
  jq -e --arg dir "$STRAY" '(.systemMessage + .hookSpecificOutput.additionalContext) | contains($dir) | not' <<<"$output"
}

# The note as releases before the submodule lost its identifier wrote it.
write_early_note() {
  mkdir -p "$STRAY"
  cat > "$STRAY/MEMORY.md" <<'NOTE'
# Memory migrated in-tree

This project's auto-memory was migrated in-tree by `/gitlore:install`. It now
lives in the `gitlore-memory` submodule, versioned in git alongside the code.

Do not add memory here. Launch Claude Code through the gitlore `claude` shim so
memory is redirected into the submodule. New files appearing in this directory
mean a session was started without the launcher — see the gitlore SessionStart
warning for how to activate it.
NOTE
}

@test "facts with no note are reported on both channels and left as they are" {
  mkdir -p "$STRAY/sub dir"
  printf 'index\n' > "$STRAY/MEMORY.md"
  printf 'fact\n' > "$STRAY/sub dir/a fact.md"
  assert_stray_notice "2 files"
}

@test "a file beside the untouched note is reported, the note not counted" {
  gitlore_mark_migrated "$STRAY"
  printf 'fact\n' > "$STRAY/a fact.md"
  assert_stray_notice "1 file"
}

@test "lines added to the note are reported" {
  gitlore_mark_migrated "$STRAY"
  printf -- '- [a fact](a%%20fact.md)\n' >> "$STRAY/MEMORY.md"
  assert_stray_notice "1 file"
  write_early_note
  printf 'a fact\n' >> "$STRAY/MEMORY.md"
  assert_stray_notice "1 file"
}

@test "a missing directory, an empty one and an untouched note are silent" {
  [ ! -e "$STRAY" ]
  assert_no_stray_notice
  [ ! -e "$STRAY" ]
  mkdir "$STRAY"
  assert_no_stray_notice
  gitlore_mark_migrated "$STRAY"
  assert_no_stray_notice
  write_early_note
  assert_no_stray_notice
  # The same directory speaks once it holds a fact.
  printf 'fact\n' > "$STRAY/a fact.md"
  assert_stray_notice "1 file"
}

# Claude Code keeps a lock of its own there, `.consolidate-lock`.
@test "a hidden file is not a fact" {
  write_early_note
  : > "$STRAY/.consolidate-lock"
  assert_no_stray_notice
}

@test "an unredirected session gets the launcher notice, then the files" {
  mkdir "$STRAY"
  printf 'fact\n' > "$STRAY/a fact.md"
  enable_gitlore
  unset GITLORE_LAUNCHED
  run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  for channel in .systemMessage .hookSpecificOutput.additionalContext; do
    jq -e --arg dir "$STRAY" "$channel"' | split("\n\n")
      | (map(contains("remote-control")) | index(true)) as $launcher
      | (map(contains($dir)) | index(true)) as $files
      | $launcher != null and $files == $launcher + 1' <<<"$output"
  done
}

# Claude Code keys the directory on the main worktree.
@test "a linked worktree reports the main worktree's directory" {
  mkdir "$STRAY"
  printf 'fact\n' > "$STRAY/a fact.md"
  WT="$TMP_REPO-wt"
  git worktree add -q -b feat-x "$WT"
  cd "$WT"
  export CLAUDE_PROJECT_DIR="$WT"
  assert_stray_notice "1 file"
}
