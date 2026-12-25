#!/usr/bin/env bash
# Fixtures and paragraph assertions shared by the unresolvable-pin suites
# (unresolvable_pin.bats, unresolvable_pin_channels.bats): a tier gitlink or a
# parent pin on a commit no repository holds, an ssh stub serving a local bare
# repo, and per-paragraph matchers over the hook JSON in $output.
#
# $stderr and $output are bats' `run` captures; shellcheck cannot see them. The
# fixtures leave $lost, $tier_remote, $memory_remote, $gitlink_before,
# $staged_pin, $recorded_pin, $live_before and $recording for the @test bodies that load this file.
# shellcheck disable=SC2154,SC2034

# shellcheck source=tests/helpers/gh-mock.bash
source "$BATS_TEST_DIRNAME/helpers/gh-mock.bash"

# --- assertions ---------------------------------------------------------------

session_start() {
  enable_gitlore
  export GITLORE_LAUNCHED=1
  run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
}

# Succeed when ONE paragraph of channel $1 contains every literal after it; one
# starting with `!` must be absent. Reads the hook JSON from $output.
para_fixed() {
  local channel="$1" lits
  shift
  lits=$(jq -nc '$ARGS.positional' --args "$@") || return 1
  jq -e --argjson lits "$lits" "($channel // \"\") | split(\"\\n\\n\") | any(.[]; . as \$p | all(\$lits[]; . as \$l | if (\$l | startswith(\"!\")) then (\$p | contains(\$l[1:]) | not) else (\$p | contains(\$l)) end))" <<<"$output" >/dev/null
}

# Succeed when NO paragraph of channel $1 holds anchor $2 together with any of
# the literals after it (compared without case). Reads the hook JSON from
# $output. The negative form of para_fixed: "some paragraph naming the anchor
# lacks X" is satisfied by the remedy's own paragraph, so a second paragraph
# carrying X slips past it; this fails on any paragraph that holds both.
para_none() {
  local channel="$1" anchor="$2" lits
  shift 2
  lits=$(jq -nc '$ARGS.positional | map(ascii_downcase)' --args "$@") || return 1
  jq -e --arg a "$anchor" --argjson lits "$lits" "($channel // \"\") | split(\"\\n\\n\") | all(.[]; ascii_downcase as \$p | (\$p | contains(\$a | ascii_downcase)) and any(\$lits[]; . as \$l | \$p | contains(\$l)) | not)" <<<"$output" >/dev/null
}

sys_has() { para_fixed .systemMessage "$@" || { printf 'no systemMessage paragraph holds [%s]; systemMessage:\n%s\n' "$*" "$(jq -r '.systemMessage // ""' <<<"$output")" >&2; return 1; }; }
ctx_has() { para_fixed .hookSpecificOutput.additionalContext "$@" || { printf 'no additionalContext paragraph holds [%s]\n' "$*" >&2; return 1; }; }

sys_none() { para_none .systemMessage "$@" || { printf 'a systemMessage paragraph holds [%s]; systemMessage:\n%s\n' "$*" "$(jq -r '.systemMessage // ""' <<<"$output")" >&2; return 1; }; }
ctx_none() { para_none .hookSpecificOutput.additionalContext "$@" || { printf 'an additionalContext paragraph holds [%s]; additionalContext:\n%s\n' "$*" "$(jq -r '.hookSpecificOutput.additionalContext // ""' <<<"$output")" >&2; return 1; }; }

# The whole text a command printed, for the resolver and the commit.
said() { printf '%s\n%s\n' "$output" "$stderr"; }

# --- fixtures -----------------------------------------------------------------

