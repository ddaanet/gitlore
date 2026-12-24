#!/usr/bin/env bats
# The unresolvable-pin path over memory's own remote
# (docs/references/unresolvable-pin.md and unresolvable-pin-repair.md). A failed fetch of memory's `live`
# cannot tell an unfetched commit from a lost one, so neither /gitlore:resolve
# nor `revert-pin` gives a verdict that needs the remote's state: resolve
# withholds the parent-pin and remote-pin verdicts and lets memory's
# reachability probe report, reports a lost tier pin read locally with no repair
# command, and `revert-pin` refuses on git's message ahead of any remedy. And the
# fast-forward resolve prints for a lost pin only memory's remote records is
# followable over a memory store with staged and uncommitted changes, another
# tier's staged gitlink included; over the lost tier's own staged gitlink resolve
# refuses instead, printing the line that drops it.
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

# The parent records a memory commit memory's remote holds and this checkout
# never fetched: a pin merged upstream. Leaves $held.
parent_pin_the_remote_holds() {
  wire_memory_remote
  local work
  work="$(mktemp -d "$TMP_REPO/mwork.XXXXXX")"
  scratch_clone "$MEMORY_REMOTE" "$work" live
  printf 'merged\n' > "$work/merged.md"
  scratch_publish "$work" "memory commit merged upstream" live
  held=$(git -C "$work" rev-parse HEAD)
  rm -rf "$work"
  git add memory
  git update-index --add --cacheinfo "160000,$held,memory"
  git commit -qm "record a memory commit merged upstream"
  run ! git -C memory rev-parse -q --verify "${held}^{commit}"
}

unreachable_memory_remote() {
  git -C memory config remote.origin.url "$TMP_REPO/.no-such-remote.git"
}

@test "control: /gitlore:resolve over a parent pin memory's reachable remote holds reports no unresolvable pin" {
  parent_pin_the_remote_holds
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [[ "$(said)" != *"does not hold"* ]] || { printf 'resolve reports a pin the remote holds:\n%s\n' "$(said)" >&2; return 1; }
}

