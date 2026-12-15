#!/usr/bin/env bats
# Two refusals of the unresolvable-pin path (docs/references/unresolvable-pin.md).
# A tier fetch that fails cannot tell an unfetched commit from a lost one, so
# neither /gitlore:resolve nor `revert-pin` reads it as the remote lacking the
# pin. And `revert-pin` refusing a memory store with uncommitted changes gives a
# remedy that can be followed: a commit cannot, since the pin guard refuses a
# commit over a tier pin the tier lacks.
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

# Memory's live records tier ddaanet at a commit the tier's remote holds and
# this checkout of the tier lacks, and the tier's remote url names no
# repository, so the fetch that would bring the commit fails. Leaves $held and
# $recording.
tier_pin_behind_an_unreachable_remote() {
  take_base_store
  held=$(push_tier_fact ddaanet "- [held](held.md) — on the remote")
  git -C memory update-index --add --cacheinfo "160000,$held,ddaanet"
  git -C memory commit -qm "record a tier commit its remote holds"
  git -C memory push -q . HEAD:refs/heads/live
  git -C memory push -q origin live
  recording=$(git -C memory rev-parse HEAD)
  git -C "$TMP_REPO/.bare-ddaanet.git" cat-file -e "$held^{commit}"
  git -C memory/ddaanet config remote.origin.url "$TMP_REPO/.no-such-remote.git"
  run ! git -C memory/ddaanet rev-parse -q --verify "$held^{commit}"
}

@test "/gitlore:resolve does not report a pin as one the tier's remote lacks when the fetch of that remote failed" {
  tier_pin_behind_an_unreachable_remote
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  all=$(said)
  # Positive first: the resolver names the pin and does not call the store
  # healthy over it.
  [ "$status" -ne 0 ]
  [[ "$all" != *"healthy"* ]] || { printf 'resolve calls the store healthy:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" == *"${held:0:12}"* ]] || { printf 'resolve never names %s:\n%s\n' "${held:0:12}" "$all" >&2; return 1; }
  [[ "$all" != *"nor its remote"* ]] || {
    printf 'resolve says the remote lacks a commit it never read:\n%s\n' "$all" >&2
    return 1
  }
  [[ "$all" != *"revert-pin"* ]] || {
    printf 'resolve offers the revert over a commit the remote may hold:\n%s\n' "$all" >&2
    return 1
  }
}

@test "revert-pin reverts nothing when the fetch of the tier's remote failed" {
  tier_pin_behind_an_unreachable_remote
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$(git -C memory rev-parse live)" = "$recording" ] || {
    printf 'revert-pin moved live over a commit the remote may hold:\n%s\n' "$(said)" >&2
    return 1
  }
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"Nothing was reverted"* ]]
}

@test "revert-pin refusing uncommitted changes gives a remedy that, followed, reverts and keeps the changes" {
  tier_gitlink_nobody_holds
  # The lost tier sits off the commit memory records, here ahead of it.
  printf 'local\n' > memory/ddaanet/local.md
  git -C memory/ddaanet add local.md
  git -C memory/ddaanet commit -qm "a local tier commit"
  # A tracked edit to root's index, away from the lines the reverted commit
  # added, and an untracked fact file.
  printf '%s\n' "<!-- an edit in progress -->" "$(cat memory/MEMORY.md)" > memory/MEMORY.md.new
  mv memory/MEMORY.md.new memory/MEMORY.md
  printf 'a new fact\n' > memory/new-fact.md
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [ "$(git -C memory rev-parse live)" = "$recording" ]
  # The commands the refusal names, each a line `cd "<dir>" && ...`, in order.
  cmds=$(printf '%s\n' "$stderr" | sed -n 's/^gitlore:[[:space:]]*\(cd "[^"]*" && .*\)$/\1/p')
  [ "$(printf '%s\n' "$cmds" | grep -c .)" -eq 3 ] || {
    printf 'the refusal names no three-step remedy:\n%s\n' "$stderr" >&2
    return 1
  }
  while IFS= read -r cmd; do
    run --separate-stderr bash -c "$cmd"
    [ "$status" -eq 0 ] || { printf 'remedy step failed: %s\n%s\n%s\n' "$cmd" "$output" "$stderr" >&2; return 1; }
  done <<<"$cmds"
  git -C memory merge-base --is-ancestor "$recording" live
  [ "$(git -C memory rev-parse live)" != "$recording" ]
  [ "$(git -C memory rev-parse live:ddaanet)" = "$gitlink_before" ]
  grep -qF 'a new fact' memory/new-fact.md
  grep -qF 'an edit in progress' memory/MEMORY.md
  # Nothing left staged for the next commit to record by surprise.
  git -C memory diff --cached --quiet
}