# Serve every ssh fetch from local repository $1, and assert that the module at
# $2 reads its remote back as ssh and can fetch through the stub. The stub
# ignores the host and the command git sends; GIT_SSH_COMMAND is exported
# because the sandbox exports its own, which overrides core.sshCommand. No
# `insteadOf` rewrite: git's own url readers (`remote get-url`) would apply it
# and hand the code under test the local path instead of the ssh form.
serve_ssh_from() {
  local bare="$1" module="$2" stub="$BATS_TEST_TMPDIR/ssh-stub.sh"
  printf '#!/bin/sh\nexec git upload-pack "%s"\n' "$bare" > "$stub"
  chmod +x "$stub"
  export GIT_SSH_COMMAND="$stub"
  case "$(git -C "$module" remote get-url origin)" in
    git@github.com:*|ssh://*) ;;
    *) return 1 ;;
  esac
  [ -n "$(git -C "$module" ls-remote origin refs/heads/live)" ]
}

# A published, composed store whose memory commit on `live` records tier
# ddaanet at a commit that exists in no repository: the shape a raw push in
# memory leaves. Leaves $lost (the commit), $old (the gitlink before) and
# $tier_remote (the tier's origin url).
tier_gitlink_nobody_holds() {
  take_base_store
  gitlink_before=$(git -C memory rev-parse :ddaanet)
  lost=$(unpublished_tier_commit ddaanet)
  tier_remote=$(git -C memory/ddaanet config --get remote.origin.url)
  seed_root_bullet "ddaanet/lost.md" "held by one checkout only"
  # The same memory commit also carries a project fact of root's own.
  printf -- '---\nname: proj\ndescription: ""\n---\n\nbody\n' > memory/proj.md
  seed_root_bullet "proj.md" "a project fact"
  git -C memory add proj.md
  # Two more files whose names break a whitespace split: a space, and a newline.
  printf 'x\n' > "memory/proj notes.md"
  printf 'x\n' > "$(printf 'memory/odd\nname.md')"
  git -C memory add "proj notes.md" "$(printf 'odd\nname.md')"
  git -C memory update-index --add --cacheinfo "160000,$lost,ddaanet"
  git -C memory add MEMORY.md
  git -C memory commit -qm "record a tier commit nobody holds"
  git -C memory push -q . HEAD:refs/heads/live
  git -C memory push -q origin live
  recording=$(git -C memory rev-parse HEAD)
  git -C memory/ddaanet rev-parse -q --verify "${lost}^{commit}" >/dev/null && return 1
  return 0
}

# A memory commit the parent records, that memory's remote does not hold: a
# contributor's pin whose memory was never merged upstream. Leaves $lost and
# $memory_remote.
parent_pin_nobody_holds() {
  wire_memory_remote
  memory_remote=$(git -C memory config --get remote.origin.url)
  local work
  work="$(mktemp -d "$TMP_REPO/mwork.XXXXXX")"
  scratch_clone "$memory_remote" "$work" live || return 1
  printf 'unmerged\n' > "$work/unmerged.md"
  scratch_publish "$work" "memory commit nobody merged" || return 1
  lost=$(git -C "$work" rev-parse HEAD)
  rm -rf "$work"
  git add memory
  git update-index --add --cacheinfo "160000,$lost,memory"
  git commit -qm "record a memory commit nobody merged"
  git -C memory rev-parse -q --verify "${lost}^{commit}" >/dev/null && return 1
  return 0
}

# A memory commit on the memory remote's `live` that records tier ddaanet at a
# commit no repository holds, which this checkout never fetched: the state a
# second checkout meets when the recording one is gone. Local `live` and HEAD
# stay behind it. Leaves $lost, $recording (the remote commit) and $live_before.
# Args: the mounted tiers, ddaanet among them (default "ddaanet").
remote_only_lost_pin() {
  take_base_store "$@"
  live_before=$(git -C memory rev-parse live)
  lost=$(unpublished_tier_commit ddaanet)
  recording=$(memory_remote_records ddaanet "$lost" "- [lost](ddaanet/lost.md) — held by one checkout only")
  git -C memory rev-parse -q --verify "${recording}^{commit}" >/dev/null && return 1
  git -C memory/ddaanet rev-parse -q --verify "${lost}^{commit}" >/dev/null && return 1
  return 0
}