@test "/gitlore:resolve with memory's remote unreachable does not say the remote lacks the parent's pin, and reports the remote unreachable" {
  parent_pin_the_remote_holds
  unreachable_memory_remote
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  all=$(said)
  [ "$status" -ne 0 ]
  [[ "$all" == *"memory remote unreachable"* ]] || { printf 'resolve never reports the unreachable remote:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" != *"does not hold"* ]] || { printf 'resolve says the remote lacks a commit it never read:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" != *"healthy"* ]]
}

@test "/gitlore:resolve with memory's remote unreachable gives no verdict from a stale origin/live, and reports the remote unreachable" {
  remote_only_lost_pin
  git -C memory fetch -q --no-recurse-submodules origin live:refs/remotes/origin/live
  unreachable_memory_remote
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  all=$(said)
  [ "$status" -ne 0 ]
  [[ "$all" == *"memory remote unreachable"* ]] || { printf 'resolve never reports the unreachable remote:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" != *"memory's remote records"* ]] || { printf 'resolve reads a stale origin/live as the remote:\n%s\n' "$all" >&2; return 1; }
  [ "$(git -C memory rev-parse live)" = "$live_before" ]
}

@test "revert-pin with memory's remote unreachable reverts nothing and prints git's message" {
  tier_gitlink_nobody_holds
  unreachable_memory_remote
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$(git -C memory rev-parse live)" = "$recording" ] || {
    printf 'revert-pin reverted over an unread memory remote:\n%s\n' "$(said)" >&2
    return 1
  }
  [ "$status" -ne 0 ]
  [[ "$stderr" == *".no-such-remote.git"* ]] || { printf "git's message is missing:\n%s\n" "$stderr" >&2; return 1; }
  [[ "$stderr" == *"Nothing was reverted"* ]]
}

@test "revert-pin with memory's remote unreachable does not print a fast-forward to a stale origin/live" {
  remote_only_lost_pin
  git -C memory fetch -q --no-recurse-submodules origin live:refs/remotes/origin/live
  unreachable_memory_remote
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [[ "$stderr" != *"refs/remotes/origin/live:refs/heads/live"* ]] || { printf 'revert-pin acts on a stale origin/live:\n%s\n' "$stderr" >&2; return 1; }
  [[ "$stderr" == *".no-such-remote.git"* ]]
  [ "$(git -C memory rev-parse live)" = "$live_before" ]
}

# Over the lost pin $lost, memory's remote unreachable: the report stands, no
# command is printed, git's message appears once, and memory's HEAD stays put.
resolve_reports_the_lost_pin_offline() {
  local head_before all
  head_before=$(git -C memory rev-parse HEAD)
  unreachable_memory_remote
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  all=$(said)
  [[ "$all" == *"${lost:0:12}"* ]] || { printf 'resolve does not report the lost pin:\n%s\n' "$all" >&2; return 1; }
  [ -z "$(printed_commands "$all")" ] || { printf 'resolve prints a command revert-pin would refuse after:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" == *"fetching memory's remote 'live' failed"*"run /gitlore:resolve again"* ]] || { printf 'resolve does not say why no repair is printed:\n%s\n' "$all" >&2; return 1; }
  [ "$(grep -cF ".no-such-remote.git' does not appear" <<<"$all")" -eq 1 ] || { printf "git's message does not appear once:\n%s\n" "$all" >&2; return 1; }
  [ "$(git -C memory rev-parse HEAD)" = "$head_before" ]
}

@test "/gitlore:resolve with memory's remote unreachable reports a lost pin on the local live and prints no repair" {
  local_live_lost_pin
  resolve_reports_the_lost_pin_offline
  [ "$status" -ne 0 ]
}

@test "/gitlore:resolve with memory's remote unreachable reports a lost pin in memory's index and prints no repair" {
  tier_gitlink_nobody_holds
  resolve_reports_the_lost_pin_offline
  [ "$status" -ne 0 ]
}

@test "revert-pin over a lost pin on the local live with memory's remote unreachable prints no checkout and no revert-pin command" {
  local_live_lost_pin
  unreachable_memory_remote
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [ -z "$(printed_commands "$(said)")" ] || { printf 'revert-pin prints commands it would refuse after:\n%s\n' "$stderr" >&2; return 1; }
  [[ "$stderr" == *".no-such-remote.git"* ]] || { printf "git's message is missing:\n%s\n" "$stderr" >&2; return 1; }
  [[ "$stderr" == *"Nothing was reverted"* ]]
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
  [ "$(git -C memory rev-parse live)" = "$recording" ]
}

@test "revert-pin over uncommitted memory changes with memory's remote unreachable prints no set-aside and leaves the changes" {
  local_live_lost_pin
  printf 'a new fact\n' > memory/new-fact.md
  before=$(git -C memory status --porcelain --ignore-submodules=all)
  unreachable_memory_remote
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [[ "$stderr" != *"stash push"* ]] || { printf 'revert-pin prints a set-aside it would refuse after:\n%s\n' "$stderr" >&2; return 1; }
  [ -z "$(printed_commands "$(said)")" ]
  [[ "$stderr" == *".no-such-remote.git"*"Nothing was reverted"* ]] || { printf 'revert-pin does not refuse on the unreachable remote:\n%s\n' "$stderr" >&2; return 1; }
  [ "$(git -C memory status --porcelain --ignore-submodules=all)" = "$before" ]
  grep -qF 'a new fact' memory/new-fact.md
}

# remote_only_lost_pin, with a staged edit to root's index in memory.
remote_only_lost_pin_over_staged_changes() {
  remote_only_lost_pin
  printf '%s\n' "<!-- a staged edit -->" "$(cat memory/MEMORY.md)" > memory/MEMORY.md.new
  mv memory/MEMORY.md.new memory/MEMORY.md
  git -C memory add MEMORY.md
}

@test "the fast-forward /gitlore:resolve prints over memory's staged changes, followed verbatim, reverts and keeps the changes" {
  remote_only_lost_pin_over_staged_changes
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  cmds=$(printed_commands "$(said)")
  [ -n "$cmds" ]
  while IFS= read -r cmd; do
    run --separate-stderr bash -c "$cmd"
    [ "$status" -eq 0 ] || { printf 'printed step failed: %s\n%s\n%s\n' "$cmd" "$output" "$stderr" >&2; return 1; }
  done <<<"$cmds"
  git -C memory merge-base --is-ancestor "$recording" live
  [ "$(git -C memory rev-parse live)" != "$recording" ]
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  [ "$(git -C memory rev-parse live:ddaanet)" = "$(git -C memory rev-parse "$live_before:ddaanet")" ]
  grep -qF 'a staged edit' memory/MEMORY.md
  [ -z "$(git -C memory stash list)" ]
}

@test "/gitlore:resolve over another tier's move a take staged, with other changes, prints commands that, followed, revert and leave the move staged" {
  lost_pin_beside_a_staged_take line
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"revert-pin"* ]] || { printf 'resolve prints no revert:\n%s\n' "$(said)" >&2; return 1; }
  follow_printed "$(said)"
  lost_pin_reverted
  other_still_staged
  grep -qF 'a new fact' memory/new-fact.md
  [ -z "$(git -C memory stash list)" ]
}

@test "/gitlore:resolve over another tier's move a take staged alone, over paths holding a \$, prints commands that, followed, revert, restage the move and pop no stash of the user's" {
  dollar_paths
  lost_pin_beside_a_take_staged_alone
  CLAUDECODE='' run --separate-stderr bash "$RESOLVE"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"revert-pin"* ]] || { printf 'resolve prints no revert:\n%s\n' "$(said)" >&2; return 1; }
  follow_printed "$(said)"
  lost_pin_reverted
  other_still_staged
  [ "$(git -C memory stash list --format=%s | sed 's/^On [^:]*: //')" = "the user's own" ]
  [ ! -e memory/mine.md ]
}

