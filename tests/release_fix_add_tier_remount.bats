#!/usr/bin/env bats
# scripts/add-tier.sh — two outcomes of cloning the tier before `submodule add`
# adopts it. A tier whose old git directory survives under the memory store's
# `modules/<name>` is refused before anything is written, as `submodule add`
# refused it when it made the clone itself. A relative url is cloned from where
# `submodule add` resolves it (the memory store's default remote, or its own
# directory when it has none), while `.gitmodules` keeps the relative form.
# Each @test is its own subshell; per-test exports are consumed within that same
# test, so SC2030/SC2031 are false positives here.
# shellcheck disable=SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/add-tier

# Mount ddaanet through the script, then remove it the way a person would:
# `git rm` the submodule, drop its manifest line, commit. Its git directory
# stays under the memory store's modules/.
mount_then_remove_tier() {
  local bare
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  git -C memory rm -q -r ddaanet
  rm -rf memory/ddaanet
  if [ -f memory/.gitlore-tiers ]; then
    grep -vx ddaanet memory/.gitlore-tiers > "$BATS_TEST_TMPDIR/tiers" || true
    cp "$BATS_TEST_TMPDIR/tiers" memory/.gitlore-tiers
    git -C memory add -- .gitlore-tiers
  fi
  git -C memory commit -q -m "drop ddaanet"
}

@test "add-tier: re-mounting a tier whose old git directory survives is refused with nothing written" {
  mount_then_remove_tier
  stale=$(git -C memory rev-parse --path-format=absolute --git-path modules/ddaanet)
  [ -d "$stale" ]
  before_head=$(git -C memory rev-parse HEAD)
  before_status=$(git -C memory status --porcelain --untracked-files=all)

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  # The refusal names the directory in the way.
  [[ "$output" == *"$stale"* ]] || false
  [ ! -e memory/ddaanet ]
  [ "$(git -C memory rev-parse HEAD)" = "$before_head" ]
  [ "$(git -C memory status --porcelain --untracked-files=all)" = "$before_status" ]
  run git config -f memory/.gitmodules --get submodule.ddaanet.url
  [ "$status" -eq 1 ]
  [ -d "$stale" ]
}

@test "add-tier: a registered tier whose worktree was deleted is refused as mounted, not as a stale git directory" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  rm -rf memory/ddaanet
  stale=$(git -C memory rev-parse --path-format=absolute --git-path modules/ddaanet)
  [ -d "$stale" ]

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"'ddaanet' is already a mounted tier."* ]] || false
  [[ "$output" != *"was mounted here before"* ]] || false
  [ -d "$stale" ]
}

@test "add-tier: once the stale git directory is removed, the same tier mounts again" {
  mount_then_remove_tier
  stale=$(git -C memory rev-parse --path-format=absolute --git-path modules/ddaanet)
  rm -rf "$stale"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ -e memory/ddaanet/.git ]
}

@test "add-tier: a ../ url is cloned relative to the memory store's remote, spaced path" {
  make_parent_with_memory
  remotes="$BATS_TEST_TMPDIR/remotes with space"
  mkdir -p "$remotes"
  git clone -q --bare memory "$remotes/memory.git"
  git -C memory config remote.origin.url "$remotes/memory.git"
  bare=$(make_tier_remote ddaanet)
  mv "$bare" "$remotes/org tier.git"
  write_intent "mode=mount" "name=ddaanet" "url=../org tier.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(git -C memory/ddaanet config remote.origin.url)" = "$remotes/org tier.git" ]
  [ "$(git -C memory config submodule.ddaanet.url)" = "$remotes/org tier.git" ]
  [ "$(git config -f memory/.gitmodules submodule.ddaanet.url)" = "../org tier.git" ]
}

@test "add-tier: a ../ url resolves against the memory store's own directory when it has no remote" {
  make_parent_with_memory
  git -C memory config --unset-all remote.origin.url || true
  bare=$(make_tier_remote ddaanet)
  mv "$bare" "$TMP_REPO/org.git"
  write_intent "mode=mount" "name=ddaanet" "url=../org.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(git -C memory/ddaanet config remote.origin.url)" = "$TMP_REPO/org.git" ]
  [ "$(git config -f memory/.gitmodules submodule.ddaanet.url)" = "../org.git" ]
}

# --------------------------------------------------- resolver parity with git
# git itself is the oracle: `submodule add` of a relative url onto an existing
# repository clones nothing and records the url it resolved in the
# superproject's config. Each case builds a fresh superproject (spaced path),
# applies its setup there, and compares that record with the resolver's output.

# Args: $1 = setup commands run in the superproject, $2 = relative url.
assert_resolves_like_git() {
  local sup="$BATS_TEST_TMPDIR/super project" want got want_rc=0 got_rc=0
  rm -rf "$sup"
  git init -q -b main "$sup"
  git -C "$sup" commit -q --allow-empty -m init
  git init -q "$sup/t"
  git -C "$sup/t" commit -q --allow-empty -m init
  (cd "$sup" && eval "$1")
  git -C "$sup" submodule add -q --name t -- "$2" t >/dev/null 2>&1 || want_rc=$?
  want=$(git -C "$sup" config submodule.t.url) || true
  got=$(gitlore_submodule_add_url "$sup" "$2" 2>/dev/null) || got_rc=$?
  if [ "$want_rc" -ne 0 ]; then
    [ "$got_rc" -ne 0 ] || { echo "git refused '$2' under [$1]; resolver gave [$got]" >&2; return 1; }
    return 0
  fi
  [ "$got_rc" -eq 0 ] || { echo "resolver refused '$2' under [$1]; git gave [$want]" >&2; return 1; }
  [ "$got" = "$want" ] || { echo "[$1] $2: git [$want], resolver [$got]" >&2; return 1; }
}

@test "gitlore_submodule_add_url: resolves every relative form exactly as git submodule add does" {
  # shellcheck source=scripts/lib/add-tier-url.sh
  source "$PLUGIN_ROOT/scripts/lib/add-tier-url.sh"
  assert_resolves_like_git 'git remote add origin https://h/org/mem.git' '../x.git'
  assert_resolves_like_git 'git remote add origin https://h/org/mem.git' './x.git'
  assert_resolves_like_git 'git remote add origin https://h/org/mem.git/' './x/'
  assert_resolves_like_git 'git remote add origin https://h/a/' '../../.././x'
  assert_resolves_like_git 'git remote add origin git@h:org/mem.git' '../x.git'
  assert_resolves_like_git 'git remote add origin git@h:mem.git' '../x.git'
  assert_resolves_like_git 'git remote add origin host:mem' '../../x'
  assert_resolves_like_git 'git remote add origin "/srv/git with space/mem.git"' '../org tier.git'
  assert_resolves_like_git 'git remote add origin /' '../x'
  assert_resolves_like_git 'git remote add origin mem' '../x'
  assert_resolves_like_git 'git remote add origin mem' '../../x'
  assert_resolves_like_git 'git remote add origin ../mem.git/' './x/'
  assert_resolves_like_git 'true' '../x.git'
  assert_resolves_like_git 'true' './x.git'
  # The default remote: the current branch's, else origin; detached is origin.
  assert_resolves_like_git 'git remote add up https://h/a/b' '../x'
  assert_resolves_like_git 'git remote add origin https://h/a/b; git remote add up https://h/c/d; git config branch.main.remote up' '../x'
  assert_resolves_like_git 'git remote add origin https://h/a/b; git remote add up https://h/c/d; git config branch.main.remote up; git checkout -q --detach' '../x'
}
