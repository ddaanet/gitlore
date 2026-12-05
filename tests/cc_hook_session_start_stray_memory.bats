#!/usr/bin/env bats
# SessionStart reports files left in Claude Code's default memory directory,
# which are outside git memory, and changes nothing there.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# Each @test is its own subshell, so SC2030/SC2031 are false positives here.
# shellcheck disable=SC2154,SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/divergence-fixtures
load helpers/tier-fixtures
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

# Claude Code keeps its projects under CLAUDE_CONFIG_DIR when that is set.
@test "files under CLAUDE_CONFIG_DIR's projects are reported, not those under HOME" {
  export CLAUDE_CONFIG_DIR="$BATS_TEST_TMPDIR/cfg dir"
  STRAY="$CLAUDE_CONFIG_DIR/projects/$(cc_key "$TMP_REPO")/memory"
  mkdir -p "$STRAY"
  printf 'fact\n' > "$STRAY/a fact.md"
  HOME_STRAY=$(cc_dir_of "$TMP_REPO")
  mkdir -p "$HOME_STRAY"
  printf 'decoy\n' > "$HOME_STRAY/decoy.md"
  assert_stray_notice "1 file"
  [[ "$output" == *"$STRAY"* ]]
  [[ "$output" != *"$HOME_STRAY"* ]]
}

# The Claude Code key of an ASCII path.
cc_key() { printf '%s' "$1" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g'; }

# The directory under the key of root "$1", as `gitlore_cc_memory_dir` names it.
cc_dir_of() { printf '%s/.claude/projects/%s/memory' "$HOME" "$(cc_key "$1")"; }

# What `report_stray_memory` says from the current directory: the one-line user
# report, empty when it reports nothing.
stray_report_here() {
  # shellcheck disable=SC2317  # called by report_stray_memory
  add_report_each() { printf '%s\n' "$1"; }
  report_stray_memory
}

# A linked worktree whose common dir is not named .git is keyed on the common
# dir itself, physical path: a worktree of a bare repo.
@test "a worktree of a bare repo is keyed on the bare repo" {
  bare="$BATS_TEST_TMPDIR/store.git"
  git clone -q --bare "$TMP_REPO" "$bare"
  bare=$(cd "$bare" && pwd -P)
  WT="$BATS_TEST_TMPDIR/bare wt"
  git -C "$bare" worktree add -q --detach "$WT"
  STRAY=$(cc_dir_of "$bare")
  mkdir -p "$STRAY"
  printf 'fact\n' > "$STRAY/a fact.md"
  cd "$WT"
  [ "$(stray_report_here)" = "gitlore: 1 file in $STRAY, outside git memory." ]
}

# A repo that is itself a submodule has a common dir named for its module, and
# its own checkout, not a linked worktree, is keyed on its own root.
@test "a submodule's own checkout is keyed on its root" {
  root=$(cd "$TMP_REPO/memory" && pwd -P)
  STRAY=$(cc_dir_of "$root")
  mkdir -p "$STRAY"
  printf 'fact\n' > "$STRAY/a fact.md"
  cd "$TMP_REPO/memory"
  [ "$(stray_report_here)" = "gitlore: 1 file in $STRAY, outside git memory." ]
}

# A linked worktree of a submodule keys on its common dir, a module under the
# parent's, which is not named .git.
@test "a linked worktree of a submodule is keyed on its module" {
  common=$(cd "$TMP_REPO/.git/modules/gitlore-memory" && pwd -P)
  WT="$BATS_TEST_TMPDIR/sub wt"
  git -C "$TMP_REPO/memory" worktree add -q --detach "$WT"
  STRAY=$(cc_dir_of "$common")
  mkdir -p "$STRAY"
  printf 'fact\n' > "$STRAY/a fact.md"
  cd "$WT"
  [ "$(stray_report_here)" = "gitlore: 1 file in $STRAY, outside git memory." ]
}

# The default directory, linked into the store, holds the store's own files.
@test "a directory that is a link into the memory store is silent" {
  ln -s "$TMP_REPO/memory" "$STRAY"
  [ -e "$TMP_REPO/memory/MEMORY.md" ]
  assert_no_stray_notice
}

@test "a link into the memory store is silent from a linked worktree" {
  ln -s "$TMP_REPO/memory" "$STRAY"
  WT="$TMP_REPO-wt"
  git worktree add -q -b feat-y "$WT"
  cd "$WT"
  export CLAUDE_PROJECT_DIR="$WT"
  assert_no_stray_notice
}

# A tier's git directory is under the store's.
@test "a link into a mounted tier is silent" {
  mount_tier_at_live ddaanet
  ln -s "$TMP_REPO/memory/ddaanet" "$STRAY"
  [ -e "$STRAY/MEMORY.md" ]
  assert_no_stray_notice
}

# A linked worktree has its own clone of the tier, under the store's `worktrees/`.
@test "a link into a linked worktree's tier is silent" {
  export GIT_ALLOW_PROTOCOL=file   # the hook clones the tier from a local path
  mount_tier_at_live ddaanet
  git add memory
  git commit -q -m "record the tier"
  WT="$TMP_REPO-wt"
  git worktree add -q -b feat-z "$WT"
  cd "$WT"
  export CLAUDE_PROJECT_DIR="$WT"
  start_session
  [ -e "$WT/memory/ddaanet/MEMORY.md" ]
  ln -s "$WT/memory/ddaanet" "$STRAY"
  assert_no_stray_notice
}

@test "a directory that cannot be entered does not end the session start" {
  [ "$(id -u)" -ne 0 ] || skip "root ignores permission bits"
  mkdir "$STRAY"
  chmod 000 "$STRAY"
  start_session
  chmod 700 "$STRAY"
  assert_memory_in_sync "$output"
}

# A link into another repository, such as a dotfiles repo, is still outside.
@test "a link into another git repository is reported" {
  dots="$BATS_TEST_TMPDIR/dotfiles"
  git init -q -b main "$dots"
  printf 'fact\n' > "$dots/a fact.md"
  git -C "$dots" add .
  git -C "$dots" commit -q -m dots
  ln -s "$dots" "$STRAY"
  n=$(find "$STRAY/." ! -type d ! -name '.*' | grep -c .)
  assert_stray_notice "$n files"
}
