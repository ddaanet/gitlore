#!/usr/bin/env bats
# A lost tier pin recorded on memory's local `live` that memory's remote lacks
# (docs/references/unresolvable-pin.md): another checkout of the store committed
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
local_live_only_lost_pin() {
  take_base_store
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
