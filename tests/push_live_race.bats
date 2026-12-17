#!/usr/bin/env bats
# `live` is shared by every worktree of a store, so it can advance while a push
# of it is under way. What the push sends, what the record says and what
# `origin/live` names stay the same commit.

bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/push-fixtures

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

# Another worktree's memory commit, made between the tier loop's pushes and
# memory's own: a child of memory's `live` recording a ddaanet commit made in
# that worktree's tier clone and never pushed. Echoes the memory commit's sha.
other_worktree_commit() {
  local tiersha idx
  tiersha=$(git -C memory/ddaanet commit-tree -p live -m "unpushed elsewhere" 'live^{tree}')
  idx="$BATS_TEST_TMPDIR/other-index"
  GIT_INDEX_FILE="$idx" git -C memory read-tree live
  GIT_INDEX_FILE="$idx" git -C memory update-index --cacheinfo "160000,$tiersha,ddaanet"
  git -C memory commit-tree -p live -m "record elsewhere" \
    "$(GIT_INDEX_FILE="$idx" git -C memory write-tree)"
}

# The same commit as another worktree really makes it: each memory worktree has
# its own tier clone, so the ddaanet commit is made in a separate clone of the
# tier's remote and never pushed, and this worktree's tier clone lacks it. A
# child of $1 (default `live`). Echoes the memory commit's sha.
other_worktree_commit_unfetched() {
  local base="${1:-live}" work tiersha idx
  work="$BATS_TEST_TMPDIR/other-tier"
  scratch_clone "$TMP_REPO/.bare-ddaanet.git" "$work" live || return 1
  printf -- '- written in another worktree\n' >> "$work/MEMORY.md"
  scratch_publish "$work" "unpushed elsewhere" || return 1
  tiersha=$(git -C "$work" rev-parse HEAD)
  idx="$BATS_TEST_TMPDIR/other-index"
  GIT_INDEX_FILE="$idx" git -C memory read-tree "$base"
  GIT_INDEX_FILE="$idx" git -C memory update-index --cacheinfo "160000,$tiersha,ddaanet"
  git -C memory commit-tree -p "$base" -m "record elsewhere" \
    "$(GIT_INDEX_FILE="$idx" git -C memory write-tree)"
}

# Run gitlore-push with a `git` on PATH that moves memory's `live` onto $1 at
# memory's first fetch, which follows the tier loop.
push_while_other_worktree_commits() {
  local fakebin="$BATS_TEST_TMPDIR/fakebin"
  mkdir -p "$fakebin"
  cat > "$fakebin/git" <<'STUB'
#!/bin/sh
case " $* " in
  *" -C memory fetch "*)
    if [ ! -e "$OTHER_DONE" ]; then
      : > "$OTHER_DONE"
      "$REAL_GIT" -C memory update-ref refs/heads/live "$OTHER" || exit 99
    fi
    ;;
esac
exec "$REAL_GIT" "$@"
STUB
  chmod +x "$fakebin/git"
  REAL_GIT=$(command -v git) OTHER="$1" OTHER_DONE="$BATS_TEST_TMPDIR/other-done" \
    PATH="$fakebin:$PATH" bash "$CMD"
}

@test "memory committed elsewhere after the tier loop is not published over an unpushed tier" {
  take_base_store ddaanet
  local_tier_commit_recorded ddaanet fresh.md
  other=$(other_worktree_commit_unfetched)
  # The fixture discriminates: sending `live` would publish a pin the tier's
  # remote lacks.
  run ! git --git-dir="$TMP_REPO/.bare-ddaanet.git" cat-file -e "$(git -C memory rev-parse "$other:ddaanet")^{commit}"
  head=$(git -C memory rev-parse HEAD)
  run push_while_other_worktree_commits "$other"
  printf '%s\n' "$output"
  [ -e "$BATS_TEST_TMPDIR/other-done" ]
  [ "$(git -C memory rev-parse live)" = "$other" ]
  [ "$status" -eq 0 ]
  [ "$(git -C memory rev-parse HEAD)" = "$head" ]
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$head" ]
  pin=$(git --git-dir="$MEMORY_REMOTE" rev-parse live:ddaanet)
  git --git-dir="$TMP_REPO/.bare-ddaanet.git" cat-file -e "$pin^{commit}"
}