# Follow the commands refusal $1 prints, each a line `cd "<dir>" && ...`, as a
# reader does: in order, stopping at the first that fails, except that the
# last still runs when the refusal says it runs whether or not the revert did.
follow_remedy() {
  local refusal="$1" cmds cmd n i=0 failed=0 rc
  cmds=$(printf '%s\n' "$refusal" | sed -n 's/^gitlore:[[:space:]]*\(cd "[^"]*" && .*\)$/\1/p')
  n=$(printf '%s\n' "$cmds" | grep -c .)
  [ "$n" -eq 3 ] || { printf 'the refusal names no three-step remedy:\n%s\n' "$refusal" >&2; return 1; }
  while IFS= read -r cmd; do
    i=$((i + 1))
    if [ "$failed" -eq 1 ]; then
      [ "$i" -eq "$n" ] || continue
      [[ "$refusal" == *"whether or not"* ]] || continue
    fi
    rc=0
    bash -c "$cmd" >/dev/null 2>&1 || rc=$?
    [ "$rc" -eq 0 ] || failed=1
  done <<<"$cmds"
}

@test "revert-pin's uncommitted-changes remedy restores the changes when its revert step refuses too" {
  tier_gitlink_nobody_holds
  printf 'a new fact\n' > memory/new-fact.md
  printf '%s\n' "<!-- an edit in progress -->" "$(cat memory/MEMORY.md)" > memory/MEMORY.md.new
  mv memory/MEMORY.md.new memory/MEMORY.md
  # The revert step then refuses on a later check: the tier's remote is
  # unreachable, so its fetch fails.
  git -C memory/ddaanet config remote.origin.url "$TMP_REPO/.no-such-remote.git"
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  follow_remedy "$stderr"
  [ "$(git -C memory rev-parse live)" = "$recording" ]
  [ -f memory/new-fact.md ] || { printf 'the untracked fact is left in the stash\n' >&2; return 1; }
  grep -qF 'an edit in progress' memory/MEMORY.md
  [ -z "$(git -C memory stash list)" ]
}

# A lost tier gitlink recorded only on memory's remote: the take refuses the
# incoming commit, so resolve reads the remote's `live` as the take does and
# prints the fast-forward that brings the recording commit local, after which
# `revert-pin` applies.

@test "a take refuses a tier commit nobody holds that only memory's remote records" {
  remote_only_lost_pin
  CMD="$PLUGIN_ROOT/scripts/merge-memory.sh"
  run --separate-stderr bash "$CMD"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"${lost:0:12}"* ]]
  [ "$(git -C memory rev-parse live)" = "$live_before" ]
}

@test "/gitlore:resolve over a tier commit only memory's remote records does not say healthy, and prints the fast-forward as a command" {
  remote_only_lost_pin
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  all=$(said)
  [ "$status" -ne 0 ]
  [[ "$all" != *"healthy"* ]] || { printf 'resolve calls the store healthy:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" == *"${lost:0:12}"* ]] || { printf 'resolve never names %s:\n%s\n' "${lost:0:12}" "$all" >&2; return 1; }
  [[ "$all" == *"origin/live"* ]] || { printf 'resolve prints no fast-forward from origin/live:\n%s\n' "$all" >&2; return 1; }
  # It fixes nothing itself.
  [ "$(git -C memory rev-parse live)" = "$live_before" ]
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
}

@test "the printed fast-forward brings the recording commit local, and resolve then reverts it" {
  remote_only_lost_pin
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  run_printed_commands "$(said)" "git -C"
  [ "$(git -C memory rev-parse live)" = "$recording" ]
  [ "$(git -C memory rev-parse HEAD)" = "$recording" ]
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  run_printed_commands "$(said)" "revert-pin"
  [ "$(git -C memory rev-parse live)" != "$recording" ]
  git -C memory merge-base --is-ancestor "$recording" live
  [ "$(git -C memory rev-parse live:ddaanet)" = "$(git -C memory rev-parse "$live_before:ddaanet")" ]
}

@test "revert-pin over a tier commit only memory's remote records refuses with the fast-forward, not 'nothing to revert'" {
  remote_only_lost_pin
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  all=$(said)
  [ "$status" -ne 0 ]
  [[ "$all" != *"nothing to revert"* ]] || { printf 'revert-pin sends the user back to /gitlore:merge:\n%s\n' "$all" >&2; return 1; }
  [[ "$all" == *"${lost:0:12}"* ]] || { printf 'revert-pin never names %s:\n%s\n' "${lost:0:12}" "$all" >&2; return 1; }
  [[ "$all" == *"origin/live"* ]]
  [ "$(git -C memory rev-parse live)" = "$live_before" ]
}

@test "revert-pin's uncommitted-changes refusal says the commit yields where the take would refuse, not that it is refused over the pin" {
  tier_gitlink_nobody_holds
  printf 'a new fact\n' > memory/new-fact.md
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"uncommitted changes"* ]]
  [[ "$stderr" == *"yields where the take would refuse for uncommitted changes"* ]] || {
    printf 'the refusal does not say the commit yields:\n%s\n' "$stderr" >&2
    return 1
  }
  [[ "$stderr" != *"refused over the lost pin"* ]]
}
