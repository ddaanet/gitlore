#!/usr/bin/env bats
# scripts/add-tier.sh — the url a tier is recorded under in the memory store's
# tracked `.gitmodules`, and the private-tier-under-public-parent warning.
# The tier's own remote keeps the url it was given, so pushes stay on ssh; the
# `.gitmodules` entry is the https form, so an anonymous recursive clone needs
# no GitHub SSH key.
# Each @test is its own subshell; per-test exports are consumed within that same
# test, so SC2030/SC2031 are false positives here.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2030,SC2031,SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/add-tier
load helpers/gh-mock

# The suite's own setup, with a private HOME: the tests route github.com urls to
# local bare repos through a global `insteadOf`.
setup() {
  setup_tmp_repo
  isolate_home
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  export GIT_CONFIG_COUNT=1
  export GIT_CONFIG_KEY_0=protocol.file.allow
  export GIT_CONFIG_VALUE_0=always
  install_gh_mock
  export GH_MOCK_STDOUT_API_USER="alice"
}

# Route git operations addressed to $1 (a url literal) to the bare repo $2.
# What git stores in config stays the literal.
route_to_bare() {
  git config --global "url.$2.insteadOf" "$1"
}

@test "add-tier: mounting by an ssh GitHub url records https in .gitmodules and keeps ssh on the tier" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  route_to_bare "git@github.com:acme/ddaanet-memory.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=git@github.com:acme/ddaanet-memory.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  [ "$(git config --file memory/.gitmodules --get submodule.ddaanet.url)" = "https://github.com/acme/ddaanet-memory.git" ]
  [ "$(git -C memory/ddaanet config --get remote.origin.url)" = "git@github.com:acme/ddaanet-memory.git" ]
  # Staged, not just edited: `submodule add` staged the ssh form first, and the
  # rewrite has to reach the index the memory commit is built from.
  [ "$(git -C memory show :.gitmodules | git config --file - --get submodule.ddaanet.url)" = "https://github.com/acme/ddaanet-memory.git" ]
  git -C memory diff --quiet -- .gitmodules
}

@test "add-tier: mounting by an https url leaves it as given" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  route_to_bare "https://github.com/acme/ddaanet-memory.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=https://github.com/acme/ddaanet-memory.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(git config --file memory/.gitmodules --get submodule.ddaanet.url)" = "https://github.com/acme/ddaanet-memory.git" ]
  [ "$(git -C memory/ddaanet config --get remote.origin.url)" = "https://github.com/acme/ddaanet-memory.git" ]
}

# Mount the url $1, which a global insteadOf routes to a live tier remote, so
# only the refusal stands between it and a mount, and check that add-tier
# refused it before git took it: a non-zero exit, one message showing the url
# as $2 and naming both remedies, the secret $3 nowhere in the output, and
# nothing mounted, staged, cloned or committed.
assert_mount_refused() {
  local url="$1" shown="$2" secret="$3" memory_before bare
  make_parent_with_memory
  memory_before=$(git -C memory rev-parse HEAD)
  bare=$(make_tier_remote ddaanet)
  route_to_bare "$url" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=$url"

  run --separate-stderr bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"carries userinfo that can hold a secret, so nothing was mounted. Give gitlore '$shown'"* ]] || false
  [[ "$stderr" == *"gh auth setup-git"* ]] || false
  [[ "$stderr" == *"ssh key"* ]] || false
  [[ "$output$stderr" != *"$secret"* ]] || false

  [ ! -e memory/ddaanet ]
  [ ! -e memory/.gitmodules ]
  [ ! -e "$(git -C memory rev-parse --git-common-dir)/modules/ddaanet" ]
  [ -z "$(git -C memory status --porcelain --untracked-files=all)" ]
  [ "$(git -C memory rev-parse HEAD)" = "$memory_before" ]
}

@test "add-tier: refuses an https url carrying a user and a token" {
  assert_mount_refused "https://alice:s3cret@github.com/acme/ddaanet-memory.git" \
    "https://github.com/acme/ddaanet-memory.git" s3cret
}

@test "add-tier: refuses an https url carrying a bare token" {
  assert_mount_refused "https://ghp_s3cret@github.com/acme/ddaanet-memory.git" \
    "https://github.com/acme/ddaanet-memory.git" ghp_s3cret
}

