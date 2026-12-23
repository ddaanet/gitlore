#!/usr/bin/env bats
# The same pin as tests/printed_command_quoting.bats, for the commands the
# merge, recovery, compose and staging reports print: each runs through bash as
# printed over a path holding a space, a double quote, a `$` and a backtick.
#
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154,SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/divergence-fixtures
load helpers/stub-synth
load helpers/tier-fixtures
load helpers/index-compose
load helpers/resolve-recovery
load helpers/merge-memory
load helpers/add-tier
load helpers/hostile-repo

# Over the add-tier and resolve-recovery helpers' own: each test builds its
# fixture after moving the root.
setup() {
  setup_tmp_repo
  install_gh_mock
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  export GIT_CONFIG_COUNT=1
  export GIT_CONFIG_KEY_0=protocol.file.allow
  export GIT_CONFIG_VALUE_0=always
}

hostile_memory() {
  hostile_repo
  make_parent_with_memory
  wire_memory_origin
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
}

# A store printed relative to the repo root carries the hostile characters in its
# own path; the repo root stays plain. Sets $STORE, with a remote holding `live`.
hostile_store() {
  # shellcheck disable=SC2016 # the literal `$` and backtick are the point
  STORE='mem "q" $HOME `id` dir'
  make_parent_with_memory "$STORE"
  cd "$TMP_REPO" || return 1
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
  git init -q --bare "$TMP_REPO/.memory-remote.git"
  git -C "$STORE" remote remove origin
  git -C "$STORE" remote add origin "$TMP_REPO/.memory-remote.git"
  git -C "$STORE" push -q origin live
}

# Run printed command $1 from outside the project, as a paste into any shell
# directory would be. $2 names another directory, for a command that names its
# store relative to the repo root.
paste() {
  [ -n "$1" ] || { echo 'no printed command found' >&2; return 1; }
  (cd "${2:-/}" && bash -c "$1") || { printf 'printed command failed: %s\n' "$1" >&2; return 1; }
}

# The `gitlore:   git …` command lines of $1.
git_lines() {
  printf '%s\n' "$1" | sed -n 's/^gitlore:   \(git .*\)$/\1/p'
}

