#!/usr/bin/env bats
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
# The spaced-root case re-roots $TMP_REPO inside its own test body.
# shellcheck disable=SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/stub-synth
load helpers/merge-memory
load helpers/take-order

# Pinned tiers: fast-forward and adoption into the root index, the
# stranded/diverged tier `live`, the staged-pair fallback, and a
# merge-prepared merge's continuation.

@test "fast-forwards a pinned tier and adopts its lines into the root index" {
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory
  commit_memory_state
  gitlink=$(git -C memory rev-parse HEAD:ddaanet)
  remote_sha=$(push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo')

  run bash "$CMD"
  [ "$status" -eq 0 ]
  # The tier moved off its gitlink — the one operation that is allowed to do it.
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$remote_sha" ]
  [ "$(git -C memory/ddaanet rev-parse HEAD)" != "$gitlink" ]
  [ "$(git -C memory/ddaanet rev-parse live)" = "$remote_sha" ]
  # Adopted: the arrived line is in the always-loaded root index, prefixed.
  grep -qF -- '- [upstream](ddaanet/upstream.md) — published by another repo' memory/MEMORY.md
  # The moved gitlink and the recomposed index are one memory change, and an
  # explicit take records it under a canned message rather than leaving the
  # store dirty for the next FR11 episode to explain (D49).
  [ -z "$(git -C memory status --porcelain)" ]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$remote_sha" ]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" != "$gitlink" ]
}

@test "a tier take the root index cannot adopt records nothing and is retaken once the store is fixed" {
  # Staging the gitlink without the up projection puts the tier back on its pin
  # while root still holds the older block, so the next compose writes that
  # older text over the carrier and reports success. A refused end compose
  # therefore records nothing and moves nothing back: the tier stays off its pin,
  # the shape the next take records.
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory
  commit_memory_state
  gitlink=$(git -C memory rev-parse HEAD:ddaanet)
  remote_sha=$(push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo')
  # A real gitlore_compose_check refusal: a line prefixed with an unmounted tier.
  seed_root_bullet "gone/x.md" "a tier that is no longer mounted"

  run --separate-stderr bash "$CMD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"could not take tier 'ddaanet'"* ]]
  [[ "$stderr" == *"gone/x.md"* ]]
  # Nothing recorded: neither staged nor committed...
  [ "$(git -C memory rev-parse ":ddaanet")" = "$gitlink" ]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$gitlink" ]
  # ...and the tier stays on the arrival, in HEAD and `live`.
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$remote_sha" ]
  [ "$(git -C memory/ddaanet rev-parse live)" = "$remote_sha" ]
  run ! grep -qF 'ddaanet/upstream.md' memory/MEMORY.md

  # The printed remedy: fix the store, take again.
  sed -i.bak '/gone\/x\.md/d' memory/MEMORY.md
  rm -f memory/MEMORY.md.bak
  run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$remote_sha" ]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$remote_sha" ]
  grep -qF -- '- [upstream](ddaanet/upstream.md) — published by another repo' memory/MEMORY.md
}

