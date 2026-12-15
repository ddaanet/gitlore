#!/usr/bin/env bats
# scripts/add-tier.sh — mount (or create then mount) a memory tier. D17 3-iii.
# Intent parsing (stdin), validation, and url transport bounds.
# Each @test is its own subshell; per-test exports are consumed within that same
# test, so SC2030/SC2031 are false positives here.
# shellcheck disable=SC2030,SC2031
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/add-tier

# --- intent parsing --------------------------------------------------------

@test "add-tier: a description containing '=' and spaces survives parsing" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare" \
    "description=facts where a=b holds, spaces and all"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
}

@test "add-tier: an unknown intent key is an error, not a silent drop" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare" "descripton=typo"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown intent key"* ]]
  [ ! -e memory/ddaanet ]
}

@test "add-tier: a line that is not key=value is an error naming its number" {
  make_parent_with_memory
  write_intent "mode=mount" "just some prose"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"line 2"* ]]
}

@test "add-tier: blank lines and comments are ignored" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "# what this tier is for" "" "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [ -e memory/ddaanet/.git ]
}

@test "add-tier: an empty intent on stdin fails naming the heredoc form, without touching the store" {
  make_parent_with_memory
  before=$(git -C memory rev-parse HEAD)

  run bash "$ADD_TIER" </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"<<'"* ]]
  [ "$(git -C memory rev-parse HEAD)" = "$before" ]
  [ -z "$(git -C memory status --porcelain)" ]
}

# A terminal on stdin means the caller forgot the heredoc; a read would hang the
# call waiting for typed input. The script runs under a pty so `[ -t 0 ]` holds.
@test "add-tier: a terminal on stdin fails naming the heredoc form instead of waiting" {
  make_parent_with_memory
  before=$(git -C memory rev-parse HEAD)

  # A deadline inside the driver (no `timeout` on macOS): a script that reads
  # the terminal instead of refusing it is killed and fails the test, rather
  # than hanging the gate.
  run python3 -I -c '
import os, pty, select, sys, time
pid, fd = pty.fork()
if pid == 0:
    os.execvp("bash", ["bash", sys.argv[1]])
deadline = time.time() + float(sys.argv[2])
out = b""
while True:
    left = deadline - time.time()
    if left <= 0 or not select.select([fd], [], [], left)[0]:
        os.kill(pid, 9)
        os.waitpid(pid, 0)
        sys.stdout.write("TIMEOUT: script waited on the terminal\n")
        sys.exit(124)
    try:
        chunk = os.read(fd, 4096)
    except OSError:
        break
    if not chunk:
        break
    out += chunk
_, st = os.waitpid(pid, 0)
sys.stdout.buffer.write(out)
sys.exit(os.WEXITSTATUS(st))
' "$ADD_TIER" 10
  [ "$status" -ne 124 ]
  [ "$status" -ne 0 ]
  [[ "$output" == *"<<'"* ]]
  [ "$(git -C memory rev-parse HEAD)" = "$before" ]
}

# --- validation ------------------------------------------------------------

@test "add-tier: an unknown mode is refused" {
  make_parent_with_memory
  write_intent "mode=borrow" "name=ddaanet" "url=x"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown mode"* ]]
}

@test "add-tier: mount without a url is refused" {
  make_parent_with_memory
  write_intent "mode=mount" "name=ddaanet"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"url="* ]]
}

@test "add-tier: create without a description is refused" {
  make_parent_with_memory
  write_intent "mode=create" "name=ddaanet" "url=x"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"description="* ]]
}

@test "add-tier: a name containing a slash is refused" {
  make_parent_with_memory
  write_intent "mode=mount" "name=org/ddaanet" "url=x"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"slash"* ]]
}

@test "add-tier: a name containing whitespace is refused (the manifest could never list it)" {
  make_parent_with_memory
  write_intent "mode=mount" "name=two words" "url=x"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"whitespace"* ]]
  [ ! -e "memory/two words" ]
}

@test "add-tier: re-mounting an already-mounted tier is refused" {
  make_parent_with_memory
  make_tier_in_memory ddaanet
  write_intent "mode=mount" "name=ddaanet" "url=$TMP_REPO/.bare-ddaanet.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"already"* ]]
}

@test "add-tier: a name whose directory already exists is refused" {
  make_parent_with_memory
  mkdir memory/ddaanet
  write_intent "mode=mount" "name=ddaanet" "url=x"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"already exists"* ]]
}

# --- url transport bounds -------------------------------------------------
#
# git's own protocol.ext.allow already defaults to `never` (2.47.3 refuses with
# "transport 'ext' not allowed"), so these pin the guard that makes the bound
# hold regardless of the user's git config — the hook runs outside the agent's
# sandbox, with network.

@test "add-tier: an ext:: transport-helper url is refused before git is reached" {
  make_parent_with_memory
  write_intent "mode=mount" "name=ddaanet" "url=ext::sh -c 'touch $TMP_REPO/PWNED'"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"transport helper"* ]]
  [ ! -e "$TMP_REPO/PWNED" ]
  [ ! -e memory/ddaanet ]
}

@test "add-tier: an unknown url scheme is refused" {
  make_parent_with_memory
  write_intent "mode=mount" "name=ddaanet" "url=ftp://example.com/repo.git"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"scheme"* ]]
}

@test "add-tier: a url starting with '-' is refused (git would read it as an option)" {
  make_parent_with_memory
  write_intent "mode=mount" "name=ddaanet" "url=--upload-pack=touch"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"option"* ]]
}

