#!/usr/bin/env bats
# A store's own `remote.origin.url` may carry the credential it was mounted
# with. When a fetch or a push of that store fails, /gitlore:merge and
# /gitlore:push relay git's words, and what they print reaches the agent that
# drafts the next memory commit summary: the credential must not be in it.
#
# git anonymizes an http(s) url with a password in its own messages, but not
# one whose userinfo is a bare token: asked for the password it lacks, git
# names `https://TOKEN@host`, the url without its path. A `git://` url's
# authority is echoed whole by git's host lookup, and an `ssh://` url's goes
# out through ssh's destination (helpers/ssh-stub.bash, which states its bound).
#
# Each @test is its own subshell; per-test exports are consumed within that same
# test, so SC2030/SC2031 are false positives here.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2030,SC2031,SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/ssh-stub

MERGE="$PLUGIN_ROOT/scripts/merge-memory.sh"
PUSH="$PLUGIN_ROOT/scripts/push-memory.sh"
# Nothing listens on port 9, and git cannot resolve an authority holding a
# password as a host name: either way the transport fails.
GIT_URL="git://alice:s3cret@127.0.0.1:9/acme/m.git"

setup() {
  setup_tmp_repo
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  # The agent's channel, which is the one that drafts summaries.
  export CLAUDECODE=1
  MEMORY_REMOTE="$TMP_REPO/.memory-remote.git"
  export MEMORY_REMOTE
  install_ssh_stub
  git init -q --bare "$MEMORY_REMOTE"
  make_parent_with_memory
  mount_tier_at_live aa
  git -C memory remote remove origin || true
  git -C memory remote add origin "$MEMORY_REMOTE"
  git -C memory push -q origin live
  git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
}
teardown() {
  if [ -n "${server_pid:-}" ]; then kill "$server_pid" || true; fi
  teardown_tmp_repo
}

# Start an http server on a free local port that answers every request with a
# Basic-auth 401, and set server_port. git, with prompts disabled and no
# credential helper, then fails asking for the password a bare-token url lacks.
start_401_server() {
  local portfile="$BATS_TEST_TMPDIR/port" _
  python3 -I -c '
import http.server
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(401)
        self.send_header("WWW-Authenticate", "Basic realm=\"x\"")
        self.send_header("Content-Length", "0")
        self.end_headers()
    do_POST = do_GET
    def log_message(self, *args):
        pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
print(s.server_port, flush=True)
s.serve_forever()
' > "$portfile" 3>&- &
  server_pid=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -s "$portfile" ] && break
    sleep 0.2
  done
  server_port=$(cat "$portfile")
  [ -n "$server_port" ]
  export GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=1
  export GIT_CONFIG_KEY_0=credential.helper GIT_CONFIG_VALUE_0=""
}