# The lost pin recorded on memory's local `live` alone, ahead of HEAD: another
# checkout of the store committed it there. Leaves $lost, $recording and
# $live_before. Args: the mounted tiers, ddaanet among them (default "ddaanet").
local_live_lost_pin() {
  local other_store="$BATS_TEST_TMPDIR/other-store.git"
  take_base_store "$@"
  live_before=$(git -C memory rev-parse live)
  lost=$(unpublished_tier_commit ddaanet)
  # shellcheck disable=SC2153 # the path make_parent_with_memory or reroot_repo leaves
  git clone -q --bare "$MEMORY_REMOTE" "$other_store"
  recording=$(MEMORY_REMOTE="$other_store" memory_remote_records ddaanet "$lost" "- [lost](ddaanet/lost.md) — held by one checkout only")
  git -C memory fetch -q --no-recurse-submodules "$other_store" live:live
  [ "$(git -C memory rev-parse live)" = "$recording" ]
  [ "$(git -C memory rev-parse HEAD)" = "$live_before" ]
}

# Publish to tier $1's remote a commit that edits a body: with `line`, the index
# gains a line for it too. Echoes its sha. A body-only move leaves root's index
# alone, so it cannot conflict with the line the recording commit added there.
upstream_tier_move() {
  local tier="$1" what="$2" work
  if [ "$what" = line ]; then
    push_tier_fact "$tier" "- [later](later.md) — taken"
    return
  fi
  work="$(mktemp -d "$TMP_REPO/twork.XXXXXX")"
  scratch_clone "$TMP_REPO/.bare-$tier.git" "$work" live || return 1
  printf 'more\n' >> "$work/shared.md"
  scratch_publish "$work" "a body edit" live || return 1
  git -C "$work" rev-parse HEAD
  rm -rf "$work"
}

# remote_only_lost_pin over a fact nobody committed, after a take moved tier
# `other`: the dirty root keeps the move staged. Leaves $staged_pin.
# Args: $1 = `line` or `body`, what the move carries.
lost_pin_beside_a_staged_take() {
  remote_only_lost_pin ddaanet other
  staged_pin=$(upstream_tier_move other "$1")
  printf 'a new fact\n' > memory/new-fact.md
  run ! bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$(git -C memory rev-parse :other)" = "$staged_pin" ]
  [ "$(git -C memory rev-parse HEAD:other)" != "$staged_pin" ]
  git -C memory diff --cached --quiet --ignore-submodules=none -- ddaanet
}

# Another checkout takes a fresh body-only move of `other` and publishes the
# memory commit recording it. Leaves $recorded_pin.
other_checkout_records_a_move() {
  recorded_pin=$(upstream_tier_move other body)
  memory_remote_records other "$recorded_pin" >/dev/null
}

# lost_pin_beside_a_staged_take, the same take having moved ddaanet too: the
# lost tier's own gitlink is staged, at a commit the tier holds.
# Args: $1 = `line` or `body`, what the moves carry.
lost_pin_under_its_own_staged_take() {
  remote_only_lost_pin ddaanet other
  upstream_tier_move ddaanet "$1" >/dev/null
  staged_pin=$(upstream_tier_move other "$1")
  printf 'a new fact\n' > memory/new-fact.md
  run ! bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  [ "$(git -C memory rev-parse :other)" = "$staged_pin" ]
  run ! git -C memory diff --cached --quiet --ignore-submodules=none -- ddaanet
}

