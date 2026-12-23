#!/usr/bin/env bats
# The last line of a lost-pin remedy (docs/references/unresolvable-pin-repair.md), which
# restores the changes the first one set aside: `stash pop --index`, then a
# `stash apply` of the same entry when the first fails. What comes back, what
# the kept entry still holds, and the printed line that drops it, with every
# printed line run verbatim. The restores that meet no conflict in the suites
# release_fix_unresolvable*.bats and unresolvable_pin_local_live.bats are the
# other half.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# The fixtures leave $recording and $live_before for the helpers this file loads.
# shellcheck disable=SC2154,SC2034,SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/merge-memory
load helpers/take-order
load helpers/unresolvable-pin

# --- fixtures -----------------------------------------------------------------

# A stash of the user's own, holding memory file $1 and nothing else.
stash_of_the_users() {
  printf 'mine\n' > "memory/$1"
  git -C memory stash push -q -u -m "the user's $1" -- "$1"
}

# A lost pin on HEAD and `live`, its index line the last of root's, under a new
# fact and another tier's staged move, beside an older stash of the user's own;
# then a line added next to the lost one, the last of root's index, unstaged.
lost_pin_on_head_beside_an_index_line() {
  lost_pin_beside_a_staged_take body
  bring_lost_pin_onto_head
  stash_of_the_users older.md
  [[ "$(tail -n 1 memory/MEMORY.md)" == *"(ddaanet/lost.md)"* ]]
  seed_root_bullet nearby.md "a line next to the lost one"
}

# A lost pin on HEAD and `live` beside another tier's staged move, then a staged
# line three above the lost one in root's index: near enough that `pop --index`
# refuses once the revert removes the lost line, far enough that a merge is clean.
lost_pin_on_head_near_a_staged_line() {
  lost_pin_beside_a_staged_take body
  bring_lost_pin_onto_head
  reword_nearby_line "the staged wording"
  git -C memory add MEMORY.md
}

# Root's index with the line of nearby.md, worded $1, under its heading.
reword_nearby_line() {
  local kept
  kept=$(grep -vF '(nearby.md)' memory/MEMORY.md)
  printf '%s\n' "$kept" | awk -v line="- [nearby](nearby.md) — $1" '{ print } NR == 1 { print line }' > memory/MEMORY.md
  [ "$(sed -n 2p memory/MEMORY.md)" = "- [nearby](nearby.md) — $1" ]
}

# A lost pin only memory's remote records, on a commit that also mounts `fresh`,
# beside the same mount staged here and a new fact: the revert step refuses, on
# a root fact the recording commit added and a later commit edited, and the
# restore conflicts in root's index. Leaves $staged_pin.
lost_pin_beside_a_mount_committed_elsewhere() {
  take_base_store
  second_checkout_records_a_lost_pin proj.md
  make_tier_remote fresh >/dev/null
  staged_pin=$(push_tier_fact fresh "- [arrived](arrived.md) — with the mount")
  install_gh_mock
  mount_fresh_in "$second"
  second_checkout_edits proj.md
  second_checkout_pushes_memory
  printf 'a new fact\n' > memory/new-fact.md
  mount_fresh_in .
  mount_survives
}