@test "add-tier: refuses an ssh:// url carrying a password" {
  assert_mount_refused "ssh://alice:s3cret@git.example.org/acme/ddaanet-memory.git" \
    "ssh://alice@git.example.org/acme/ddaanet-memory.git" s3cret
}

@test "add-tier: refuses an scp-form url carrying a password" {
  assert_mount_refused "alice:s3cret@git.example.org:acme/ddaanet-memory.git" \
    "alice@git.example.org:acme/ddaanet-memory.git" s3cret
}

# A login that is not plain goes with the password: the url offered names no
# account rather than a wrong one.
@test "add-tier: refuses an ssh:// url whose non-plain login sits beside a password, showing no login" {
  assert_mount_refused "ssh://al%69ce:s3cret@git.example.org/acme/ddaanet-memory.git" \
    "ssh://git.example.org/acme/ddaanet-memory.git" s3cret
}

# git decodes a percent-encoded `ssh://` userinfo to `alice:s3cret` and hands
# the scp form's to ssh as written: only a plain login is accepted, so neither
# passes.
@test "add-tier: refuses an ssh:// url carrying a percent-encoded password, upper-case hex" {
  assert_mount_refused "ssh://alice%3As3cret@git.example.org/acme/ddaanet-memory.git" \
    "ssh://git.example.org/acme/ddaanet-memory.git" s3cret
}

@test "add-tier: refuses an ssh:// url carrying a percent-encoded password, lower-case hex" {
  assert_mount_refused "ssh://alice%3as3cret@git.example.org/acme/ddaanet-memory.git" \
    "ssh://git.example.org/acme/ddaanet-memory.git" s3cret
}

@test "add-tier: refuses an scp-form url carrying a percent-encoded password, upper-case hex" {
  assert_mount_refused "alice%3As3cret@git.example.org:acme/ddaanet-memory.git" \
    "git.example.org:acme/ddaanet-memory.git" s3cret
}

@test "add-tier: refuses an scp-form url carrying a percent-encoded password, lower-case hex" {
  assert_mount_refused "alice%3as3cret@git.example.org:acme/ddaanet-memory.git" \
    "git.example.org:acme/ddaanet-memory.git" s3cret
}

# A helper transport is refused by check_url too, which shows the url as given:
# the credential refusal comes first, so the secret never reaches that message.
@test "add-tier: refuses a helper-transport url carrying a credential without showing it" {
  assert_mount_refused "ext::https://alice:s3cret@git.example.org/acme/ddaanet-memory.git" \
    "ext::https://git.example.org/acme/ddaanet-memory.git" s3cret
}

@test "add-tier: mounting by an ssh:// url with a login alone is accepted" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  route_to_bare "ssh://alice@git.example.org/acme/ddaanet-memory.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=ssh://alice@git.example.org/acme/ddaanet-memory.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(git -C memory/ddaanet config --get remote.origin.url)" = "ssh://alice@git.example.org/acme/ddaanet-memory.git" ]
}

@test "add-tier: mounting by an ssh:// url with a login and an IPv6 host is accepted" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  route_to_bare "ssh://alice@[::1]:22/r.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=ssh://alice@[::1]:22/r.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(git -C memory/ddaanet config --get remote.origin.url)" = "ssh://alice@[::1]:22/r.git" ]
}

@test "add-tier: create refuses a url carrying a token before anything is pushed" {
  make_parent_with_memory
  memory_before=$(git -C memory rev-parse HEAD)
  bare="$TMP_REPO/.new-tier.git"
  git init -q -b main --bare "$bare"
  route_to_bare "https://alice:s3cret@github.com/alice/orgwide-memory.git" "$bare"
  write_intent "mode=create" "name=orgwide" "description=org facts" \
    "url=https://alice:s3cret@github.com/alice/orgwide-memory.git"

  run --separate-stderr bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"carries userinfo that can hold a secret, so no tier was created and nothing was mounted. Give gitlore 'https://github.com/alice/orgwide-memory.git'"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
  [ -z "$(git -C "$bare" for-each-ref)" ]
  [ ! -e memory/orgwide ]
  [ "$(git -C memory rev-parse HEAD)" = "$memory_before" ]
}

