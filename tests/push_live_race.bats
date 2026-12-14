#!/usr/bin/env bats
# `live` is shared by every worktree of a store, so it can advance while a push
# of it is under way. What the push sends, what the record says and what
# `origin/live` names stay the same commit.

bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory

# Push memory with a `git` on PATH that advances memory's `live` just before the
# push itself runs, then print the push record.
push_while_live_advances() {
  local fakebin="$BATS_TEST_TMPDIR/fakebin"
  mkdir -p "$fakebin"
  cat > "$fakebin/git" <<'STUB'
#!/bin/sh
case " $* " in
  *" push --porcelain origin "*)
    next=$("$REAL_GIT" -C memory commit-tree -p live -m "from another worktree" 'live^{tree}') &&
      "$REAL_GIT" -C memory update-ref refs/heads/live "$next" || exit 99
    ;;
esac
exec "$REAL_GIT" "$@"
STUB
  chmod +x "$fakebin/git"
  REAL_GIT=$(command -v git) PATH="$fakebin:$PATH" bash -c '
    set -euo pipefail
    . "$1/scripts/lib/util.sh"
    . "$1/scripts/lib/log.sh"
    . "$1/scripts/lib/resolve.sh"
    gitlore_start_push_record
    gitlore_push_live memory
    cat "$GITLORE_PUSH_RECORD"
  ' _ "$PLUGIN_ROOT"
}

@test "a live advanced during the push does not part the record from the remote" {
  wire_memory_remote
  printf 'fact\n' > memory/FACT.md
  commit_memory_state "a fact"
  git -C memory push -q . HEAD:refs/heads/live
  old=$(git --git-dir="$MEMORY_REMOTE" rev-parse live)
  sent=$(git -C memory rev-parse live)

  run push_while_live_advances
  printf '%s\n' "$output"
  [ "$status" -eq 0 ]
  [ "$(git -C memory rev-parse live)" != "$sent" ]
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$sent" ]
  [ "$(git -C memory rev-parse origin/live)" = "$sent" ]
  [ "$output" = "$old $sent memory" ]
}

@test "a store with no live fails the push and says so" {
  wire_memory_remote
  git -C memory checkout -q --detach
  git -C memory branch -q -D live
  run bash -c '
    . "$1/scripts/lib/util.sh"
    . "$1/scripts/lib/log.sh"
    . "$1/scripts/lib/resolve.sh"
    gitlore_start_push_record
    gitlore_push_live memory
  ' _ "$PLUGIN_ROOT"
  printf '%s\n' "$output"
  [ "$status" -eq 1 ]
  [[ "$output" == *"src refspec live does not match any"* ]]
}
