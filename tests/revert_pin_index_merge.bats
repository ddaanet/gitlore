#!/usr/bin/env bats
# `resolve.sh revert-pin` over a recording commit that a later commit on `live`
# changed around: the revert is a three-way merge, base the recording commit,
# ours HEAD, theirs its parent, and root's index merges in it entry-wise, keyed
# on each bullet's path (scripts/lib/index-merge.sh), never line-wise. A
# conflict left after that, in any file, abandons the revert.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# The fixtures leave $recording, $lost and $live_before for the bodies.
# shellcheck disable=SC2154,SC2034
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/unresolvable-pin

# --- fixtures -----------------------------------------------------------------

# A published store whose root index holds the lines of keep.md, gone.md and
# tail.md, then a memory commit on `live` and its remote that records tier
# ddaanet at a commit no repository holds, removes gone.md's line and adds the
# lost fact's line at the end. Leaves $lost and $recording.
lost_pin_removing_a_line() {
  local f
  take_base_store
  for f in keep gone tail; do
    printf -- '---\nname: %s\ndescription: ""\n---\n\nbody\n' "$f" > "memory/$f.md"
    seed_root_bullet "$f.md" "the $f fact"
  done
  commit_memory_state "three facts"
  publish_memory_live
  lost=$(unpublished_tier_commit ddaanet)
  grep -vF '(gone.md)' memory/MEMORY.md > memory/MEMORY.md.new
  mv memory/MEMORY.md.new memory/MEMORY.md
  seed_root_bullet "ddaanet/lost.md" "held by one checkout only"
  git -C memory update-index --add --cacheinfo "160000,$lost,ddaanet"
  git -C memory add MEMORY.md
  git -C memory commit -qm "record a tier commit nobody holds"
  publish_memory_live
  recording=$(git -C memory rev-parse HEAD)
}

publish_memory_live() {
  git -C memory push -q . HEAD:refs/heads/live
  git -C memory push -q origin live
}

# A later memory commit on `live`, published, whose root index is $1 run
# through awk over the current one. Leaves $live_before.
later_index_commit() {
  awk "$1" memory/MEMORY.md > memory/MEMORY.md.new
  mv memory/MEMORY.md.new memory/MEMORY.md
  git -C memory add MEMORY.md
  git -C memory commit -qm "a later index change"
  publish_memory_live
  live_before=$(git -C memory rev-parse live)
}

# Index lines naming path $1 in ref $2's root index (`:` prefix for a file).
lines_for() {
  if [ "$2" = worktree ]; then
    grep -cF "]($1)" memory/MEMORY.md || true
  else
    git -C memory show "$2:MEMORY.md" | grep -cF "]($1)" || true
  fi
}

# Leaves $status_before, memory's status ahead of the run.
run_revert_pin() {
  status_before=$(git -C memory status --porcelain)
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
}

# revert-pin landed on `live` past $live_before, HEAD with it, the tree clean,
# and ddaanet's gitlink back where it was before the recording commit.
revert_landed() {
  [ "$status" -eq 0 ] || { printf 'revert-pin failed:\n%s\n' "$(said)" >&2; return 1; }
  [ "$(git -C memory rev-parse live^)" = "$live_before" ]
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  [ "$(git -C memory log -1 --format=%s live)" = 'Revert "record a tier commit nobody holds"' ]
  [ "$(git -C memory rev-parse live:ddaanet)" = "$(git -C memory rev-parse "$recording^:ddaanet")" ]
  [ -z "$(git -C memory status --porcelain)" ] || { printf 'memory left changes:\n%s\n' "$(git -C memory status --short)" >&2; return 1; }
}

# revert-pin refused, memory exactly as $live_before left it, with the status
# it had before the run (the lost tier's worktree is off its gitlink by
# definition), and its message
# names file $1 and says a hand-resolved conflict is beyond it.
revert_abandoned_naming() {
  local said_err="$stderr"
  [ "$status" -ne 0 ]
  [ "$(git -C memory rev-parse live)" = "$live_before" ]
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
  run ! git -C memory rev-parse -q --verify REVERT_HEAD
  [ "$(git -C memory status --porcelain)" = "$status_before" ] || { printf 'memory status moved:\n%s\n' "$(git -C memory status --short)" >&2; return 1; }
  [ "$(git -C memory write-tree)" = "$(git -C memory rev-parse "$live_before^{tree}")" ]
  printf '%s\n' "$said_err" | grep -Fxq -- "  $1" || { printf 'no line names %s:\n%s\n' "$1" "$said_err" >&2; return 1; }
  [[ "$said_err" == *"beyond"* ]] || { printf 'no word that this is beyond revert-pin:\n%s\n' "$said_err" >&2; return 1; }
}

# --- tests --------------------------------------------------------------------

@test "revert-pin over a later index line added right after the lost one lands, the lost line gone and the later one kept" {
  tier_gitlink_nobody_holds
  later_index_commit '{ print } END { print "- [later](later.md) — added after the lost line" }'
  [[ "$(tail -n 2 memory/MEMORY.md | head -n 1)" == *"(proj.md)"* ]]
  run_revert_pin
  revert_landed
  [ "$(lines_for ddaanet/lost.md live)" = 0 ]
  [ "$(lines_for proj.md live)" = 0 ]
  [ "$(lines_for later.md live)" = 1 ]
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [[ "$(said)" != *"${lost:0:12}"* ]] || { printf 'resolve still reports the lost pin:\n%s\n' "$(said)" >&2; return 1; }
}

@test "revert-pin whose line-wise revert would re-add a path a later commit added elsewhere leaves the index naming it once" {
  lost_pin_removing_a_line
  later_index_commit '{ print } NR == 1 { print "- [gone](gone.md) — the gone fact" }'
  # The line-wise revert alone is clean and doubles the pointer.
  git -C memory revert --no-commit "$recording"
  [ "$(lines_for gone.md worktree)" = 2 ]
  git -C memory revert --abort
  run_revert_pin
  revert_landed
  [ "$(lines_for gone.md live)" = 1 ]
  [ "$(lines_for ddaanet/lost.md live)" = 0 ]
}

@test "revert-pin over a later commit that changed another file the recording commit changed is abandoned, memory as it was, the file named" {
  tier_gitlink_nobody_holds
  printf 'edited later\n' >> memory/proj.md
  git -C memory add proj.md
  git -C memory commit -qm "a later edit of proj.md"
  publish_memory_live
  live_before=$(git -C memory rev-parse live)
  run_revert_pin
  revert_abandoned_naming proj.md
}

@test "revert-pin over a path the recording commit removed and a later commit re-added worded again is abandoned, the index named" {
  lost_pin_removing_a_line
  later_index_commit '{ print } NR == 1 { print "- [gone](gone.md) — the gone fact, worded again" }'
  # git's line-wise revert alone is clean: only the entry-wise merge sees both
  # sides giving gone.md a line of its own.
  git -C memory revert --no-commit "$recording"
  [ -z "$(git -C memory diff --name-only --diff-filter=U)" ]
  git -C memory revert --abort
  run_revert_pin
  revert_abandoned_naming MEMORY.md
}