@test "add-tier: mounting by a non-GitHub ssh url leaves it as given" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  route_to_bare "git@git.example.org:acme/ddaanet-memory.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=git@git.example.org:acme/ddaanet-memory.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(git config --file memory/.gitmodules --get submodule.ddaanet.url)" = "git@git.example.org:acme/ddaanet-memory.git" ]
}

@test "add-tier: a tier created through gh is recorded as https and kept ssh on the tier" {
  make_parent_with_memory
  git remote add origin "https://github.com/acme/project.git"
  export GH_MOCK_REMOTE_URL="git@github.com:alice/orgwide-memory.git"
  bare="$TMP_REPO/.new-tier.git"
  git init -q -b main --bare "$bare"
  route_to_bare "$GH_MOCK_REMOTE_URL" "$bare"
  write_intent "mode=create" "name=orgwide" "description=org facts"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]

  [ "$(git config --file memory/.gitmodules --get submodule.orgwide.url)" = "https://github.com/alice/orgwide-memory.git" ]
  [ "$(git -C memory/orgwide config --get remote.origin.url)" = "git@github.com:alice/orgwide-memory.git" ]
  git -C "$bare" show-ref --verify --quiet refs/heads/live
}

@test "add-tier: warns once when a tier created --private is mounted under a public parent" {
  make_parent_with_memory
  git remote add origin "https://github.com/acme/project.git"
  export GH_MOCK_VISIBILITY_MAP='acme/project=PUBLIC'
  export GH_MOCK_REMOTE_URL="git@github.com:alice/orgwide-memory.git"
  bare="$TMP_REPO/.new-tier.git"
  git init -q -b main --bare "$bare"
  route_to_bare "$GH_MOCK_REMOTE_URL" "$bare"
  write_intent "mode=create" "name=orgwide" "description=org facts"

  run --separate-stderr bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$stderr" | grep -c 'is private but this repository is public')" -eq 1 ]
  [[ "$stderr" == *"git@github.com:alice/orgwide-memory.git"* ]]
}

@test "add-tier: a created tier under a private parent gets no warning" {
  make_parent_with_memory
  git remote add origin "https://github.com/acme/project.git"
  export GH_MOCK_VISIBILITY_MAP='acme/project=PRIVATE'
  export GH_MOCK_REMOTE_URL="git@github.com:alice/orgwide-memory.git"
  bare="$TMP_REPO/.new-tier.git"
  git init -q -b main --bare "$bare"
  route_to_bare "$GH_MOCK_REMOTE_URL" "$bare"
  write_intent "mode=create" "name=orgwide" "description=org facts"

  run --separate-stderr bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"is private but this repository is public"* ]]
}

@test "add-tier: mounting a private tier by url under a public parent warns" {
  make_parent_with_memory
  git remote add origin "https://github.com/acme/project.git"
  export GH_MOCK_VISIBILITY_MAP=$'acme/project=PUBLIC\nacme/ddaanet-memory=PRIVATE'
  bare=$(make_tier_remote ddaanet)
  route_to_bare "git@github.com:acme/ddaanet-memory.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=git@github.com:acme/ddaanet-memory.git"

  run --separate-stderr bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$stderr" | grep -c 'is private but this repository is public')" -eq 1 ]
}

@test "add-tier: mounting a public tier by url under a public parent stays silent" {
  make_parent_with_memory
  git remote add origin "https://github.com/acme/project.git"
  export GH_MOCK_VISIBILITY_MAP=$'acme/project=PUBLIC\nacme/ddaanet-memory=PUBLIC'
  bare=$(make_tier_remote ddaanet)
  route_to_bare "git@github.com:acme/ddaanet-memory.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=git@github.com:acme/ddaanet-memory.git"

  run --separate-stderr bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"is private but this repository is public"* ]]
}

@test "add-tier: a tier whose visibility cannot be read stays silent under a public parent" {
  make_parent_with_memory
  git remote add origin "https://github.com/acme/project.git"
  export GH_MOCK_VISIBILITY_MAP='acme/project=PUBLIC'
  bare=$(make_tier_remote ddaanet)
  route_to_bare "git@github.com:acme/ddaanet-memory.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=git@github.com:acme/ddaanet-memory.git"

  run --separate-stderr bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [[ "$stderr" != *"is private but this repository is public"* ]]
}
