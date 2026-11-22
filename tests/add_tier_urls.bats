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
load helpers/ssh-stub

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

@test "add-tier: a token in the mounted url never reaches the tracked .gitmodules, a commit or the output" {
  make_parent_with_memory
  memory_before=$(git -C memory rev-parse HEAD)
  bare=$(make_tier_remote ddaanet)
  route_to_bare "https://alice:s3cret@github.com/acme/ddaanet-memory.git" "$bare"
  write_intent "mode=mount" "name=ddaanet" "url=https://alice:s3cret@github.com/acme/ddaanet-memory.git"

  run --separate-stderr bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  # What the script prints reaches the agent, which drafts the commit of a
  # mount left staged: the url is shown cut there too.
  [[ "$output" == *"mounted at memory/ddaanet (https://github.com/acme/ddaanet-memory.git)"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false

  [ "$(git config --file memory/.gitmodules --get submodule.ddaanet.url)" = "https://github.com/acme/ddaanet-memory.git" ]
  [ "$(git -C memory show :.gitmodules | git config --file - --get submodule.ddaanet.url)" = "https://github.com/acme/ddaanet-memory.git" ]
  run ! grep -F s3cret memory/.gitmodules
  # The mount committed in memory on this clean store: its message names the
  # url too, so every commit the mount made is searched, message and content.
  [ "$(git -C memory rev-parse HEAD)" != "$memory_before" ]
  memory_log=$(git -C memory log -p --format=%B "$memory_before..HEAD")
  [[ "$memory_log" == *"mount ddaanet tier from "* ]] || false
  run ! grep -F s3cret <<< "$memory_log"
}

@test "add-tier: a failed mount relays git's words with the url's token cut" {
  make_parent_with_memory
  # Nothing listens on port 9: the clone fails, and git's message quotes the
  # url as given.
  write_intent "mode=mount" "name=ddaanet" "url=https://alice:s3cret@127.0.0.1:9/acme/ddaanet-memory.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"submodule add failed for https://127.0.0.1:9/acme/ddaanet-memory.git"* ]] || false
  [[ "$output" == *"clone of 'https://127.0.0.1:9/acme/ddaanet-memory.git'"* ]] || false
  [[ "$output" != *s3cret* ]] || false
}

@test "add-tier: a failed git:// mount relays git's host lookup with the url's password cut" {
  make_parent_with_memory
  # git's host lookup quotes the url's authority alone, password included.
  write_intent "mode=mount" "name=ddaanet" "url=git://alice:s3cret@127.0.0.1:9/acme/ddaanet-memory.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"submodule add failed for git://127.0.0.1:9/acme/ddaanet-memory.git"* ]] || false
  [[ "$output" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$output" != *s3cret* ]] || false
}

@test "add-tier: a mount whose live fetch is refused over ssh relays git's words with the password cut" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  install_ssh_stub
  # The clone is served; the fetch of live after it is refused.
  export SSH_STUB_SERVE=1
  write_intent "mode=mount" "name=ddaanet" "url=$(ssh_url "$bare")"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$(sed -n 2p "$BATS_TEST_TMPDIR/ssh-stub-calls")" = "git-upload-pack '$bare'" ]
  [[ "$output" == *"could not fetch 'live' from the tier remote. git said: alice@example.invalid: Permission denied"* ]] || false
  [[ "$output" != *s3cret* ]] || false
}

@test "add-tier: a create whose seed push of main is refused over ssh relays git's words with the password cut" {
  make_parent_with_memory
  git init -q --bare "$TMP_REPO/.new-tier.git"
  install_ssh_stub
  export SSH_STUB_REFUSE="git-receive-pack"
  write_intent "mode=create" "name=orgwide" "url=$(ssh_url "$TMP_REPO/.new-tier.git")" \
    "description=org facts"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not push the seeded tier to ssh://alice@example.invalid$TMP_REPO/.new-tier.git. git said: alice@example.invalid: Permission denied"* ]] || false
  [[ "$output" != *s3cret* ]] || false
}

@test "add-tier: a create whose seed push of live is refused over ssh relays git's words with the password cut" {
  make_parent_with_memory
  git init -q --bare "$TMP_REPO/.new-tier.git"
  install_ssh_stub
  # main's push is served; live's after it is refused.
  export SSH_STUB_SERVE=1
  write_intent "mode=create" "name=orgwide" "url=$(ssh_url "$TMP_REPO/.new-tier.git")" \
    "description=org facts"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  git -C "$TMP_REPO/.new-tier.git" show-ref --verify --quiet refs/heads/main
  [[ "$output" == *"pushed main but not live to ssh://alice@example.invalid$TMP_REPO/.new-tier.git. git said: alice@example.invalid: Permission denied"* ]] || false
  [[ "$output" != *s3cret* ]] || false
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
