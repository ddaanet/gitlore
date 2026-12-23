#!/usr/bin/env bats
# A lost tier pin recorded on memory's local `live` that memory's remote lacks
# (docs/references/unresolvable-pin-repair.md): another checkout of the store committed
# it onto `live` and is gone, and HEAD sits behind `live`. /gitlore:merge refuses
# to catch HEAD up onto it, so /gitlore:resolve and `revert-pin` each give a way
# out that, followed as printed, reverts the recording commit.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/unresolvable-pin

# A memory commit on the local `live` only, recording tier ddaanet at a commit no
# repository holds, with HEAD left at the commit before it and memory's remote
# never given it. Leaves $lost, $recording, $live_before and $gitlink_before.
# Args: the mounted tiers, ddaanet among them (default "ddaanet").
local_live_only_lost_pin() {
  take_base_store "$@"
  live_before=$(git -C memory rev-parse live)
  gitlink_before=$(git -C memory rev-parse :ddaanet)
  lost=$(unpublished_tier_commit ddaanet)
  printf 'x\n' > memory/held.md
  git -C memory add held.md
  git -C memory update-index --add --cacheinfo "160000,$lost,ddaanet"
  git -C memory commit -qm "record a tier commit nobody holds"
  git -C memory push -q . HEAD:refs/heads/live
  recording=$(git -C memory rev-parse HEAD)
  git -C memory checkout -q --detach "$live_before"
  [ -z "$(git -C memory status --porcelain --ignore-submodules=all)" ]
  run ! git -C memory/ddaanet rev-parse -q --verify "${lost}^{commit}"
  run ! git -C memory merge-base --is-ancestor "$recording" refs/remotes/origin/live
}

# The revert landed on `live`, HEAD with it, and the gitlink is back.
reverted() {
  git -C memory merge-base --is-ancestor "$recording" live
  [ "$(git -C memory rev-parse live)" != "$recording" ]
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  [ "$(git -C memory rev-parse live:ddaanet)" = "$gitlink_before" ]
}

@test "a take refuses to catch HEAD up onto a local live recording a tier commit nobody holds" {
  local_live_only_lost_pin
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"${lost:0:12}"* ]]
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
}

@test "/gitlore:resolve over a lost pin only the local live records prints commands that, followed, revert it" {
  local_live_only_lost_pin
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"${lost:0:12}"* ]] || { printf 'resolve never names %s:\n%s\n' "${lost:0:12}" "$(said)" >&2; return 1; }
  # It fixes nothing itself.
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
  [ "$(git -C memory rev-parse live)" = "$recording" ]
  follow_printed "$(said)"
  reverted
}

@test "revert-pin over a lost pin only the local live records prints commands that, followed, revert it" {
  local_live_only_lost_pin
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [[ "$(said)" != *"run /gitlore:merge first"* ]] || { printf 'revert-pin sends the user back to /gitlore:merge:\n%s\n' "$(said)" >&2; return 1; }
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
  follow_printed "$(said)"
  reverted
}

@test "/gitlore:resolve over a lost pin only the local live records, with memory's staged changes, prints commands that, followed, revert it and keep the changes" {
  local_live_only_lost_pin
  printf '%s\n' "<!-- a staged edit -->" "$(cat memory/MEMORY.md)" > memory/MEMORY.md.new
  mv memory/MEMORY.md.new memory/MEMORY.md
  git -C memory add MEMORY.md
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  reverted
  grep -qF 'a staged edit' memory/MEMORY.md
  [ -z "$(git -C memory stash list)" ]
}

@test "/gitlore:resolve over a lost pin only the local live records, with paths holding a \$, prints commands that, followed through bash, revert it" {
  dollar_paths
  local_live_only_lost_pin
  CLAUDECODE='' run --separate-stderr bash "$RESOLVE"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  reverted
}

# The lost pin recorded by HEAD as well as by the local `live` ahead of it:
# HEAD's own commit recorded it, and a later one on `live` carries it on. The
# take's catch-up refuses it all the same.
head_and_live_record_lost_pin() {
  local_live_only_lost_pin
  git -C memory checkout -q --detach "$recording"
  printf 'y\n' > memory/later.md
  git -C memory add later.md
  git -C memory commit -qm "a later commit on live"
  git -C memory push -q . HEAD:refs/heads/live
  git -C memory checkout -q --detach "$recording"
  [ "$(git -C memory rev-parse live:ddaanet)" = "$lost" ]
}