# A take whose pair cannot be staged prints the staging command for a human
# to run. Under a project path holding a space it must still run verbatim,
# from anywhere: quoted, and absolute rather than relative to the project
# root the take ran from. A `git` shim refuses only the pair's `add`, so the
# fetch, the fast-forward and the up projection all land first.
@test "a take whose pair cannot be staged prints a staging command that runs from anywhere under a spaced root" {
  teardown_tmp_repo
  TMP_REPO="$(mktemp -d "${TMPDIR:-/tmp}/gitlore test.XXXXXX")"
  export TMP_REPO
  cd "$TMP_REPO"
  git init -q -b main
  git config user.email "test@example.com"
  git config user.name "Test"
  MEMORY_REMOTE="$TMP_REPO/.memory-remote.git"
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory
  commit_memory_state
  remote_sha=$(push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo')
  fakebin="$BATS_TEST_TMPDIR/fakebin"
  mkdir -p "$fakebin"
  real_git=$(command -v git)
  cat > "$fakebin/git" <<EOF
#!/bin/sh
case " \$* " in
  *" add -- MEMORY.md "*) echo "fatal: shim refuses the pair" >&2; exit 128 ;;
esac
exec "$real_git" "\$@"
EOF
  chmod +x "$fakebin/git"

  PATH="$fakebin:$PATH" run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  # The fixture's shape: the tier advanced and the pair is not staged.
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$remote_sha" ]
  [ "$(git -C memory rev-parse ":ddaanet")" != "$remote_sha" ]
  line=$(printf '%s\n' "$stderr" | grep -F 'could not be staged')
  cmd=${line#*\`}
  cmd=${cmd%%\`*}
  [[ "$cmd" == *'gitlore\ test.'* ]]
  (cd / && eval "$cmd")
  [ "$(git -C memory rev-parse ":ddaanet")" = "$remote_sha" ]
  [ -n "$(git -C memory diff --cached --name-only -- MEMORY.md)" ]
}

@test "a fast-forwarded tier survives the next SessionStart's unconditional pin" {
  # The window the staged-pair discipline exists for, on the one path that still
  # reaches it: the root store held unapproved work before the take, so the pair
  # was staged rather than committed, and the tier pass re-pins every tier
  # unconditionally and by design.
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory
  commit_memory_state
  gitlink=$(git -C memory rev-parse HEAD:ddaanet)
  remote_sha=$(push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo')
  printf 'unapproved\n' > memory/pending-fact.md

  bash "$CMD"
  # The fixture must give the pin somewhere destructive to go: the tier is off
  # the commit memory records, and memory has not committed the move.
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$remote_sha" ]
  [ "$remote_sha" != "$gitlink" ]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$gitlink" ]

  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]

  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$remote_sha" ]
  # The adopted line and the fact it routes to are still in agreement — the
  # revert took the carrier back while leaving the composed root index in place,
  # which is worse than losing both.
  grep -qF -- '- [upstream](ddaanet/upstream.md) — published by another repo' memory/MEMORY.md
  grep -qF -- '- [upstream](upstream.md) — published by another repo' memory/ddaanet/MEMORY.md
}

@test "landing a merge-prepared merge advances local live but publishes nothing" {
  # The continuation ends after the local fast-forward and says so.
  wire_memory_remote
  (
    cd memory || exit 1
    git checkout -q live
    printf 'local\n' > LOCAL.md
    git add -A
    git commit -q -m "local, unpublished"
    git checkout -q --detach live
  )
  push_memory_fact
  remote_before=$(git --git-dir="$MEMORY_REMOTE" rev-parse live)
  run --separate-stderr bash "$CMD"
  [ "$status" -eq 1 ]

  run --separate-stderr run_stub_synth memory
  [ "$status" -eq 0 ]
  [[ "$stderr" == *"gitlore: merged without publishing. Run /gitlore:push to publish."* ]]
  # The merge landed locally: HEAD is the merge commit and live followed it.
  [ "$(git -C memory rev-parse HEAD)" = "$(git -C memory rev-parse live)" ]
  [ -f memory/LOCAL.md ]
  [ -f memory/REMOTE.md ]
  # And the remote is exactly where it was.
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$remote_before" ]
}

@test "a tier fast-forward publishes nothing of this repo's" {
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory
  commit_memory_state
  mem_remote_before=$(git --git-dir="$MEMORY_REMOTE" rev-parse live)
  push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo' >/dev/null
  tier_remote_before=$(git --git-dir="$TMP_REPO/.bare-ddaanet.git" rev-parse live)

  run bash "$CMD"
  [ "$status" -eq 0 ]
  [ "$(git --git-dir="$MEMORY_REMOTE" rev-parse live)" = "$mem_remote_before" ]
  [ "$(git --git-dir="$TMP_REPO/.bare-ddaanet.git" rev-parse live)" = "$tier_remote_before" ]
}

@test "adopts a TIER's local 'live' that ran ahead of the commit the memory store records" {
  # The other half of the stranded-ref pair, and the one a checkout cannot fix:
  # `live` holds approved tier commits, HEAD sits at the pin, and moving HEAD
  # onto `live` alone takes the tier off the commit the store records (D43), so
  # the next composition refuses. Adoption is the only resolution that leaves
  # both the pin and the root index describing what the carrier holds.
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  git -C memory/ddaanet fetch -q origin live:live
  git -C memory/ddaanet checkout -q --detach live
  gitlore_compose memory
  commit_memory_state
  pin=$(git -C memory rev-parse ":ddaanet")
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$pin" ]

  strand_live_ahead_of_pin ddaanet
  live_sha=$(git -C memory/ddaanet rev-parse live)
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$pin" ]
  [ "$live_sha" != "$pin" ]

  run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  # HEAD adopted what `live` held...
  [ "$(git -C memory/ddaanet rev-parse HEAD)" = "$live_sha" ]
  # ...the memory store records where the tier now sits...
  [ "$(git -C memory rev-parse ":ddaanet")" = "$live_sha" ]
  # ...and the carrier's line reached the always-loaded root index.
  grep -q 'ddaanet/local.md' memory/MEMORY.md
  # Which is composition's own test: the pin and the checkout name one commit.
  run gitlore_compose memory
  [ "$status" -eq 0 ]
  # Recorded, not merely staged (D49): an explicit take leaves a clean store, and
  # a staged pair is the degraded path a dirty root falls back to.
  [ "$(git -C memory rev-parse "HEAD:ddaanet")" = "$live_sha" ]
  [ -z "$(git -C memory status --porcelain)" ]
  # Taking still publishes nothing.
  [ "$(git --git-dir="$TMP_REPO/.bare-ddaanet.git" rev-parse live)" != "$live_sha" ]
}

@test "a tier ahead of its pin is staged when root's take is refused for uncommitted changes" {
  # The commit's pin guard refuses a tier ahead of its pin naming the take, and
  # the take refuses a dirty root whose remote moved naming the commit. The take
  # still records the tier on its way out: the gitlink and the recomposed root
  # index are staged (D43) for the commit the refusal asks for. Fails under a
  # take whose root refusal returns before the end compose, leaving `:ddaanet`
  # at the pin and the pending check still refusing the tier.
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory
  commit_memory_state
  pin=$(git -C memory rev-parse HEAD:ddaanet)
  move_tier_off_pin ddaanet
  tier_sha=$(git -C memory/ddaanet rev-parse HEAD)
  printf 'unapproved\n' > memory/pending-fact.md
  # Memory's HEAD is already past the `live` wire_memory_remote published, so the
  # remote fact makes root diverged; the dirt refusal comes before that reading.
  push_memory_fact

  run --separate-stderr bash "$CMD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"memory has uncommitted changes, so its remote was left untouched"* ]]
  [[ "$output" == *"staged rather than committed"* ]]
  [ "$(git -C memory rev-parse ":ddaanet")" = "$tier_sha" ]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$pin" ]
  git -C memory diff --cached --name-only | grep -Fqx -- MEMORY.md
  grep -qF -- '- [upstream](ddaanet/upstream.md) — arrived in another repo' memory/MEMORY.md
  [ -f memory/pending-fact.md ]
  # The pin guard reads the index, so the commit the refusal asks for goes through.
  run gitlore_compose_pending memory
  [[ "$output" != *"ahead of the commit the memory store records"* ]]
}

@test "a tier ahead of its pin is recorded when memory's remote cannot be fetched" {
  # Offline: memory's fetch fails and its take is refused, but the tier taken
  # before it is still recorded — root is clean, so in a bookkeeping commit.
  # Fails under a take whose failed fetch returns before the end compose,
  # leaving `HEAD:ddaanet` at the pin.
  wire_memory_remote
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  gitlore_compose memory
  commit_memory_state
  pin=$(git -C memory rev-parse HEAD:ddaanet)
  move_tier_off_pin ddaanet
  tier_sha=$(git -C memory/ddaanet rev-parse HEAD)
  rm -rf "$MEMORY_REMOTE"

  run --separate-stderr bash "$CMD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"could not fetch memory from its remote"* ]]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" = "$tier_sha" ]
  [ "$(git -C memory rev-parse HEAD:ddaanet)" != "$pin" ]
  [ -z "$(git -C memory status --porcelain)" ]
  git -C memory show HEAD:MEMORY.md | grep -qF -- 'ddaanet/upstream.md'
  run gitlore_compose_pending memory
  [ "$status" -eq 0 ]
}

@test "a taken tier is recorded when a later tier's remote cannot be fetched" {
  # Tiers are taken in order; aaa moves and bbb's fetch fails. The take still
  # ends with the compose, so aaa is recorded in a bookkeeping commit and the
  # pin guard lets the next memory commit through, while bbb's refusal fails
  # the run. Fails under a take that stops at bbb before the end compose,
  # leaving `HEAD:aaa` at the pin and every commit refused naming a take that
  # refuses again at bbb.
  wire_memory_remote
  make_tier_in_memory aaa
  make_tier_in_memory bbb
  set_tier_manifest aaa bbb
  gitlore_compose memory
  commit_memory_state
  pin=$(git -C memory rev-parse HEAD:aaa)
  remote_sha=$(push_tier_fact aaa '- [upstream](upstream.md) — published by another repo')
  rm -rf "$TMP_REPO/.bare-bbb.git"

  run --separate-stderr bash "$CMD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"could not fetch tier 'bbb' from its remote"* ]]
  [ "$(git -C memory/aaa rev-parse HEAD)" = "$remote_sha" ]
  [ "$(git -C memory rev-parse HEAD:aaa)" = "$remote_sha" ]
  [ "$(git -C memory rev-parse HEAD:aaa)" != "$pin" ]
  grep -qF -- '- [upstream](aaa/upstream.md) — published by another repo' memory/MEMORY.md
  [ -z "$(git -C memory status --porcelain)" ]
  run gitlore_compose_pending memory
  [ "$status" -eq 0 ]
}

@test "a taken tier is staged, not committed, when a later tier's remote is down and root's incoming commit records a commit nobody holds" {
  # aaa moves, bbb's remote is gone, and memory's remote holds a commit that
  # records bbb at a commit no repository holds, so root's take is refused as an
  # unresolvable gitlink. Root is clean and behind origin/live: the compose runs
  # staging only, never committing, so aaa is recorded for the pin guard without
  # manufacturing a divergence against the commit root is behind. Fails under a
  # take that returns at the refusal, leaving `:aaa` at the pin and every memory
  # commit refused by the pin guard, and under a commit, which forks root from
  # origin/live.
  wire_memory_remote
  make_tier_in_memory aaa
  make_tier_in_memory bbb
  set_tier_manifest aaa bbb
  gitlore_compose memory
  commit_memory_state
  git -C memory push -q . HEAD:refs/heads/live
  git -C memory push -q origin live
  head_before=$(git -C memory rev-parse HEAD)
  pin=$(git -C memory rev-parse HEAD:aaa)
  remote_sha=$(push_tier_fact aaa '- [upstream](upstream.md) — published by another repo')
  lost=$(unpublished_tier_commit bbb)
  memory_remote_records bbb "$lost" '- [lost](bbb/lost.md) — held by one checkout only' >/dev/null
  rm -rf "$TMP_REPO/.bare-bbb.git"

  run --separate-stderr bash "$CMD"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"could not fetch tier 'bbb' from its remote"* ]]
  [[ "$stderr" == *"memory records ${lost:0:12} for tier 'bbb'"* ]]
  [ "$(git -C memory/aaa rev-parse HEAD)" = "$remote_sha" ]
  # Staged: the index records the moved tier, HEAD and root's `live` stay put.
  [ "$(git -C memory rev-parse :aaa)" = "$remote_sha" ]
  [ "$(git -C memory rev-parse :aaa)" != "$pin" ]
  [ "$(git -C memory rev-parse HEAD)" = "$head_before" ]
  [ "$(git -C memory rev-parse live)" = "$head_before" ]
  git -C memory merge-base --is-ancestor HEAD origin/live
  run gitlore_compose_pending memory
  [ "$status" -eq 0 ]
}