# The command of the "Run `…`" span in $1, up to the closing backtick followed by
# $2 (an escaped backtick in a path does not end it).
run_span() {
  local line
  line=$(printf '%s\n' "$1" | grep -F 'Run `' | head -n 1)
  line=${line#*'Run `'}
  printf '%s\n' "${line%"\`$2"*}"
}

# A `git` in $SHIM that fails every call whose arguments match the case pattern
# $1, and runs the real one otherwise.
git_refusing() {
  SHIM="$BATS_TEST_TMPDIR/shim"
  mkdir -p "$SHIM"
  cat > "$SHIM/git" <<SH
#!/usr/bin/env bash
case " \$* " in
  $1) echo "fatal: shim refuses" >&2; exit 128 ;;
esac
exec "$(command -v git)" "\$@"
SH
  chmod +x "$SHIM/git"
}

# Memory's merge landed, then a checkout moved HEAD off it.
landed_then_moved_off() {
  make_diverged_head_vs_live memory
  resolve_gate || true
  git -C memory commit -q --no-edit
  landed=$(git -C memory rev-parse HEAD)
  git -C memory checkout -q --detach live
}

# Memory's merge result staged, its pointers cleared by a checkout.
staged_without_pointers() {
  make_diverged_head_vs_live memory
  resolve_gate || true
  pending=$(git -C memory rev-parse "$GITLORE_PENDING_REF")
  echo synthesized > memory/SYNTH.md
  git -C memory add -A
  git -C memory checkout -q --detach HEAD
  [ -z "$(git -C memory rev-parse -q --verify MERGE_HEAD)" ]
}

@test "a merge state file naming no commit prints a history command that runs" {
  hostile_memory
  printf '{}\n' > "$(gitlore_merge_state_file memory)"
  run --separate-stderr gitlore_guard_stale_merge_state memory
  [ "$status" -eq 1 ]
  paste "$(git_lines "$stderr")"
}

@test "a landed merge over uncommitted work prints commands that put HEAD back" {
  hostile_memory
  landed_then_moved_off
  echo wip > memory/wip.md
  run --separate-stderr gitlore_guard_stale_merge_state memory
  [ "$status" -eq 1 ]
  [ "$(git_lines "$stderr" | wc -l)" -eq 3 ]
  while IFS= read -r cmd; do paste "$cmd"; done < <(git_lines "$stderr")
  [ "$(git -C memory rev-parse HEAD)" = "$landed" ]
}

@test "a landed merge HEAD cannot be restored to prints a checkout that runs" {
  hostile_memory
  landed_then_moved_off
  git_refusing '*" checkout -q --detach "*'
  PATH="$SHIM:$PATH" run --separate-stderr gitlore_guard_stale_merge_state memory
  [ "$status" -eq 1 ]
  cmd=$(printf '%s\n' "$stderr" | sed -n 's/^gitlore: restore it with: \(.*\), then re-run.*/\1/p')
  paste "$cmd"
  [ "$(git -C memory rev-parse HEAD)" = "$landed" ]
}

@test "a staged merge whose authority is gone prints a diff command that runs" {
  hostile_memory
  staged_without_pointers
  statefile=$(gitlore_merge_state_file memory)
  jq '.target_ref = "gone"' "$statefile" > "$statefile.new"
  mv "$statefile.new" "$statefile"
  run --separate-stderr gitlore_guard_stale_merge_state memory
  [ "$status" -eq 1 ]
  cmd=$(git_lines "$stderr")
  run paste "$cmd"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output" >&2; return 1; }
  [[ "$output" == *"SYNTH.md"* ]]
}

@test "merge pointers that cannot be written print commands that write them" {
  hostile_memory
  staged_without_pointers
  gitdir=$(git -C memory rev-parse --absolute-git-dir)
  chmod u-w "$gitdir"
  run --separate-stderr gitlore_guard_stale_merge_state memory
  chmod u+w "$gitdir"
  [ "$status" -eq 1 ]
  cmds=$(printf '%s\n' "$stderr" | sed -n 's/^gitlore:   \(printf .*\)$/\1/p')
  [ "$(printf '%s\n' "$cmds" | wc -l)" -eq 2 ]
  while IFS= read -r cmd; do paste "$cmd"; done <<<"$cmds"
  [ "$(git -C memory rev-parse MERGE_HEAD)" = "$pending" ]
  [ "$(cat "$gitdir/MERGE_MSG")" = "Merge commit '$pending' into HEAD" ]
}

@test "a recovered tier merge that cannot be staged prints a staging command that runs" {
  hostile_memory
  tier_prepare_head_vs_live ddaanet
  git -C memory/ddaanet commit -q --no-edit
  landed=$(git -C memory/ddaanet rev-parse HEAD)
  git_refusing '*" add -- MEMORY.md "*'
  PATH="$SHIM:$PATH" run --separate-stderr gitlore_guard_stale_merge_state memory/ddaanet
  [ "$status" -eq 0 ]
  paste "$(run_span "$stderr" ' before the next session')"
  [ "$(git -C memory rev-parse ':ddaanet')" = "$landed" ]
}

@test "a take whose pair cannot be staged prints a staging command that runs" {
  hostile_repo
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory
  commit_memory_state
  remote_sha=$(push_tier_fact ddaanet '- [upstream](upstream.md) — from another repo')
  git_refusing '*" add -- MEMORY.md "*'
  PATH="$SHIM:$PATH" run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  paste "$(run_span "$stderr" ' before the next session')"
  [ "$(git -C memory rev-parse ':ddaanet')" = "$remote_sha" ]
}

@test "a mount whose pointer cannot be staged prints a staging command that runs" {
  hostile_store
  bare=$(make_tier_remote ddaanet)
  write_intent mode=mount name=ddaanet "url=$bare"
  git_refusing '*" add -- ddaanet "*'
  PATH="$SHIM:$PATH" run bash "$ADD_TIER" < "$INTENT"
  cmd=$(printf '%s\n' "$output" | sed -n 's/.*could not be staged.* Run: \(.*\)\. git said:.*/\1/p')
  paste "$cmd" "$TMP_REPO"
  [ "$(git -C "$STORE" rev-parse ':ddaanet')" = "$(git -C "$STORE/ddaanet" rev-parse HEAD)" ]
}

@test "a merged tier that cannot be staged prints a staging command that runs" {
  hostile_memory
  make_tier_in_memory ddaanet
  git -C memory rm -q --cached ddaanet
  mkdir "$BATS_TEST_TMPDIR/merged"
  echo ddaanet > "$BATS_TEST_TMPDIR/merged/tiers"
  git_refusing '*" add -- ddaanet "*'
  PATH="$SHIM:$PATH" run gitlore_stage_merged_tiers memory "$BATS_TEST_TMPDIR/merged"
  [ "$status" -eq 1 ]
  paste "$(run_span "$output" '')"
  [ "$(git -C memory rev-parse ':ddaanet')" = "$(git -C memory/ddaanet rev-parse HEAD)" ]
}

@test "a tier moved off its pin prints keep-and-return commands that run" {
  hostile_repo
  pinned_store_with_tier
  move_tier_sideways_off_pin ddaanet
  pinned=$(git -C memory rev-parse :ddaanet)
  moved=$(git -C memory/ddaanet rev-parse HEAD)
  run gitlore_compose memory
  [ "$status" -eq 1 ]
  keep=${output#*'reachable with `'}
  keep=${keep%%'`, return it'*}
  back=${output#*'to the pin with `'}
  back=${back%%'`, then run'*}
  paste "$keep"
  paste "$back"
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$pinned" ]
  [ "$(git -C memory/ddaanet rev-parse "reauthored-${moved:0:12}")" = "$moved" ]
}

@test "a merge gitlore did not prepare prints look and abort commands that run" {
  hostile_store
  make_diverged_head_vs_live "$STORE"
  git -C "$STORE" merge --no-commit --no-ff live >/dev/null
  run --separate-stderr gitlore_guard_stale_merge_state "$STORE"
  [ "$status" -eq 1 ]
  [ "$(git_lines "$stderr" | wc -l)" -eq 2 ]
  while IFS= read -r cmd; do paste "$cmd" "$TMP_REPO"; done < <(git_lines "$stderr")
  [ -z "$(git -C "$STORE" rev-parse -q --verify MERGE_HEAD)" ]
}

@test "a store behind its live prints worktree and checkout commands that run" {
  hostile_memory
  git -C memory commit -q --allow-empty -m ahead
  git -C memory branch -f live HEAD
  git -C memory checkout -q --detach HEAD~
  run --separate-stderr gitlore_check_head_live_agree memory memory
  [ "$status" -eq 1 ]
  look=${stderr#*"If "}
  paste "${look%% shows another*}"
  paste "${stderr##*"back on 'live': "}"
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
}

@test "a store ahead of its live prints a push command that runs" {
  hostile_memory
  git -C memory checkout -q --detach
  git -C memory commit -q --allow-empty -m ahead
  run --separate-stderr gitlore_check_head_live_agree memory memory
  [ "$status" -eq 1 ]
  paste "${stderr##*"to HEAD: "}"
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
}

@test "a merge that could not be prepared or undone prints a checkout that runs" {
  hostile_store
  make_diverged_head_vs_live "$STORE"
  pending=$(git -C "$STORE" rev-parse HEAD)
  # The merge fails leaving no MERGE_HEAD, and every detach after it fails too.
  git_refusing '*" merge --no-commit "*) : > "'"$BATS_TEST_TMPDIR"'/merged"; exit 1 ;;
  *" checkout -q --detach "*) [ ! -f "'"$BATS_TEST_TMPDIR"'/merged" ] || exit 1 ;;
  __none__'
  PATH="$SHIM:$PATH" run --separate-stderr resolve_gate
  [ "$status" -ne 0 ]
  cmd=$(printf '%s\n' "$stderr" | sed -n 's/.*Restore it with: \(git .*\)$/\1/p')
  paste "$cmd" "$TMP_REPO"
  [ "$(git -C "$STORE" rev-parse HEAD)" = "$pending" ]
}

# Copy the plugin to a hostile path and point PLUGIN_ROOT at the copy.
hostile_plugin() {
  # shellcheck disable=SC2016 # the literal `$` and backtick are the point
  local copy="$BATS_TEST_TMPDIR"'/plug "q" $HOME `id` dir'
  mkdir "$copy"
  cp -R "$PLUGIN_ROOT/bin" "$PLUGIN_ROOT/scripts" "$copy/"
  PLUGIN_ROOT="$copy"
  export CLAUDE_PLUGIN_ROOT="$copy"
}

@test "the merge continuation, over hostile repo and plugin paths, runs as printed" {
  hostile_plugin
  hostile_memory
  make_diverged_head_vs_live memory
  run --separate-stderr resolve_gate
  [ "$status" -ne 0 ]
  cmd=$(printed_commands "$stderr" | grep -F 'continue-after-merge')
  paste "$cmd"
  [ -z "$(git -C memory rev-parse -q --verify MERGE_HEAD)" ]
}

@test "the pending-compose abort, over a hostile plugin path, names a command that runs" {
  hostile_plugin
  make_parent_with_memory
  source "$PLUGIN_ROOT/scripts/lib/index-compose-pending.sh"
  run gitlore_say_compose_pending memory/MEMORY.md
  cmd=$(printf '%s\n' "$output" | sed -n 's/^Run \(.*\) in this repository, then.*/\1/p')
  [ -n "$cmd" ]
  run bash -c "$cmd"
  [ "$status" -eq 0 ] || { printf 'printed command failed: %s\n%s\n' "$cmd" "$output" >&2; return 1; }
}

# Leave hostile_store's memory as a clone without submodules has it.
uncheck_store() {
  rm -rf "$STORE"
  mkdir "$STORE"
}

# Run the `git submodule update` command printed in $1, from the repo root its
# path is relative to, and see the store checked out at the recorded commit.
checks_out_store() {
  local cmd
  # shellcheck disable=SC2016 # the backticks are the message's delimiters
  cmd=$(printf '%s\n' "$1" | sed -n 's/.*[Rr]un `\(git submodule update .*\)`.*/\1/p')
  paste "$cmd" "$TMP_REPO" || return 1
  [ -e "$TMP_REPO/$STORE/.git" ] || return 1
  [ "$(git -C "$TMP_REPO/$STORE" rev-parse HEAD)" = "$(git -C "$TMP_REPO" rev-parse ":$STORE")" ]
}

@test "a merge over an unchecked-out store prints a checkout command that runs" {
  hostile_store
  uncheck_store
  run bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$status" -eq 0 ]
  checks_out_store "$output"
}

@test "a push over an unchecked-out store prints a checkout command that runs" {
  hostile_store
  uncheck_store
  run bash "$PLUGIN_ROOT/scripts/push-memory.sh"
  [ "$status" -eq 0 ]
  checks_out_store "$output"
}

@test "a skipped pre-push memory push prints a checkout command that runs" {
  hostile_store
  git -C "$STORE" commit -q --allow-empty -m unpublished
  git add -- "$STORE"
  git commit -q -m "bump memory"
  uncheck_store
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/git-hooks/pre-push" </dev/null
  [ "$status" -eq 0 ]
  checks_out_store "$stderr"
}

@test "an install over an unchecked-out store prints a checkout command that runs" {
  hostile_store
  uncheck_store
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/install/init-submodule.sh" "$STORE"
  [ "$status" -eq 1 ]
  checks_out_store "$stderr"
}

@test "a Vibe install over an unchecked-out store prints a checkout command that runs" {
  hostile_store
  uncheck_store
  export VIBE_HOME="$BATS_TEST_TMPDIR/vibehome"
  run --separate-stderr bash "$PLUGIN_ROOT/scripts/vibe/install.sh" --plugin "$PLUGIN_ROOT"
  [ "$status" -eq 1 ]
  checks_out_store "$stderr"
}