# remote_only_lost_pin over a clean root, after a take moved tier `other` to a
# commit that changes no index line while ddaanet's remote was out of reach: the
# take stages the move and commits nothing, and that gitlink is memory's only
# change. A stash of the user's own sits in memory. Leaves $staged_pin.
# Args: $1 = `recorded` when memory's remote already records an earlier move of
# `other`, left in $recorded_pin.
lost_pin_beside_a_take_staged_alone() {
  local url
  remote_only_lost_pin ddaanet other
  [ "${1-}" != recorded ] || other_checkout_records_a_move
  printf 'mine\n' > memory/mine.md
  git -C memory stash push -q -u -m "the user's own"
  staged_pin=$(upstream_tier_move other body)
  url=$(git -C memory/ddaanet config remote.origin.url)
  git -C memory/ddaanet config remote.origin.url "$TMP_REPO/.no-such-remote.git"
  run ! bash "$PLUGIN_ROOT/scripts/merge-memory.sh"
  git -C memory/ddaanet config remote.origin.url "$url"
  [ "$(git -C memory rev-parse :other)" = "$staged_pin" ]
  [ "$(git -C memory diff --cached --name-only --ignore-submodules=none)" = other ]
  [ -z "$(git -C memory status --porcelain --ignore-submodules=all)" ]
}

# remote_only_lost_pin over a fact nobody committed, then an add-tier of
# `fresh`, which a store with pending work keeps staged. Leaves $staged_pin.
# Args: $1 = `line` when the tier's index holds a line, `body` when it has none.
lost_pin_beside_a_staged_mount() {
  local bare
  remote_only_lost_pin
  bare=$(make_tier_remote fresh)
  if [ "$1" = line ]; then
    staged_pin=$(push_tier_fact fresh "- [arrived](arrived.md) — with the mount")
  else
    staged_pin=$(git -C "$bare" rev-parse live)
  fi
  printf 'a new fact\n' > memory/new-fact.md
  install_gh_mock
  mount_fresh_in .
  [ "$(git -C memory rev-parse :fresh)" = "$staged_pin" ]
  run ! git -C memory rev-parse -q --verify HEAD:fresh
}

# Mount tier `fresh`, from the remote every checkout of the fixture shares.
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

# Follow resolve's printed remedy for a lost pin only memory's remote records
# while the tier's remote is out of reach: its revert step refuses and its last
# line restores memory's changes, so HEAD and `live` now record the lost pin
# under them, the state `revert-pin` itself meets.
bring_lost_pin_onto_head() {
  local url
  url=$(git -C memory/ddaanet config remote.origin.url)
  CLAUDECODE='' run --separate-stderr bash "${RESOLVE:-$PLUGIN_ROOT/scripts/resolve.sh}"
  git -C memory/ddaanet config remote.origin.url "$TMP_REPO/.no-such-remote.git"
  run ! follow_printed "$(said)"
  git -C memory/ddaanet config remote.origin.url "$url"
  run ! grep -qF gitlore-resolve <<<"$(git -C memory stash list)"
  [ "$(git -C memory rev-parse HEAD)" = "$recording" ]
  [ "$(git -C memory rev-parse live)" = "$recording" ]
}

# The revert of $recording landed on `live`, HEAD with it, and the lost tier is
# back at the commit it was recorded at before, in the index too.
lost_pin_reverted() {
  git -C memory merge-base --is-ancestor "$recording" live
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  [ "$(git -C memory rev-parse live:ddaanet)" = "$(git -C memory rev-parse "$live_before:ddaanet")" ]
  [ "$(git -C memory rev-parse :ddaanet)" = "$(git -C memory rev-parse "$live_before:ddaanet")" ]
}

# The take's move of `other` is still staged, not committed, and on disk.
other_still_staged() {
  [ "$(git -C memory rev-parse :other)" = "$staged_pin" ] || {
    printf 'the move of other is no longer staged:\n%s\n' "$(git -C memory status --short)" >&2
    return 1
  }
  [ "$(git -C memory rev-parse live:other)" = "$(git -C memory rev-parse "$live_before:other")" ]
  [ "$(git -C memory/other rev-parse HEAD)" = "$staged_pin" ]
}

