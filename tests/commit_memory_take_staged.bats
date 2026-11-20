#!/usr/bin/env bats
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0
load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/stub-synth
load helpers/merge-memory
load helpers/take-order

# A take on a dirty memory root whose HEAD is on `live` stages the moved tier
# gitlink and the recomposed root index for the next approved memory commit
# (take-and-compose.md, step 4's first outcome). The tier is clean, so the
# summary the commit skill drafts has no section for it and no paragraph for
# root's MEMORY.md: the approved text names root's own fact only.

@test "a take staged on a dirty root on live is not recorded under a summary that never names it" {
  skip "P-b: design fork open (TODO.md); remove once the rule is chosen"
  take_base_store ddaanet
  pin=$(git -C memory rev-parse HEAD:ddaanet)
  remote_sha=$(push_tier_fact ddaanet '- [upstream](upstream.md) — published by another repo')
  dirty_root
  run --separate-stderr bash "$CMD"
  [ "$status" -eq 0 ]
  [[ "$output" == *"staged rather than committed"* ]]
  [ "$(git -C memory rev-parse :ddaanet)" = "$remote_sha" ]
  summary=$(printf '== memory ==\n\nmemory: record dirty\n\n**New dirty:** an uncommitted root fact.')
  run commit_with "$summary"
  # The commit whose message is the approved text records only what it names:
  # it leaves the gitlink at the pin (the composed line travels with it), or
  # its message names the tier.
  approved=$(git -C memory log -1 --format=%H --grep='^memory: record dirty$')
  [ -n "$approved" ]
  if [ "$(git -C memory rev-parse "$approved:ddaanet")" != "$pin" ]; then
    git -C memory log -1 --format=%B "$approved" | grep -qF ddaanet
  fi
}
