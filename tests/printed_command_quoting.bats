#!/usr/bin/env bats
# A command a report prints for a human to paste quotes each path, so a repo
# path holding a space, a double quote, a `$` or a backtick still reaches the
# directory the line names. Each test moves the fixture root to such a path,
# makes the report print its commands, and runs them through bash as printed.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154,SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/divergence-fixtures
load helpers/tier-divergence
load helpers/cc-hook-session-start
load helpers/merge-memory
load helpers/add-tier

# The fixture root moves to a path holding a space, `"`, `$` and a backtick;
# called first in a test.
hostile_repo() {
  local outer="$BATS_TEST_TMPDIR/outer dir"
  mkdir -p "$outer"
  rm -rf "$TMP_REPO"
  # shellcheck disable=SC2016,SC2089 # the literal `"`, `$` and backtick are the point
  TMP_REPO="$outer"'/proj "q" $HOME `id` dir'
  MEMORY_REMOTE="$TMP_REPO/.memory-remote.git"
  # shellcheck disable=SC2090 # a path, never word-split or re-parsed
  export MEMORY_REMOTE
  mkdir "$TMP_REPO"
  cd "$TMP_REPO" || return 1
  git init -q -b main
  git config user.email "test@example.com"
  git config user.name "Test"
}

# Leave HEAD of store $1 mid-merge with no state file: a merge begun by hand.
hand_merge() {
  local store="$1" base side
  base=$(git -C "$store" rev-parse HEAD)
  git -C "$store" checkout -q --detach
  printf 'side\n' > "$store/side.md"
  git -C "$store" add side.md
  git -C "$store" commit -qm "a sideways commit"
  side=$(git -C "$store" rev-parse HEAD)
  git -C "$store" checkout -q --detach "$base"
  git -C "$store" merge -q --no-commit --no-ff "$side"
  [ -n "$(git -C "$store" rev-parse -q --verify MERGE_HEAD)" ]
}

# Run SessionStart; $sys and $ctx are the two channels.
session_start() {
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  export GITLORE_LAUNCHED=1
  run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  sys=$(jq -r '.systemMessage // ""' <<<"$output")
  ctx=$(jq -r '.hookSpecificOutput.additionalContext // ""' <<<"$output")
}

# The `cd` of printed command $1 reaches the repo: its prefix up to the first
# ` && ` runs through bash and lands in $TMP_REPO.
cd_reaches_repo() {
  local cmd="$1" got
  got=$(bash -c "${cmd%% && *} && pwd -P") || { printf 'cd failed: %s\n' "$cmd" >&2; return 1; }
  [ "$got" = "$(cd "$TMP_REPO" && pwd -P)" ] || { printf 'cd landed in %s: %s\n' "$got" "$cmd" >&2; return 1; }
}

@test "memory's hand-run merge remedies, over a hostile repo path, run through bash as printed" {
  hostile_repo
  make_parent_with_memory
  hand_merge memory
  session_start
  look_cmd=$(printed_commands "$ctx" | grep -F 'status --short' | head -n 1)
  undo_cmd=$(printed_commands "$ctx" | grep -F 'merge --abort' | head -n 1)
  [ -n "$look_cmd" ]
  [ -n "$undo_cmd" ]
  run --separate-stderr bash -c "$look_cmd"
  [ "$status" -eq 0 ] || { printf 'look failed: %s\n%s\n' "$look_cmd" "$stderr" >&2; return 1; }
  [[ "$output" == *"side.md"* ]]
  run --separate-stderr bash -c "$undo_cmd"
  [ "$status" -eq 0 ] || { printf 'undo failed: %s\n%s\n' "$undo_cmd" "$stderr" >&2; return 1; }
  [ -z "$(git -C memory rev-parse -q --verify MERGE_HEAD)" ]
}

@test "memory's prepared-merge remedies, over a hostile repo path, enter the repo as printed" {
  hostile_repo
  wire_memory_remote
  printf 'local only\n' > memory/local-only.md
  git -C memory add local-only.md
  git -C memory commit -qm "a root-only fact"
  git -C memory push -q . HEAD:refs/heads/live
  push_memory_fact
  run bash "$CMD"
  [ "$status" -ne 0 ]
  session_start
  cont_cmd=$(printed_commands "$ctx" | grep -F 'continue-after-merge' | head -n 1)
  abort_cmd=$(printed_commands "$ctx" | grep -F 'abort-merge' | head -n 1)
  [ -n "$cont_cmd" ]
  [ -n "$abort_cmd" ]
  cd_reaches_repo "$cont_cmd"
  run --separate-stderr bash -c "$abort_cmd"
  [ "$status" -eq 0 ] || { printf 'abort failed: %s\n%s\n' "$abort_cmd" "$stderr" >&2; return 1; }
  [ -z "$(git -C memory rev-parse -q --verify MERGE_HEAD)" ]
}

@test "a tier's hand abort, over a hostile repo path, runs through bash as printed" {
  hostile_repo
  make_parent_with_memory
  mount_tier_at_live ddaanet
  advance_branch_with_file memory/ddaanet live other.md body "sideways" live
  echo "- [org fact](f.md) — ours" >> memory/ddaanet/MEMORY.md
  commit_sections "memory: record the org fact"
  merge_gate || true
  [ -n "$(git -C memory/ddaanet rev-parse -q --verify MERGE_HEAD)" ]
  session_start
  for channel in "$sys" "$ctx"; do
    abort_cmd=$(printed_commands "$channel" | grep -F 'merge --abort' | head -n 1)
    [ -n "$abort_cmd" ]
    cd_reaches_repo "$abort_cmd"
  done
  run --separate-stderr bash -c "$abort_cmd"
  [ "$status" -eq 0 ] || { printf 'abort failed: %s\n%s\n' "$abort_cmd" "$stderr" >&2; return 1; }
  [ -z "$(git -C memory/ddaanet rev-parse -q --verify MERGE_HEAD)" ]
}

@test "add-tier's hand-run merge remedies, over a hostile store path, run through bash as printed" {
  hostile_repo
  # shellcheck disable=SC2016 # the literal `$` and backtick are the point
  store='mem "q" $HOME `id` dir'
  make_parent_with_memory "$store"
  cd "$TMP_REPO"
  hand_merge "$store"
  bare=$(make_tier_remote ddaanet)
  INTENT="$BATS_TEST_TMPDIR/intent"
  printf '%s\n' mode=mount name=ddaanet "url=$bare" > "$INTENT"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"did not prepare"* ]]
  look_cmd=$(printf '%s\n' "$output" | sed -n 's/^ *\(git -C .* status --short\)$/\1/p' | head -n 1)
  undo_cmd=$(printf '%s\n' "$output" | sed -n 's/^ *\(git -C .* merge --abort\)$/\1/p' | head -n 1)
  [ -n "$look_cmd" ]
  [ -n "$undo_cmd" ]
  run --separate-stderr bash -c "$look_cmd"
  [ "$status" -eq 0 ] || { printf 'look failed: %s\n%s\n' "$look_cmd" "$stderr" >&2; return 1; }
  run --separate-stderr bash -c "$undo_cmd"
  [ "$status" -eq 0 ] || { printf 'undo failed: %s\n%s\n' "$undo_cmd" "$stderr" >&2; return 1; }
  [ -z "$(git -C "$store" rev-parse -q --verify MERGE_HEAD)" ]
}