@test "merge: a tier fetch failing over git:// is relayed without the url's password" {
  git -C memory/aa remote set-url origin "$GIT_URL"

  run --separate-stderr bash "$MERGE"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"could not fetch tier 'aa' from its remote. git said:"* ]] || false
  [[ "$stderr" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "merge: a tier fetch refused over ssh is relayed with the login and without the password" {
  git -C memory/aa remote set-url origin "$(ssh_url "$TMP_REPO/.bare-aa.git")"
  export SSH_STUB_REFUSE="git-upload-pack"

  run --separate-stderr bash "$MERGE"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"could not fetch tier 'aa' from its remote. git said:"* ]] || false
  [[ "$stderr" == *"alice@example.invalid: Permission denied"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "merge: a recorded tier commit the tier's git:// remote cannot supply is refused without the url's password" {
  # Memory's remote records, for aa, a commit nothing published. The take
  # fast-forwards root onto it only after one fetch of it from aa's remote.
  work="$BATS_TEST_TMPDIR/other"
  git clone -q "$MEMORY_REMOTE" "$work"
  git -C "$work" checkout -q -B live origin/live
  orphan=$(git -C memory/aa commit-tree -m unpublished "$(git -C memory/aa rev-parse 'HEAD^{tree}')")
  git -C "$work" update-index --cacheinfo "160000,$orphan,aa"
  git -C "$work" -c user.email=t@example.com -c user.name=T commit -qm "record aa"
  git -C "$work" push -q origin live
  # aa's checkout loses the commit, so only its remote could supply it.
  git -C memory/aa reflog expire --expire=now --all
  git -C memory/aa gc -q --prune=now
  run ! git -C memory/aa cat-file -e "$orphan^{commit}"
  git -C memory/aa remote set-url origin "$GIT_URL"
  # The refusal carries git's words to the user only.
  unset CLAUDECODE

  run --separate-stderr bash "$MERGE"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"memory records ${orphan:0:12} for tier 'aa', and neither the tier nor its remote git://127.0.0.1:9/acme/m.git"* ]] || false
  [[ "$stderr" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "push: a tier push failing over git:// is relayed without the url's password" {
  printf 'x\n' > memory/aa/plain.md
  git -C memory/aa add plain.md
  git -C memory/aa -c user.email=t@example.com -c user.name=T commit -qm plain
  git -C memory/aa branch -f live HEAD
  git -C memory/aa remote set-url origin "$GIT_URL"

  run --separate-stderr bash "$PUSH"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"pushing tier 'aa' failed, and not because of divergence. git said:"* ]] || false
  [[ "$stderr" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "push: a tier push refused over ssh is relayed with the login and without the password" {
  git -C memory/aa remote set-url origin "$(ssh_url "$TMP_REPO/.bare-aa.git")"
  export SSH_STUB_REFUSE="git-receive-pack"

  run --separate-stderr bash "$PUSH"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"pushing tier 'aa' failed, and not because of divergence. git said:"* ]] || false
  [[ "$stderr" == *"alice@example.invalid: Permission denied"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "push: memory's push refused over ssh by a reachable remote is relayed without the password" {
  git -C memory remote set-url origin "$(ssh_url "$MEMORY_REMOTE")"
  export SSH_STUB_REFUSE="git-receive-pack"

  run --separate-stderr bash "$PUSH"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"pushing memory to its remote failed, and not because of divergence. git said:"* ]] || false
  [[ "$stderr" == *"alice@example.invalid: Permission denied"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "push: memory's fetch before its push, failing over git://, prints no password" {
  git -C memory remote set-url origin "$GIT_URL"

  run --separate-stderr bash "$PUSH"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$stderr" == *"memory remote unreachable"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "merge: a tier fetch refused for a bare-token https url's missing password is relayed without the token" {
  start_401_server
  git -C memory/aa remote set-url origin "http://s3cret@127.0.0.1:$server_port/acme/m.git"

  run --separate-stderr bash "$MERGE"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"could not fetch tier 'aa' from its remote. git said:"* ]] || false
  [[ "$stderr" == *"could not read Password for 'http://127.0.0.1:$server_port'"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "push: a tier push refused for a bare-token https url's missing password is relayed without the token" {
  start_401_server
  git -C memory/aa remote set-url origin "http://s3cret@127.0.0.1:$server_port/acme/m.git"

  run --separate-stderr bash "$PUSH"
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"pushing tier 'aa' failed, and not because of divergence. git said:"* ]] || false
  [[ "$stderr" == *"could not read Password for 'http://127.0.0.1:$server_port'"* ]] || false
  [[ "$output$stderr" != *s3cret* ]] || false
}

@test "merge: a percent-encoded password, which git quotes decoded, is cut from git's words too" {
  git -C memory/aa remote set-url origin "git://alice:s%40cret@127.0.0.1:9/acme/m.git"

  run --separate-stderr bash "$MERGE"
  [ "$status" -ne 0 ]
  [[ "$stderr" == *"could not fetch tier 'aa' from its remote. git said:"* ]] || false
  [[ "$stderr" == *"unable to look up 127.0.0.1:9"* ]] || false
  [[ "$output$stderr" != *"s@cret"* ]] || false
  [[ "$output$stderr" != *"s%40cret"* ]] || false
}