@test "/gitlore:resolve over a mount add-tier left staged prints commands that, followed, revert and leave the mount whole" {
  lost_pin_beside_a_staged_mount line
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"revert-pin"* ]] || { printf 'resolve prints no revert:\n%s\n' "$(said)" >&2; return 1; }
  follow_printed "$(said)"
  lost_pin_reverted
  mount_survives
  grep -qF '(fresh/arrived.md)' memory/MEMORY.md
  grep -qF 'a new fact' memory/new-fact.md
  [ -z "$(git -C memory stash list)" ]
}

@test "/gitlore:resolve over the lost tier's own gitlink staged by a take prints only the line that drops it, and the remedy printed after it reverts without a loop" {
  lost_pin_under_its_own_staged_take line
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  all=$(said)
  [ "$status" -ne 0 ]
  [[ "$all" == *"${lost:0:12}"* ]]
  [[ "$all" == *"for 'ddaanet',"* ]] || { printf 'resolve does not name the lost tier alone:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" != *"revert-pin"* ]] || { printf 'resolve prints a revert over the staged gitlink:\n%s\n' "$all" >&2; return 1; }
  [ "$(printed_commands "$all" | grep -c .)" -eq 1 ]
  follow_printed "$all"
  [ "$(git -C memory rev-parse :ddaanet)" = "$(git -C memory rev-parse HEAD:ddaanet)" ]
  [ "$(git -C memory rev-parse live)" = "$live_before" ]
  other_still_staged
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  lost_pin_reverted
  other_still_staged
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [[ "$(said)" != *"${lost:0:12}"* ]] || { printf 'resolve still reports the lost pin:\n%s\n' "$(said)" >&2; return 1; }
}

@test "/gitlore:resolve over two lost pins, one tier's own gitlink staged, refuses that one and prints a remedy that works for the other" {
  remote_only_lost_pin ddaanet other
  lost_other=$(unpublished_tier_commit other)
  recording_both=$(memory_remote_records other "$lost_other" "- [lost](other/lost.md) — held by one checkout only")
  printf 'a new fact\n' > memory/new-fact.md
  upstream_tier_move ddaanet line >/dev/null
  run ! bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  run ! git -C memory diff --cached --quiet --ignore-submodules=none -- ddaanet
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  all=$(said)
  [ "$status" -ne 0 ]
  [[ "$all" == *"${lost:0:12}"* ]]
  [[ "$all" == *"${lost_other:0:12}"* ]]
  [[ "$all" == *"for 'ddaanet',"* ]] || { printf 'the refusal does not name ddaanet alone:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" != *"revert-pin ddaanet"* ]] || { printf 'resolve prints a revert over the staged gitlink:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" == *"revert-pin other"* ]] || { printf 'resolve prints no revert for other:\n%s\n' "$all" >&2; return 1; }
  follow_printed "$all"
  git -C memory merge-base --is-ancestor "$recording_both" live
  [ "$(git -C memory rev-parse live:other)" = "$(git -C memory rev-parse "$live_before:other")" ]
  grep -qF 'a new fact' memory/new-fact.md
}

# The commit the sequence brings HEAD to can itself record another tier's move:
# that record wins over the gitlink staged here, which is dropped.

@test "/gitlore:resolve over another tier's move staged alone, which memory's remote records further on, prints commands that keep the remote's record" {
  lost_pin_beside_a_take_staged_alone
  other_checkout_records_a_move
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  lost_pin_reverted
  other_recorded_pin_kept
}

@test "/gitlore:resolve over a new fact and another tier's move, which memory's remote records further on, prints commands that restore the fact and keep the remote's record" {
  lost_pin_beside_a_staged_take body
  other_checkout_records_a_move
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)" || true
  lost_pin_reverted
  [ -f memory/new-fact.md ] || { printf 'the new fact is left in the stash\n' >&2; return 1; }
  [ -z "$(git -C memory stash list)" ]
  other_recorded_pin_kept
}

@test "/gitlore:resolve drops another tier's staged move newer than the one memory's remote records, saying so, and a take brings it back" {
  lost_pin_beside_a_take_staged_alone recorded
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"drop the staged gitlink of other,"*"run /gitlore:merge"* ]] || { printf 'resolve does not say the move is dropped:\n%s\n' "$(said)" >&2; return 1; }
  [[ "$(said)" != *"restore the changes"* ]] || { printf 'resolve announces a restore it does not print:\n%s\n' "$(said)" >&2; return 1; }
  follow_printed "$(said)"
  lost_pin_reverted
  [ "$(git -C memory rev-parse :other)" = "$recorded_pin" ]
  bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$(git -C memory rev-parse live:other)" = "$staged_pin" ]
}