# The repair kept memory's own record of `other`, $recorded_pin, in HEAD and the
# index. With the tier's worktree still where the dropped move left it, a commit
# through gitlore-commit aborts rather than record that older commit; after the
# take the report names, the same commit lands and keeps the record.
other_recorded_pin_kept() {
  local ref before
  [ "$(git -C memory/other rev-parse HEAD)" = "$staged_pin" ]
  for ref in HEAD:other :other; do
    [ "$(git -C memory rev-parse "$ref")" = "$recorded_pin" ] || {
      printf '%s moved off the recorded commit:\n%s\n' "$ref" "$(git -C memory status --short)" >&2
      return 1
    }
  done
  before=$(git -C memory rev-parse HEAD)
  printf 'one more fact\n' > memory/one-more.md
  run ! commit_one_more_fact
  [ "$(git -C memory rev-parse HEAD)" = "$before" ]
  [ "$(git -C memory rev-parse :other)" = "$recorded_pin" ]
  bash "$PLUGIN_ROOT/scripts/merge-memory.sh" >&2
  commit_one_more_fact >&2
  git -C memory cat-file -e live:one-more.md
  [ "$(git -C memory rev-parse live:other)" = "$recorded_pin" ]
  [ "$(git -C memory/other rev-parse HEAD)" = "$recorded_pin" ]
}

commit_one_more_fact() {
  printf '== memory ==\nmemory: one more fact\n' | bash "$PLUGIN_ROOT/bin/gitlore-commit"
}

# The add-tier mount of `fresh` is whole: gitlink and `.gitmodules` entry staged,
# manifest line present, worktree on its commit with its files.
mount_survives() {
  [ "$(git -C memory rev-parse :fresh)" = "$staged_pin" ] || {
    printf 'the mount is no longer staged:\n%s\n' "$(git -C memory status --short)" >&2
    return 1
  }
  [ "$(git -C memory config --blob :.gitmodules submodule.fresh.path)" = fresh ]
  [ "$(git config --file memory/.gitmodules submodule.fresh.path)" = fresh ]
  grep -qxF fresh memory/.gitlore-tiers
  [ "$(git -C memory/fresh rev-parse HEAD)" = "$staged_pin" ]
  [ -z "$(git -C memory/fresh status --porcelain)" ]
}

# The fixture root and the plugin root move to paths holding a `$`, which a
# printed command must quote for the shell; called first in a test. Leaves
# $RESOLVE, the resolver reached through the moved plugin root.
dollar_paths() {
  local outer="$BATS_TEST_TMPDIR/outer \$HOME dir" plugin="$BATS_TEST_TMPDIR/plugin \$HOME"
  ln -s "$PLUGIN_ROOT" "$plugin"
  RESOLVE="$plugin/scripts/resolve.sh"
  reroot_repo "$outer/proj \$HOME dir"
}

# Follow the commands text $1 prints, each a line `cd <dir> && ...`, as a
# reader does: in order, and once one fails, only the last, which the text says
# runs whether or not the ones before it went through. Return 1 when any step
# that ran failed, after printing it. What the last one said is left for
# restore_report.
follow_printed() {
  local text="$1" cmds cmd n i=0 rc=0
  cmds=$(printed_commands "$text")
  n=$(printf '%s\n' "$cmds" | grep -c . || true)
  [ "$n" -gt 0 ] || { printf 'no command printed:\n%s\n' "$text" >&2; return 1; }
  while IFS= read -r cmd; do
    i=$((i + 1))
    [ "$rc" -eq 0 ] || [ "$i" -eq "$n" ] || continue
    bash -c "$cmd" >"$BATS_TEST_TMPDIR/last-step" 2>&1 || { rc=1; printf 'printed step failed: %s\n' "$cmd" >&2; }
  done <<<"$cmds"
  return "$rc"
}

# What the last printed command follow_printed ran said, both streams.
restore_report() { cat "$BATS_TEST_TMPDIR/last-step"; }

# Run, in order, every `cd "<dir>" && ...` command in $1 that mentions $2, as
# the user pastes them.
run_printed_commands() {
  local text="$1" word="$2" cmd
  while IFS= read -r cmd; do
    [ -n "$cmd" ] || continue
    bash -c "$cmd" || return 1
  done < <(printed_commands "$text" \
    | grep -F -- "$word" || true)
}
