#!/usr/bin/env bats
# The unresolvable-pin path over memory's own remote
# (docs/references/unresolvable-pin.md). A failed fetch of memory's `live`
# cannot tell an unfetched commit from a lost one, so neither /gitlore:resolve
# nor `revert-pin` gives a verdict that needs the remote's state: resolve
# withholds the parent-pin and remote-pin verdicts and lets memory's
# reachability probe report, and `revert-pin` refuses on git's message. And the
# fast-forward resolve prints for a lost pin only memory's remote records is
# followable over a memory store with staged and uncommitted changes.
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

# remote_only_lost_pin, with memory holding what a stage-only merge leaves: a
# staged root index edit and a staged tier gitlink on a commit the tier holds.
# Leaves $staged_pin.
remote_only_lost_pin_over_staged_changes() {
  remote_only_lost_pin
  staged_pin=$(push_tier_fact ddaanet "- [later](later.md) — taken")
  git -C memory/ddaanet fetch -q origin live
  git -C memory/ddaanet checkout -q --detach "$staged_pin"
  git -C memory add ddaanet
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
  [ "$(git -C memory rev-parse :ddaanet)" = "$staged_pin" ]
  [ -z "$(git -C memory stash list)" ]
}

# remote_only_lost_pin, with the only change in memory a staged tier gitlink on
# a commit the tier holds: a change `git stash` does not see. A stash of the
# user's own sits in memory already. Leaves $staged_pin.
remote_only_lost_pin_over_a_staged_gitlink() {
  remote_only_lost_pin
  printf 'mine\n' > memory/mine.md
  git -C memory stash push -q -u -m "the user's own"
  staged_pin=$(push_tier_fact ddaanet "- [later](later.md) — taken")
  git -C memory/ddaanet fetch -q origin live
  git -C memory/ddaanet checkout -q --detach "$staged_pin"
  git -C memory add ddaanet
  [ -z "$(git -C memory status --porcelain --ignore-submodules=all)" ]
  run ! git -C memory diff --cached --quiet --ignore-submodules=none
}

@test "the fast-forward /gitlore:resolve prints over a staged tier gitlink alone, followed verbatim, reverts, restages it and pops no stash of the user's" {
  remote_only_lost_pin_over_a_staged_gitlink
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  rc=0
  follow_printed "$(said)" || rc=$?
  [ "$(git -C memory stash list --format=%s | sed 's/^On [^:]*: //')" = "the user's own" ] || {
    printf 'the user stash list changed:\n%s\n' "$(git -C memory stash list)" >&2
    return 1
  }
  [ ! -e memory/mine.md ]
  [ "$rc" -eq 0 ]
  git -C memory merge-base --is-ancestor "$recording" live
  [ "$(git -C memory rev-parse live)" != "$recording" ]
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  [ "$(git -C memory rev-parse :ddaanet)" = "$staged_pin" ]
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
  [ "$(git -C memory rev-parse :ddaanet)" = "$staged_pin" ]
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