@test "add-tier: create refuses a transport-helper url before pushing to it" {
  make_parent_with_memory
  write_intent "mode=create" "name=orgwide" "url=ext::sh -c 'touch $TMP_REPO/PWNED'" \
    "description=org facts"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"transport helper"* ]]
  [ ! -e "$TMP_REPO/PWNED" ]
}

@test "add-tier: the ordinary remote spellings are accepted" {
  make_parent_with_memory
  # Reaching git is enough — these must fail on the network/path, not the
  # guard. A closed local port refuses instantly; a DNS-based unreachable
  # host (example.invalid) can stall for 10+ seconds per scheme behind a
  # proxying sandbox, which made this loop the suite's slowest single test.
  for u in "https://127.0.0.1:1/x.git" "ssh://git@127.0.0.1:1/x.git" \
           "git@127.0.0.1:x.git" "git://127.0.0.1:1/x.git"; do
    write_intent "mode=mount" "name=t" "url=$u"
    run bash "$ADD_TIER" < "$INTENT"
    [ "$status" -ne 0 ]                       # connection refused, of course
    [[ "$output" == *"could not clone"* ]]   # …but it got past the guard
  done
}

@test "add-tier: a bad url fails with git's own message and mounts nothing" {
  make_parent_with_memory
  write_intent "mode=mount" "name=ddaanet" "url=$TMP_REPO/.no-such-remote.git"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"could not clone"* ]]
  [ ! -e memory/ddaanet ]
  run git config --file memory/.gitmodules --get submodule.ddaanet.path
  [ "$status" -ne 0 ]
}

@test "add-tier: refuses when the repo has no memory submodule" {
  # Bare repo from setup_tmp_repo, no memory.
  write_intent "mode=mount" "name=x" "url=y"
  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"memory submodule"* ]]
}

# --- a store mid-merge -----------------------------------------------------

# Leave the git store $1 holding a merge nobody prepared: MERGE_HEAD set, no
# gitlore merge state file.
hand_run_merge() {
  local store="$1"
  git -C "$store" -c user.email=t@t -c user.name=t checkout -q -b side
  echo a > "$store/side.md"
  git -C "$store" add side.md
  git -C "$store" -c user.email=t@t -c user.name=t commit -q -m side
  git -C "$store" checkout -q -
  echo b > "$store/ours.md"
  git -C "$store" add ours.md
  git -C "$store" -c user.email=t@t -c user.name=t commit -q -m ours
  git -C "$store" -c user.email=t@t -c user.name=t merge -q --no-commit --no-ff side
  git -C "$store" rev-parse -q --verify MERGE_HEAD >/dev/null
}

@test "add-tier: a merge gitlore prepared is refused naming /gitlore:resolve" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"
  # A prepared merge is a state file in the store's gitdir; its content is not read here.
  printf '{}\n' > "$(git -C memory rev-parse --git-path gitlore-merge-state)"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"nothing was mounted"* ]]
  [[ "$output" == *"/gitlore:resolve"* ]]
  [[ "$output" != *"merge --abort"* ]]
  [ ! -e memory/ddaanet ]
}

@test "add-tier: a hand-run merge is refused with look-then-abort wording, not /gitlore:resolve" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"
  hand_run_merge memory

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"nothing was mounted"* ]]
  [[ "$output" == *"did not prepare"* ]]
  [[ "$output" == *"git -C \"memory\" status --short"* ]]
  [[ "$output" == *"git -C \"memory\" merge --abort"* ]]
  [[ "$output" == *"only if the user confirms"* ]]
  [[ "$output" != *"/gitlore:resolve"* ]]
  [ ! -e memory/ddaanet ]
  git -C memory rev-parse -q --verify MERGE_HEAD >/dev/null   # left untouched
}

@test "add-tier: a hand-run merge in a mounted tier names that tier's store" {
  make_parent_with_memory
  make_tier_in_memory ddaanet
  bare=$(make_tier_remote other)
  write_intent "mode=mount" "name=other" "url=$bare"
  hand_run_merge memory/ddaanet

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"git -C \"memory/ddaanet\" merge --abort"* ]]
  [[ "$output" != *"/gitlore:resolve"* ]]
  [ ! -e memory/other ]
}

# --- a problem in the new tier's own index ---------------------------------

# The tier's carrier is read from its remote's live before the first write: a
# problem in it leaves root exactly as it was and no clone behind.
assert_nothing_written_for_tier() {
  [ ! -e memory/ddaanet ]
  [ -z "$(git -C memory status --porcelain --untracked-files=all)" ]
  run git config --file memory/.gitmodules --get submodule.ddaanet.path
  [ "$status" -ne 0 ]
  [ ! -e memory/.gitlore-tiers ]
}

@test "add-tier: a duplicate line in the new tier's carrier refuses the mount before any write" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  push_tier_fact ddaanet "- [dup](dup.md) — twice" >/dev/null
  push_tier_fact ddaanet "- [dup](dup.md) — twice" >/dev/null
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"memory/ddaanet/MEMORY.md"* ]]
  [[ "$output" == *"duplicate pointer path dup.md"* ]]
  [[ "$output" == *"nothing was mounted"* ]]
  assert_nothing_written_for_tier
}

@test "add-tier: a conflict marker in the new tier's carrier refuses the mount before any write" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet)
  push_tier_fact ddaanet "<<<<<<< ours" >/dev/null
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"holds a conflict marker"* ]]
  assert_nothing_written_for_tier
}

@test "add-tier: a remote with no live branch is not refused by the carrier check" {
  make_parent_with_memory
  bare=$(make_tier_remote ddaanet nolive)
  write_intent "mode=mount" "name=ddaanet" "url=$bare"

  run bash "$ADD_TIER" < "$INTENT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"no 'live' branch"* ]]
  [ -e memory/ddaanet/.git ]
}
