#!/usr/bin/env bats
# `resolve.sh restore-aside <tag>` over a restore git refuses: a held index lock,
# reported as such with the command to run again, and a conflict, where git's
# hints contradict gitlore's steps and so reach the user only.
#
# shellcheck disable=SC2030,SC2031,SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/git-text

TAG=gitlore-resolve-1-2-3

setup() { setup_tmp_repo; }
teardown() { teardown_tmp_repo; }

# Memory's changes set aside under $TAG: a tracked edit, staged, and a new file.
set_aside() {
  make_parent_with_memory
  printf 'line\n' > memory/fact.md
  git -C memory add fact.md
  git -C memory commit -qm "a fact"
  printf 'set aside\n' > memory/fact.md
  git -C memory add fact.md
  printf 'spaced\n' > "memory/new fact.md"
  git -C memory stash push -q -u -m "$TAG"
}

# The same, then another wording committed, which `pop --index` refuses over.
set_aside_then_conflicting() {
  set_aside
  printf 'committed since\n' > memory/fact.md
  git -C memory commit -qam "another wording"
}

restore_aside() {
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" restore-aside "$TAG"
}

entry_kept() {
  [[ "$(git -C memory stash list --format=%gs)" == *": $TAG" ]] || { printf 'stash entries:\n%s\n' "$(git -C memory stash list)" >&2; return 1; }
}

# The report $stderr says the index could not be written and offers the same
# command again, with nothing about a kept entry to merge by hand.
reports_a_locked_index() {
  [[ "$stderr" == *"memory's index could not be written"* ]] || { printf 'no locked-index report:\n%s\n' "$stderr" >&2; return 1; }
  [[ "$stderr" == *"still set aside"*"$TAG"* ]]
  [[ "$(printed_commands "$stderr")" == *"restore-aside $TAG" ]]
  [[ "$stderr" != *"git kept the changes"* ]]
  [[ "$stderr" != *"stash drop"* ]]
}

# The report $stderr gives the steps over a kept entry and blames no lock.
reports_a_kept_entry() {
  [[ "$stderr" == *"git kept the changes set aside"* ]] || { printf 'no kept-entry report:\n%s\n' "$stderr" >&2; return 1; }
  [[ "$stderr" != *"could not be written"* ]]
}

@test "restore-aside over a held index lock keeps the entry, says to run it again, and the rerun restores everything" {
  export GITLORE_GIT_RETRY_SCHEDULE="0 0"
  set_aside
  lock="$(git -C memory rev-parse --absolute-git-dir)/index.lock"
  : > "$lock"
  CLAUDECODE=1 restore_aside
  [ "$status" -eq 1 ]
  reports_a_locked_index
  assert_git_output_saved "$stderr" "could not write index"
  entry_kept
  [ "$(cat memory/fact.md)" = line ]
  [ ! -e "memory/new fact.md" ]
  again=$(printed_commands "$stderr")
  rm "$lock"
  bash -c "$again"
  [ "$(git -C memory status --porcelain)" = "$(printf 'M  fact.md\n?? "new fact.md"')" ]
  [ "$(cat memory/fact.md)" = "set aside" ]
  [ "$(cat "memory/new fact.md")" = spaced ]
  [ -z "$(git -C memory stash list)" ]
}

@test "restore-aside whose fallback apply meets the lock reports the lock, not a kept entry" {
  export GITLORE_GIT_RETRY_SCHEDULE=0
  set_aside_then_conflicting
  refuse_git '*" stash apply "*' "error: could not write index"
  PATH="$SHIM:$PATH" CLAUDECODE='' restore_aside
  [ "$status" -eq 1 ]
  reports_a_locked_index
  [[ "$stderr" == *"git said:"*"could not write index"* ]]
  entry_kept
}

@test "restore-aside whose fallback apply cannot create the lock file reports the lock" {
  export GITLORE_GIT_RETRY_SCHEDULE=0
  set_aside_then_conflicting
  refuse_git '*" stash apply "*' "fatal: Unable to create '$PWD/.git/modules/memory/index.lock': File exists."
  PATH="$SHIM:$PATH" CLAUDECODE='' restore_aside
  [ "$status" -eq 1 ]
  reports_a_locked_index
  entry_kept
}

@test "restore-aside of a new file whose directory is now a file reports the kept entry, not a lock" {
  export GITLORE_GIT_RETRY_SCHEDULE=0
  make_parent_with_memory
  mkdir memory/notes
  printf 'set aside\n' > memory/notes/a.md
  git -C memory stash push -q -u -m "$TAG"
  printf 'a file\n' > memory/notes
  git -C memory add notes
  git -C memory commit -qm "notes is a file"
  CLAUDECODE='' restore_aside
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"File exists"* ]] || { printf 'git refused in other words:\n%s\n' "$stderr" >&2; false; }
  reports_a_kept_entry
  [[ "$stderr" == *"did not come back"*":notes/a.md"* ]]
  entry_kept
}

@test "restore-aside over a conflict on a file named like a lock reports the kept entry" {
  export GITLORE_GIT_RETRY_SCHEDULE=0
  make_parent_with_memory
  printf 'line\n' > memory/index.lock.md
  git -C memory add index.lock.md
  git -C memory commit -qm "a fact on index.lock"
  printf 'set aside\n' > memory/index.lock.md
  git -C memory stash push -q -u -m "$TAG"
  printf 'edited since\n' > memory/index.lock.md
  CLAUDECODE='' restore_aside
  [ "$status" -eq 1 ]
  reports_a_kept_entry
  [[ "$stderr" == *"now read differently"*"index.lock.md"* ]]
  entry_kept
}

@test "restore-aside over a conflict shows an agent none of git's text and names the file that holds it" {
  set_aside_then_conflicting
  CLAUDECODE=1 restore_aside
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"git kept the changes set aside"* ]]
  [[ "$output" != *"--index"* ]]
  assert_git_output_saved "$stderr" "Try without --index"
  entry_kept
}

@test "restore-aside over a conflict shows the user git's text ahead of the steps" {
  set_aside_then_conflicting
  CLAUDECODE='' restore_aside
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"git said:"*"Try without --index"*"git kept the changes set aside"* ]]
  [[ "$stderr" != *"Git's full output"* ]]
}

# Git answers a stash over an unmerged index in the words it uses over a held
# lock, so the shim only counts the calls.
@test "restore-aside over an unmerged index reports the kept entry, with one try of each stash call" {
  export GITLORE_GIT_RETRY_SCHEDULE="0 0"
  set_aside
  blob=$(git -C memory rev-parse HEAD:fact.md)
  printf '100644 %s %s\tfact.md\n' "$blob" 2 "$blob" 3 | git -C memory update-index --index-info
  refuse_git '*" stash apply "*' "error: could not write index"
  PATH="$SHIM:$PATH" CLAUDECODE='' restore_aside
  [ "$status" -eq 1 ]
  reports_a_kept_entry
  [ "$(cat "$SHIM/count")" -eq 1 ]
  entry_kept
}