# A refusal is classified by the sha the push sent, not by `live`: another
# worktree that took the remote and committed onto `live` mid-push leaves
# `live` containing the remote while the sent HEAD sits behind it.
@test "a refusal of a HEAD behind the remote is not read off a live another worktree advanced" {
  wire_memory_remote
  push_memory_fact
  git -C memory fetch -q origin live
  remote=$(git -C memory rev-parse origin/live)
  other=$(git -C memory commit-tree -p "$remote" -m "took and committed elsewhere" "$remote^{tree}")
  run push_while_other_worktree_commits "$other"
  printf '%s\n' "$output"
  [ -e "$BATS_TEST_TMPDIR/other-done" ]
  [[ "$output" != *"already contains the remote's"* ]] || false
  [ "$status" -eq 0 ]
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$remote" ]
}

# Another worktree's memory commit on `live`, recording a tier commit only that
# worktree's tier clone holds, leaves this worktree's HEAD behind `live`. The
# push publishes the tiers and refuses memory; putting HEAD on `live` first
# would publish that unpushed pin, so the remedy publishes from the other
# worktree before it.
@test "a memory HEAD behind a live another worktree advanced: tiers published, the other worktree publishes first" {
  take_base_store ddaanet
  local_tier_commit_recorded ddaanet fresh.md
  other=$(other_worktree_commit)
  git -C memory update-ref refs/heads/live "$other"
  run bash "$CMD"
  msg="$output"
  printf '%s\n' "$msg"
  [ "$status" -eq 1 ]
  [ "$(git --git-dir="$TMP_REPO/.bare-ddaanet.git" rev-parse live)" = "$(git -C memory/ddaanet rev-parse live)" ]
  [[ "$msg" == *"memory — HEAD is not at its local 'live'"*"so memory was not published."* ]] || false
  [[ "$msg" != *"nothing was published"* ]] || false
  [[ "$msg" == *"another worktree"*"/gitlore:push there first"*"put HEAD back on 'live'"*"checkout --detach live"* ]] || false
}

# A refused push behind the remote takes it (D49), but not onto a `live` another
# worktree advanced past the sent HEAD with a tier commit only that worktree's
# tier clone holds: catching HEAD up there is a fast-forward onto an
# unresolvable pin (D79), refused with HEAD left where it was.
@test "a refused push behind the remote does not move HEAD onto another worktree's unresolvable pin" {
  take_base_store ddaanet
  push_memory_fact
  git -C memory fetch -q origin live
  remote=$(git -C memory rev-parse origin/live)
  head=$(git -C memory rev-parse HEAD)
  other=$(other_worktree_commit_unfetched "$remote")
  tiersha=$(git -C memory rev-parse "$other:ddaanet")
  run push_while_other_worktree_commits "$other"
  printf '%s\n' "$output"
  [ -e "$BATS_TEST_TMPDIR/other-done" ]
  [ "$(git -C memory rev-parse HEAD)" = "$head" ]
  [ "$status" -ne 0 ]
  [[ "$output" == *"memory records ${tiersha:0:12} for tier 'ddaanet', and neither the tier nor its remote"* ]] || false
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$remote" ]
}

# /gitlore:merge's catch-up of HEAD onto a `live` ahead of it (D59) is a
# fast-forward like any other: onto a commit recording a tier commit no
# repository here holds, it is refused (D79) and HEAD stays put.
@test "merge does not catch HEAD up onto a live recording an unresolvable pin" {
  take_base_store ddaanet
  head=$(git -C memory rev-parse HEAD)
  other=$(other_worktree_commit_unfetched)
  tiersha=$(git -C memory rev-parse "$other:ddaanet")
  git -C memory update-ref refs/heads/live "$other"
  run bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  printf '%s\n' "$output"
  [ "$(git -C memory rev-parse HEAD)" = "$head" ]
  [ "$status" -ne 0 ]
  [[ "$output" == *"memory records ${tiersha:0:12} for tier 'ddaanet', and neither the tier nor its remote"* ]] || false
  [[ "$output" != *"fast-forwarded HEAD onto its local live"* ]] || false
  [ "$(git -C memory rev-parse live)" = "$other" ]
}