# The store as a second checkout of this repository, in $second, sharing its
# remotes. It records a fact of ddaanet in memory and never publishes the tier
# commit. Leaves $recording.
# Args: $1 = a root fact file the recording commit adds too (optional).
second_checkout_records_a_lost_pin() {
  second="$BATS_TEST_TMPDIR/second"
  mkdir "$second"
  cp -a "$TMP_REPO/." "$second/"
  (
    cd "$second" || exit 1
    if [ -n "${1-}" ]; then
      printf -- '---\nname: %s\ndescription: ""\n---\n\nbody\n' "${1%.md}" > "memory/$1"
      seed_root_bullet "$1" "a project fact"
    fi
    seed_root_bullet ddaanet/lost.md "held by the second checkout"
    printf -- '---\nname: lost\ndescription: "held by the second checkout"\n---\n\nbody\n' > memory/ddaanet/lost.md
    bash "$PLUGIN_ROOT/bin/gitlore-compose"
    printf '== memory ==\nmemory: a lost fact\n== ddaanet ==\na lost fact\n' | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
  recording=$(git -C "$second/memory" rev-parse live)
  lost=$(git -C "$second/memory" rev-parse live:ddaanet)
  [ "$lost" != "$(git -C memory rev-parse live:ddaanet)" ]
}

# The second checkout edits root fact $1 in a memory commit of its own.
second_checkout_edits() {
  (
    cd "$second" || exit 1
    printf 'edited later\n' >> "memory/$1"
    printf '== memory ==\nmemory: edit %s\n' "$1" | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
  git -C "$second/memory" show "live:$1" | grep -qxF 'edited later'
}

# The second checkout pushes memory past gitlore, the tier commit unpublished.
second_checkout_pushes_memory() {
  git -C "$second/memory" push -q --no-recurse-submodules origin live
  run ! git -C memory/ddaanet rev-parse -q --verify "${lost}^{commit}"
}

# Both checkouts mount tier `fresh`, the second in a commit of its own.
# Args: $1 = the checkout, a directory.
mount_fresh_in() {
  local bare="$TMP_REPO/.bare-fresh.git"
  printf '%s\n' "mode=mount" "name=fresh" "url=$bare" > "$BATS_TEST_TMPDIR/intent"
  (
    cd "$1" || exit 1
    GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always \
      bash "$PLUGIN_ROOT/scripts/add-tier.sh" < "$BATS_TEST_TMPDIR/intent"
  ) >/dev/null
}

# --- assertions ---------------------------------------------------------------

# The subjects of memory's stash entries, newest first, each remedy tag cut to
# its fixed part.
stash_subjects() {
  git -C memory stash list --format=%s | sed -e 's/^On [^:]*: //' -e 's/^\(gitlore-resolve\)-.*/\1/'
}

stash_subjects_are() {
  local want
  want=$(printf '%s\n' "$@")
  [ "$(stash_subjects)" = "$want" ] || { printf 'stash entries:\n%s\nwant:\n%s\n' "$(git -C memory stash list)" "$want" >&2; return 1; }
}

# The command text $1 prints for dropping the entry git keeps.
printed_drop() {
  printf '%s\n' "$1" | sed -n 's/.* drop that entry with: \(cd .*\)$/\1/p'
}

# The message names the kept entry, the user's own changes in it by their base,
# what to do before dropping it, and the command, which drops that entry alone. Args: $1 = the text, then the entries
# left afterwards.
kept_entry_drops() {
  local text="$1" drop
  shift
  [[ "$text" == *"conflict markers"* ]] || { printf 'no word of the conflict markers:\n%s\n' "$text" >&2; return 1; }
  [[ "$text" == *"git add"* ]] || { printf 'no word of staging the resolved files:\n%s\n' "$text" >&2; return 1; }
  [[ "$text" == *"from stash@{n}^1 to stash@{n}^2 "*"from stash@{n}^1 to stash@{n} "*"stash@{n}^3"* ]] || { printf 'no word of the base the changes are read from:\n%s\n' "$text" >&2; return 1; }
  [[ "$text" == *"unstaged"* ]] || { printf 'no word that staged edits come back unstaged:\n%s\n' "$text" >&2; return 1; }
  drop=$(printed_drop "$text")
  [ -n "$drop" ] || { printf 'no command drops the kept entry:\n%s\n' "$text" >&2; return 1; }
  bash -c "$drop" >&2
  stash_subjects_are "$@"
}

# The stash entry a remedy left, as `stash@{n}`.
kept_entry() {
  local entry
  entry=$(git -C memory stash list --format='%gd %gs' | sed -n 's/^\(stash@{[0-9]*}\) .*gitlore-resolve-.*/\1/p')
  [ -n "$entry" ] || { printf 'no entry was kept; memory holds:\n%s\n' "$(git -C memory status --short)" >&2; return 1; }
  printf '%s\n' "$entry"
}

# What the skill reference's `git -C <memory> $1` commands print for the kept
# entry, run as written there. Args: $1 = the git subcommand, $2 = how many such
# commands the reference holds.
reference_reads() {
  local cmds entry
  entry=$(kept_entry) || return 1
  cmds=$(sed -n "s/^ *\\(git -C <memory> $1 .*\\)\$/\\1/p" "$PLUGIN_ROOT/skills/resolve/references/pin-and-abort.md")
  [ "$(printf '%s' "$cmds" | grep -c .)" -eq "$2" ] || { printf 'the reference does not hold %s %s command(s):\n%s\n' "$2" "$1" "$cmds" >&2; return 1; }
  cmds=${cmds//<memory>/memory}
  bash -ec "${cmds//<entry>/$entry}"
}

# Do what the message $1 asks over a conflict in root's index, and no more: take
# out the markers, stage the file where it says so, run its drop line.
settle_conflict_as_told() {
  local text="$1" resolved
  resolved=$(grep -vE '^(<<<<<<<|=======|>>>>>>>|\|\|\|\|\|\|\|)' memory/MEMORY.md)
  printf '%s\n' "$resolved" > memory/MEMORY.md
  [[ "$text" != *"git add"* ]] || git -C memory add MEMORY.md
  bash -c "$(printed_drop "$text")" >&2
}

# A line added next to the lost one is back in root's index, inside a conflict.
nearby_line_in_markers() {
  grep -q '^<<<<<<< ' memory/MEMORY.md || { printf 'no conflict markers in the index:\n%s\nstatus:\n%s\n' "$(cat memory/MEMORY.md)" "$(git -C memory status --short)" >&2; return 1; }
  grep -qF '(nearby.md)' memory/MEMORY.md
}

# --- tests --------------------------------------------------------------------

@test "revert-pin's restore over a staged index line next to the one the revert removes brings everything back, markers in the index, and keeps the entry" {
  lost_pin_on_head_beside_an_index_line
  git -C memory add MEMORY.md
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  text=$stderr
  run ! follow_printed "$text"
  lost_pin_reverted
  nearby_line_in_markers
  other_still_staged
  grep -qF 'a new fact' memory/new-fact.md
  stash_subjects_are gitlore-resolve "the user's older.md"
  kept_entry_drops "$text" "the user's older.md"
}

# `pop --index` applies the staged half and conflicts in the worktree. The apply
# after it refuses over the unmerged index and changes nothing.
@test "revert-pin's restore over an unstaged index line next to the one the revert removes brings everything back once, and keeps the entry" {
  lost_pin_on_head_beside_an_index_line
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  text=$stderr
  run ! follow_printed "$text"
  lost_pin_reverted
  nearby_line_in_markers
  [ "$(grep -c '^<<<<<<< ' memory/MEMORY.md)" -eq 1 ]
  other_still_staged
  grep -qF 'a new fact' memory/new-fact.md
  stash_subjects_are gitlore-resolve "the user's older.md"
  kept_entry_drops "$text" "the user's older.md"
}

@test "the restore's fallback applies the entry the remedy set aside, not a stash made after it" {
  lost_pin_on_head_beside_an_index_line
  git -C memory add MEMORY.md
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  text=$stderr
  cmds=$(printed_commands "$text")
  while IFS= read -r cmd; do
    bash -c "$cmd" >/dev/null 2>&1
  done < <(printf '%s\n' "$cmds" | sed '$d')
  stash_of_the_users newer.md
  run ! bash -c "$(printf '%s\n' "$cmds" | tail -n 1)"
  nearby_line_in_markers
  [ ! -e memory/newer.md ]
  stash_subjects_are "the user's newer.md" gitlore-resolve "the user's older.md"
  kept_entry_drops "$text" "the user's newer.md" "the user's older.md"
}

@test "/gitlore:resolve's restore of a take another checkout recorded too brings the fact back, leaves no conflict and keeps the entry" {
  take_base_store ddaanet other
  live_before=$(git -C memory rev-parse live)
  second_checkout_records_a_lost_pin
  staged_pin=$(upstream_tier_move other line)
  recorded_pin=$staged_pin
  (cd "$second" && bash "$PLUGIN_ROOT/scripts/merge-memory.sh") >/dev/null 2>&1
  second_checkout_pushes_memory
  printf 'a new fact\n' > memory/new-fact.md
  # Refuses over the fact, with the move and its index line left staged.
  run ! bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$(git -C memory diff --cached --name-only --ignore-submodules=none | paste -sd, -)" = "MEMORY.md,other" ]
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  follow_printed "$(said)"
  lost_pin_reverted
  grep -qF 'a new fact' memory/new-fact.md
  [ "$(grep -cF '(other/later.md)' memory/MEMORY.md)" -eq 1 ]
  [ "$(git -C memory rev-parse :other)" = "$recorded_pin" ]
  [ "$(git -C memory status --porcelain --ignore-submodules=none)" = "?? new-fact.md" ]
  stash_subjects_are gitlore-resolve
  kept_entry_drops "$(said)"
}

# The second checkout committed the mount's index line next to the lost one, so
# the revert step refuses and root's index is what the restore conflicts in; the
# identical `.gitmodules` and `.gitlore-tiers` edits merge.
@test "/gitlore:resolve's restore of a mount another checkout committed too brings the fact back, leaves the mount whole and conflicts in root's index alone" {
  lost_pin_beside_a_mount_committed_elsewhere
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  text=$(said)
  run ! follow_printed "$text"
  grep -qF 'a new fact' memory/new-fact.md || { printf 'the new fact is left in the stash\n' >&2; return 1; }
  mount_survives
  [ "$(git -C memory status --porcelain --ignore-submodules=all)" = "$(printf 'UU MEMORY.md\n?? new-fact.md')" ]
  grep -q '^<<<<<<< ' memory/MEMORY.md
  grep -qF '(fresh/arrived.md)' memory/MEMORY.md
  stash_subjects_are gitlore-resolve
  kept_entry_drops "$text"
}

@test "/gitlore:resolve's restore that meets no conflict brings a staged edit back staged, and the printed drop then takes nothing" {
  remote_only_lost_pin
  stash_of_the_users older.md
  seed_root_bullet nearby.md "a staged line"
  git -C memory add MEMORY.md
  printf 'a new fact\n' > memory/new-fact.md
  before=$(git -C memory diff --cached)
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  text=$(said)
  follow_printed "$text"
  lost_pin_reverted
  [ "$(git -C memory diff --cached)" = "$before" ]
  [ "$(git -C memory status --porcelain --ignore-submodules=all)" = "$(printf 'M  MEMORY.md\n?? new-fact.md')" ]
  stash_subjects_are "the user's older.md"
  drop=$(printed_drop "$text")
  [ -n "$drop" ] || { printf 'no command drops a kept entry:\n%s\n' "$text" >&2; return 1; }
  run ! bash -c "$drop"
  stash_subjects_are "the user's older.md"
}

@test "/gitlore:resolve's restore over a new file the remote's memory also has brings the rest back, and the message says where the kept entry holds it" {
  take_base_store
  second_checkout_records_a_lost_pin
  (
    cd "$second" || exit 1
    printf 'theirs\n' > memory/same.md
    printf '== memory ==\nmemory: a fact of the same name\n' | bash "$PLUGIN_ROOT/bin/gitlore-commit"
  ) >/dev/null
  second_checkout_pushes_memory
  printf 'ours\n' > memory/same.md
  printf 'a new fact\n' > memory/new-fact.md
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  text=$(said)
  run ! follow_printed "$text"
  [ "$(cat memory/same.md)" = theirs ]
  grep -qF 'a new fact' memory/new-fact.md
  stash_subjects_are gitlore-resolve
  # The set-aside version is among the changes to bring back, and memory's file
  # stays the one the repair brought.
  untracked=$(reference_reads ls-tree 1)
  grep -qxF same.md <<<"$untracked"
  [ "$(git -C memory show 'stash@{0}^3:same.md')" = ours ]
  [ "$(cat memory/same.md)" = theirs ]
  kept_entry_drops "$text"
}

@test "revert-pin's restore and its drop line, over paths holding a \$, run through bash as printed" {
  dollar_paths
  lost_pin_on_head_beside_an_index_line
  git -C memory add MEMORY.md
  run --separate-stderr bash "$RESOLVE" revert-pin ddaanet
  [ "$status" -ne 0 ]
  text=$stderr
  run ! follow_printed "$text"
  nearby_line_in_markers
  grep -qF 'a new fact' memory/new-fact.md
  kept_entry_drops "$text" "the user's older.md"
}

@test "revert-pin's restore that merges a staged index line worded again in the worktree keeps the entry, which holds the staged wording" {
  lost_pin_on_head_near_a_staged_line
  reword_nearby_line "the wording after it"
  [ "$(git -C memory status --porcelain -- MEMORY.md)" = "MM MEMORY.md" ]
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  text=$stderr
  follow_printed "$text"
  lost_pin_reverted
  grep -qF 'the wording after it' memory/MEMORY.md
  # What makes the entry the only holder of the staged wording.
  run ! grep -qF 'the staged wording' memory/MEMORY.md
  run ! grep -qF 'the staged wording' <<<"$(git -C memory show :MEMORY.md)"
  entry=$(kept_entry)
  grep -qF 'the staged wording' <<<"$(git -C memory show "$entry^2:MEMORY.md")"
  [[ "$text" == *"^2"* ]] || { printf 'the message does not say where the staged version is:\n%s\n' "$text" >&2; return 1; }
  kept_entry_drops "$text"
}

@test "revert-pin's restore that merges a staged index line keeps the entry, which holds another tier's staged gitlink" {
  lost_pin_on_head_near_a_staged_line
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  text=$stderr
  follow_printed "$text"
  lost_pin_reverted
  grep -qF 'the staged wording' memory/MEMORY.md
  run ! grep -q '^<<<<<<< ' memory/MEMORY.md
  # The worktree of the tier never moved; the index alone can lose the commit.
  [ "$(git -C memory/other rev-parse HEAD)" = "$staged_pin" ]
  entry=$(kept_entry)
  [ "$(git -C memory rev-parse "$entry^2:other")" = "$staged_pin" ]
  [[ "$text" == *"gitlink"*"unstaged"* ]] || { printf 'the message does not say a gitlink can come back unstaged:\n%s\n' "$text" >&2; return 1; }
  kept_entry_drops "$text"
}

@test "the changes read from a kept entry's base are the user's own, without the lost pin and index line the entry also holds" {
  lost_pin_on_head_near_a_staged_line
  reword_nearby_line "the wording after it"
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  follow_printed "$stderr"
  lost_pin_reverted
  # The snapshot holds what the revert removed, so it differs from memory by it.
  entry=$(kept_entry)
  [ "$(git -C memory rev-parse "$entry^2:ddaanet")" = "$lost" ]
  grep -qF '(ddaanet/lost.md)' <<<"$(git -C memory show "$entry^2:MEMORY.md")"
  run ! grep -qF '(ddaanet/lost.md)' memory/MEMORY.md
  # Without the context lines, which can show the lost one.
  changes=$(reference_reads diff 2 | grep '^[-+]')
  grep -qxF -- '+- [nearby](nearby.md) — the staged wording' <<<"$changes"
  grep -qxF -- '+- [nearby](nearby.md) — the wording after it' <<<"$changes"
  grep -qxF -- "+Subproject commit $staged_pin" <<<"$changes"
  run ! grep -F -e "$lost" -e '(ddaanet/lost.md)' -e 'b/ddaanet' <<<"$changes"
}

@test "a conflicted restore settled as its message says lets the next set-aside and restore through" {
  lost_pin_beside_a_mount_committed_elsewhere
  CLAUDECODE='' run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh"
  [ "$status" -ne 0 ]
  text=$(said)
  run ! follow_printed "$text"
  [ "$(git -C memory status --porcelain -- MEMORY.md)" = "UU MEMORY.md" ]
  settle_conflict_as_told "$text"
  stash_subjects_are
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/resolve.sh" revert-pin ddaanet
  [ "$status" -ne 0 ]
  cmds=$(printed_commands "$stderr")
  bash -c "$(printf '%s\n' "$cmds" | head -n 1)" >&2
  stash_subjects_are gitlore-resolve
  [ ! -e memory/new-fact.md ]
  bash -c "$(printf '%s\n' "$cmds" | tail -n 1)" >&2
  stash_subjects_are
  grep -qF 'a new fact' memory/new-fact.md
  grep -qF '(fresh/arrived.md)' memory/MEMORY.md
  mount_survives
}