@test "/gitlore:resolve over a lost pin HEAD and the local live ahead of it both record prints commands that, followed, revert it" {
  head_and_live_record_lost_pin
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  reverted
}

@test "revert-pin over a lost pin HEAD and the local live ahead of it both record prints commands that, followed, revert it" {
  head_and_live_record_lost_pin
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [[ "$(said)" != *"run /gitlore:merge first"* ]] || { printf 'revert-pin sends the user back to /gitlore:merge:\n%s\n' "$(said)" >&2; return 1; }
  follow_printed "$(said)"
  reverted
}

@test "revert-pin over a lost pin only the local live records, with memory's changes to a file live touches, prints commands that, followed, revert it and keep the changes" {
  local_live_only_lost_pin
  printf 'a local edit\n' > memory/held.md
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  reverted
  grep -qF 'a local edit' memory/held.md
  [ -z "$(git -C memory stash list)" ]
}

@test "/gitlore:resolve reads a lost pin on the local live after memory's remote pin is fetched, and prints commands that, followed, revert it" {
  local_live_only_lost_pin
  git -C memory push -q origin live
  held=$(push_tier_fact ddaanet "- [q](q.md) — on the tier remote only")
  memory_remote_records ddaanet "$held" "- a remote line" >/dev/null
  git -C memory fetch -q --no-recurse-submodules origin
  run ! git -C memory/ddaanet rev-parse -q --verify "${held}^{commit}"
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"${lost:0:12}"* ]] || { printf 'resolve never names %s:\n%s\n' "${lost:0:12}" "$(said)" >&2; return 1; }
  follow_printed "$(said)"
  reverted
}

# local_live_only_lost_pin over a fact nobody committed, after a take moved tier
# `other` and left the move staged; then the store's other checkout commits a
# further move of it onto the local `live`. Leaves $staged_pin and $recorded_pin.
local_live_moves_another_tier() {
  local index="$BATS_TEST_TMPDIR/live.index" tree
  local_live_only_lost_pin ddaanet other
  staged_pin=$(upstream_tier_move other body)
  printf 'a new fact\n' > memory/new-fact.md
  bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$(git -C memory rev-parse :other)" = "$staged_pin" ]
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
  recorded_pin=$(upstream_tier_move other body)
  GIT_INDEX_FILE="$index" git -C memory read-tree live
  GIT_INDEX_FILE="$index" git -C memory update-index --cacheinfo "160000,$recorded_pin,other"
  tree=$(GIT_INDEX_FILE="$index" git -C memory write-tree)
  git -C memory update-ref refs/heads/live "$(git -C memory commit-tree "$tree" -p live -m "take other further on")"
}

@test "/gitlore:resolve over another tier's staged move, which the local live records further on, prints commands that keep the record of live" {
  local_live_moves_another_tier
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)" || true
  reverted
  [ -f memory/new-fact.md ] || { printf 'the new fact is left in the stash\n' >&2; return 1; }
  [ -z "$(git -C memory stash list)" ]
  other_recorded_pin_kept
}

@test "revert-pin over another tier's staged move, which the local live records further on, prints commands that keep the record of live" {
  local_live_moves_another_tier
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  follow_printed "$stderr" || true
  reverted
  [ -f memory/new-fact.md ] || { printf 'the new fact is left in the stash\n' >&2; return 1; }
  [ -z "$(git -C memory stash list)" ]
  other_recorded_pin_kept
}

@test "revert-pin over another tier's move staged alone, which the local live records further on, prints commands that keep the record of live and announces no restore" {
  local_live_moves_another_tier
  # The user gives up the fact, which leaves the move staged alone.
  rm memory/new-fact.md
  [ "$(git -C memory diff --cached --name-only --ignore-submodules=none)" = other ]
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [[ "$stderr" != *"restore them"* ]] || { printf 'revert-pin announces a restore it does not print:\n%s\n' "$stderr" >&2; return 1; }
  follow_printed "$stderr"
  reverted
  other_recorded_pin_kept
}
