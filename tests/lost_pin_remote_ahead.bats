#!/usr/bin/env bats
# A lost tier pin memory's HEAD and `live` record while memory's remote is ahead
# of them and still records it (docs/references/unresolvable-pin-repair.md): another
# checkout published a further memory commit. A revert on the local `live` would
# fork it from the remote, so the fast-forward leads here too.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# The fixtures leave $recording and $live_before for the helpers this file loads.
# shellcheck disable=SC2154,SC2034
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/unresolvable-pin

# --- fixtures -----------------------------------------------------------------

# A second checkout of this repository, in $second, records a fact of ddaanet
# and pushes memory past gitlore, the tier commit unpublished; this checkout
# follows resolve's printed lines, whose revert step refuses while the tier's
# remote is out of reach. HEAD and `live` then record the lost pin. Leaves
# $lost, $recording and $live_before.
lost_pin_from_a_second_checkout() {
  take_base_store
  live_before=$(git -C memory rev-parse live)
  second="$BATS_TEST_TMPDIR/second"
  mkdir "$second"
  cp -a "$TMP_REPO/." "$second/"
  (
    cd "$second" || exit 1
    seed_root_bullet ddaanet/lost.md "held by the second checkout"
    printf -- '---\nname: lost\ndescription: "held by the second checkout"\n---\n\nbody\n' > memory/ddaanet/lost.md
    bash "$PLUGIN_ROOT/bin/gitlore-compose"
    printf '== memory ==\nmemory: a lost fact\n== ddaanet ==\na lost fact\n' | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
  git -C "$second/memory" push -q --no-recurse-submodules origin live
  recording=$(git -C "$second/memory" rev-parse live)
  lost=$(git -C "$second/memory" rev-parse live:ddaanet)
  run ! git -C memory/ddaanet rev-parse -q --verify "${lost}^{commit}"
  bring_lost_pin_onto_head
}

# The second checkout commits root fact $1 and pushes memory past gitlore.
second_checkout_moves_on() {
  (
    cd "$second" || exit 1
    printf -- '---\nname: %s\ndescription: ""\n---\n\nbody\n' "${1%.md}" > "memory/$1"
    seed_root_bullet "$1" "a further fact"
    printf '== memory ==\nmemory: a further fact\n' | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
  git -C "$second/memory" push -q --no-recurse-submodules origin live
  [ "$(git -C "$second/memory" rev-parse live:ddaanet)" = "$lost" ]
  [ "$(git -C "$second/memory" rev-parse live)" != "$recording" ]
}

# A staged fact and an untracked one.
uncommitted_changes() {
  printf 'a staged fact\n' > memory/staged.md
  git -C memory add staged.md
  printf 'a new fact\n' > memory/new-fact.md
}

# --- assertions ---------------------------------------------------------------

# The revert landed and memory's changes are back as they were, none left aside.
changes_restored() {
  lost_pin_reverted
  [ "$(git -C memory show :staged.md)" = 'a staged fact' ]
  grep -qF 'a new fact' memory/new-fact.md
  git -C memory cat-file -e live:further.md
  [ -z "$(git -C memory stash list)" ]
}

# A take goes through once the revert is in place, and memory stays on it.
take_succeeds() {
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$status" -eq 0 ] || { printf 'the take after the revert failed:\n%s\n' "$(said)" >&2; return 1; }
  lost_pin_reverted
}

# --- tests --------------------------------------------------------------------

@test "/gitlore:resolve over a lost pin HEAD records and a remote ahead of it still records prints commands that, followed, revert it and let a take through" {
  lost_pin_from_a_second_checkout
  second_checkout_moves_on further.md
  git -C memory diff --cached --quiet --ignore-submodules=none
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  take_succeeds
  git -C memory cat-file -e live:further.md
}

@test "/gitlore:resolve over a remote ahead that records a later lost pin than HEAD does names that one, and its commands, followed, revert it on top of the remote's memory" {
  lost_pin_from_a_second_checkout
  (
    cd "$second" || exit 1
    printf 'more\n' >> memory/ddaanet/lost.md
    printf '== ddaanet ==\nmore of the lost fact\n' | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
  git -C "$second/memory" push -q --no-recurse-submodules origin live
  later=$(git -C "$second/memory" rev-parse live:ddaanet)
  [ "$later" != "$lost" ]
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  [[ "$(said)" == *"at ${later:0:12}"* ]]
  follow_printed "$(said)"
  git -C memory merge-base --is-ancestor refs/remotes/origin/live live
  [ "$(git -C memory rev-parse live:ddaanet)" = "$lost" ]
}

@test "/gitlore:resolve over a lost pin a remote ahead of HEAD still records, with memory's changes, prints commands that, followed, revert it and restore them" {
  lost_pin_from_a_second_checkout
  second_checkout_moves_on further.md
  uncommitted_changes
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  changes_restored
}

@test "revert-pin over a lost pin a remote ahead of HEAD still records, with memory's changes, prints commands that, followed, revert it and restore them" {
  lost_pin_from_a_second_checkout
  second_checkout_moves_on further.md
  uncommitted_changes
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  follow_printed "$stderr"
  changes_restored
}

# The remote moves on between resolve's report and the revert it printed.
@test "revert-pin refuses, reverting nothing, while memory's remote is ahead and still records the lost pin, and what it prints leads to the revert" {
  lost_pin_from_a_second_checkout
  second_checkout_moves_on further.md
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ] || { printf 'revert-pin forked live from its remote:\n%s\n' "$(git -C memory log --graph --oneline live origin/live)" >&2; return 1; }
  [ "$(git -C memory rev-parse live)" = "$recording" ]
  [ "$(git -C memory rev-parse HEAD)" = "$recording" ]
  follow_printed "$stderr"
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -eq 0 ]
  take_succeeds
}

@test "/gitlore:resolve over a lost pin HEAD records and a remote not ahead prints the revert alone, which, followed, lets a take through" {
  lost_pin_from_a_second_checkout
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  cmds=$(printed_commands "$(said)")
  [[ "$cmds" == *"revert-pin ddaanet" ]]
  [ "$(printf '%s\n' "$cmds" | grep -c .)" -eq 1 ] || { printf 'more than the revert is printed:\n%s\n' "$cmds" >&2; return 1; }
  follow_printed "$(said)"
  take_succeeds
}