# An intent-to-add file makes `git stash push` fail and save nothing, and a pop
# run anyway takes the user's own older stash instead.
@test "the fast-forward /gitlore:resolve prints over a change stash cannot save, followed verbatim, leaves the user's own stash and the tree alone" {
  remote_only_lost_pin
  printf 'mine\n' > memory/mine.md
  git -C memory stash push -q -u -m "the user's own"
  printf 'intent\n' > memory/intent.md
  git -C memory add -N intent.md
  before=$(git -C memory status --porcelain --ignore-submodules=all)
  [ "$before" = " A intent.md" ] || { printf 'status:\n%s\n' "$before" >&2; return 1; }
  run ! git -C memory stash push -u -q
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  # The steps after the stash may refuse over the file; the restore still runs.
  follow_printed "$(said)" 2>/dev/null || true
  [ "$(git -C memory stash list --format=%s | sed 's/^On [^:]*: //')" = "the user's own" ] || {
    printf 'the user stash list changed:\n%s\n' "$(git -C memory stash list)" >&2
    return 1
  }
  [ ! -e memory/mine.md ]
  [ "$(git -C memory status --porcelain --ignore-submodules=all)" = "$before" ]
}

@test "the fast-forward /gitlore:resolve prints over paths holding a \$, followed verbatim through bash, reverts and keeps the changes" {
  dollar_paths
  remote_only_lost_pin_over_staged_changes
  CLAUDECODE='' run --separate-stderr bash "$RESOLVE"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  git -C memory merge-base --is-ancestor "$recording" live
  [ "$(git -C memory rev-parse live)" != "$recording" ]
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  grep -qF 'a staged edit' memory/MEMORY.md
  [ -z "$(git -C memory stash list)" ]
}

# remote_only_lost_pin after memory's HEAD and `live` caught up to the commit
# the remote records, then a tier gitlink staged over it on a commit the tier
# holds: HEAD records the lost pin, the index no longer does. Leaves $staged_pin.
caught_up_over_a_staged_gitlink() {
  remote_only_lost_pin
  git -C memory fetch -q --no-recurse-submodules origin live:refs/remotes/origin/live
  git -C memory push -q . refs/remotes/origin/live:refs/heads/live
  git -C memory checkout -q --detach live
  staged_pin=$(push_tier_fact ddaanet "- [later](later.md) — taken")
  git -C memory/ddaanet fetch -q origin live
  git -C memory/ddaanet checkout -q --detach "$staged_pin"
  git -C memory add ddaanet
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$lost" ]
  [ "$(git -C memory rev-parse :ddaanet)" = "$staged_pin" ]
}

@test "/gitlore:resolve over a gitlink staged past the lost pin memory's HEAD already records prints no fast-forward that changes nothing" {
  caught_up_over_a_staged_gitlink
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  all=$(said)
  [ "$status" -eq 0 ] || { printf 'resolve exited %s:\n%s\n' "$status" "$all" >&2; return 1; }
  [[ "$all" != *"refs/remotes/origin/live:refs/heads/live"* ]] || { printf 'resolve offers a fast-forward to where memory already is:\n%s\n' "$all" >&2; return 1; }
  [ "$(git -C memory rev-parse :ddaanet)" = "$staged_pin" ]
}
