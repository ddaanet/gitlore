#!/usr/bin/env bats
# Each @test is its own subshell; the per-test `export GITLORE_GIT_RETRY_SCHEDULE`
# is consumed by the `run` on the next line within that same test. shellcheck's
# "modified in a subshell / might be lost" is a false positive here.
# shellcheck disable=SC2030,SC2031

load helpers/setup
load helpers/fixtures

setup()    { setup_tmp_repo; }
teardown() { teardown_tmp_repo; }

@test "gitlore_memory_path returns empty when no .gitmodules" {
  run gitlore_memory_path
  [ "$status" -ne 0 ]
}

@test "gitlore_memory_path reads from .gitmodules using gitlore-memory submodule name" {
  cat > .gitmodules <<'EOF'
[submodule "gitlore-memory"]
  path = memory
  url = ./bare.git
EOF
  run gitlore_memory_path
  [ "$status" -eq 0 ]
  [ "$output" = "memory" ]
}

@test "gitlore_memory_path supports custom subpath" {
  cat > .gitmodules <<'EOF'
[submodule "gitlore-memory"]
  path = .claude/memory
  url = ./bare.git
EOF
  run gitlore_memory_path
  [ "$status" -eq 0 ]
  [ "$output" = ".claude/memory" ]
}

@test "gitlore_has_submodule returns 1 when missing" {
  run gitlore_has_submodule
  [ "$status" -eq 1 ]
}

@test "gitlore_has_submodule returns 0 when present" {
  cat > .gitmodules <<'EOF'
[submodule "gitlore-memory"]
  path = memory
  url = ./bare.git
EOF
  run gitlore_has_submodule
  [ "$status" -eq 0 ]
}

@test "no message file path or freshness judgement exists: the summary has no file" {
  run bash -c 'source "$1/scripts/lib/util.sh"; declare -F gitlore_commit_msg_file gitlore_commit_msg_freshness' _ "$PLUGIN_ROOT"
  [ "$status" -ne 0 ]
  [ -z "$output" ]
}

@test "gitlore_probe_writable succeeds on a writable dir" {
  run gitlore_probe_writable "$TMP_REPO"
  [ "$status" -eq 0 ]
}

@test "gitlore_probe_writable fails on a read-only dir" {
  local ro="$TMP_REPO/ro"
  mkdir -p "$ro"
  chmod 555 "$ro"
  run gitlore_probe_writable "$ro"
  chmod 755 "$ro"   # restore so teardown can rm -rf
  [ "$status" -ne 0 ]
}

@test "gitlore_memory_remote_name from https origin" {
  git remote add origin "https://github.com/acme/project.git"
  run gitlore_memory_remote_name
  [ "$status" -eq 0 ]
  [ "$output" = "project-memory" ]
}

@test "gitlore_memory_remote_name from scp-style origin" {
  git remote add origin "git@github.com:acme/project.git"
  run gitlore_memory_remote_name
  [ "$output" = "project-memory" ]
}

@test "gitlore_memory_remote_name from origin without .git suffix" {
  git remote add origin "https://github.com/acme/project"
  run gitlore_memory_remote_name
  [ "$output" = "project-memory" ]
}

@test "gitlore_memory_remote_name falls back to repo basename when no origin" {
  # setup_tmp_repo created the repo with no origin; the dir basename is the temp name.
  run gitlore_memory_remote_name
  [ "$status" -eq 0 ]
  [ "$output" = "$(basename "$TMP_REPO")-memory" ]
}

@test "gitlore_github_https_url turns GitHub ssh forms into the https .git form" {
  [ "$(gitlore_github_https_url "git@github.com:acme/project.git")" = "https://github.com/acme/project.git" ]
  [ "$(gitlore_github_https_url "git@github.com:acme/project")" = "https://github.com/acme/project.git" ]
  [ "$(gitlore_github_https_url "ssh://git@github.com/acme/project.git")" = "https://github.com/acme/project.git" ]
  [ "$(gitlore_github_https_url "ssh://git@github.com/acme/project")" = "https://github.com/acme/project.git" ]
  [ "$(gitlore_github_https_url "git@github.com:acme/project.git/")" = "https://github.com/acme/project.git" ]
  [ "$(gitlore_github_https_url "git@github.com:acme/my.repo-memory.git")" = "https://github.com/acme/my.repo-memory.git" ]
}

@test "gitlore_url_for_display drops a credential and keeps a plain ssh login" {
  [ "$(gitlore_url_for_display "https://user:tok3n@github.com/acme/tier.git")" = "https://github.com/acme/tier.git" ]
  [ "$(gitlore_url_for_display "https://ghp_tok3n@github.com/acme/tier.git")" = "https://github.com/acme/tier.git" ]
  [ "$(gitlore_url_for_display "https://user@host")" = "https://host" ]
  # The userinfo up to its first literal `:` is kept alone when it is a plain
  # login; otherwise the userinfo goes whole, percent-encoded or not.
  [ "$(gitlore_url_for_display "ssh://user:tok3n@github.com/acme/tier.git")" = "ssh://user@github.com/acme/tier.git" ]
  [ "$(gitlore_url_for_display "ssh://us%65r:tok3n@github.com/acme/tier.git")" = "ssh://github.com/acme/tier.git" ]
  [ "$(gitlore_url_for_display "us%65r:pw@h:r")" = "h:r" ]
  [ "$(gitlore_url_for_display "ssh://user%3Atok3n@github.com/acme/tier.git")" = "ssh://github.com/acme/tier.git" ]
  [ "$(gitlore_url_for_display "user%3atok3n@host:acme/tier.git")" = "host:acme/tier.git" ]
  [ "$(gitlore_url_for_display "ssh://@host/x")" = "ssh://host/x" ]
  [ "$(gitlore_url_for_display "ssh://git@github.com/acme/tier.git")" = "ssh://git@github.com/acme/tier.git" ]
  [ "$(gitlore_url_for_display "ssh://user@[::1]:2222/x")" = "ssh://user@[::1]:2222/x" ]
  [ "$(gitlore_url_for_display "git@github.com:acme/tier.git")" = "git@github.com:acme/tier.git" ]
  [ "$(gitlore_url_for_display "user:tok3n@host:acme/tier.git")" = "user@host:acme/tier.git" ]
  [ "$(gitlore_url_for_display "my.user_name-2@host:acme/tier.git")" = "my.user_name-2@host:acme/tier.git" ]
  # An scp url whose userinfo is not a plain login has its host after the
  # last `@`, so no part of a password holding `@` is printed; a plain login
  # keeps a path holding `@`.
  [ "$(gitlore_url_for_display "alice:s3c@ret@host:r")" = "alice@host:r" ]
  [ "$(gitlore_url_for_display "al%69ce:s3c@ret@host:r")" = "host:r" ]
  [ "$(gitlore_url_for_display "git@host:path@v2")" = "git@host:path@v2" ]
  [ "$(gitlore_url_for_display "https://host/p?x=a@b")" = "https://host/p?x=a@b" ]
  [ "$(gitlore_url_for_display "host:path@x")" = "host:path@x" ]
  [ "$(gitlore_url_for_display "/tmp/a@b/tier.git")" = "/tmp/a@b/tier.git" ]
  [ "$(gitlore_url_for_display "https://u:p@h/a b/c")" = "https://h/a b/c" ]
}

@test "gitlore_url_has_credential accepts a plain ssh login and refuses any other userinfo" {
  run gitlore_url_has_credential "git@github.com:o/r.git"
  [ "$status" -eq 1 ]
  run gitlore_url_has_credential "ssh://alice@[::1]:22/r.git"
  [ "$status" -eq 1 ]
  run gitlore_url_has_credential "alice@[::1]:r.git"
  [ "$status" -eq 1 ]
  run gitlore_url_has_credential "ssh://alice%3As3cret@git.example.org/acme/t.git"
  [ "$status" -eq 0 ]
  run gitlore_url_has_credential "alice%3as3cret@git.example.org:acme/t.git"
  [ "$status" -eq 0 ]
}

@test "gitlore_same_repo_url compares the https form of each url with its userinfo removed" {
  gitlore_same_repo_url "ssh://git@github.com/acme/tier.git" "https://github.com/acme/tier.git"
  gitlore_same_repo_url "git@github.com:acme/tier.git" "https://github.com/acme/tier"
  gitlore_same_repo_url "https://user:tok3n@github.com/acme/tier.git" "https://github.com/acme/tier.git"
  gitlore_same_repo_url "ssh://alice@host/acme/tier.git" "ssh://bob@host/acme/tier.git"
  if gitlore_same_repo_url "https://github.com/acme/tier.git" "https://github.com/acme/other.git"; then return 1; fi
}

@test "gitlore_github_https_url leaves every other url as given" {
  local u
  for u in "https://github.com/acme/project.git" "https://github.com/acme/project" \
           "git@git.example.org:acme/project.git" "ssh://git@git.example.org/acme/project.git" \
           "git://github.com/acme/project.git" "/srv/git/project.git" "./project.git" \
           "git@github.com:project.git" "git@github.com:a/b/c.git" "git@github.com:acme/with space.git" \
           "git@github.com:" ""; do
    [ "$(gitlore_github_https_url "$u")" = "$u" ]
  done
}

@test "gitlore_push_credentials_hint prints both fixes, the SSH one runnable as printed" {
  git init -q "my memory"
  git -C "my memory" remote add origin https://github.com/acme/team-memory.git
  run gitlore_push_credentials_hint "my memory"
  [ "$status" -eq 0 ]
  [[ "$output" == *"gh auth setup-git"* ]]
  [[ "$output" != *"gh auth status"* ]]
  [[ "$output" != *"<owner>"* ]]
  fix=${output#*put the clone back on SSH: }
  [ "$fix" != "$output" ]
  # Owner and repo come from the store's own origin; the path is absolute, so
  # the command works from anywhere.
  (cd / && eval "$fix")
  [ "$(git -C "my memory" config --get remote.origin.url)" = "git@github.com:acme/team-memory.git" ]
}

@test "gitlore_push_credentials_hint offers no SSH command it cannot fill in" {
  git init -q store
  git -C store remote add origin https://example.com/acme/team-memory.git
  run gitlore_push_credentials_hint store
  [ "$status" -eq 0 ]
  [[ "$output" == *"gh auth setup-git"* ]]
  [[ "$output" != *"set-url"* ]]
}

@test "gitlore_parent_visibility defaults to private with no origin" {
  run gitlore_parent_visibility
  [ "$status" -eq 0 ]
  [ "$output" = "private" ]
}

# Claude Code keys the directory on the root with every UTF-16 code unit outside
# [A-Za-z0-9] written as one `-`: a 2-byte or 3-byte character is one unit, a
# 4-byte one (above U+FFFF) two. The encoding does not follow the locale.
@test "gitlore_cc_memory_dir writes one dash per UTF-16 code unit, not per byte" {
  export HOME=/h
  two=$(printf '\303\251')           # U+00E9, 2 bytes
  three=$(printf '\342\202\254')     # U+20AC, 3 bytes
  four=$(printf '\360\237\230\200') # U+1F600, 4 bytes
  [ "$(gitlore_cc_memory_dir "/home/jos${two}/p")" = "/h/.claude/projects/-home-jos--p/memory" ]
  [ "$(gitlore_cc_memory_dir "/a${three}b")" = "/h/.claude/projects/-a-b/memory" ]
  [ "$(gitlore_cc_memory_dir "/a${four}b")" = "/h/.claude/projects/-a--b/memory" ]
  [ "$(gitlore_cc_memory_dir "/a b.c_d")" = "/h/.claude/projects/-a-b-c-d/memory" ]
}

@test "gitlore_cc_memory_dir encodes alike under a UTF-8 and the C locale" {
  export HOME=/h
  path=$(printf '/a\303\251\360\237\230\200\342\202\254b')
  for loc in C C.UTF-8 en_US.UTF-8; do
    [ "$(LC_ALL=$loc gitlore_cc_memory_dir "$path")" = "/h/.claude/projects/-a----b/memory" ]
  done
}

@test "gitlore_is_migration_stub true for a dir holding only the migration breadcrumb" {
  local dir="$TMP_REPO/cc-mem"
  mkdir -p "$dir"
  gitlore_mark_migrated "$dir"
  run gitlore_is_migration_stub "$dir"
  [ "$status" -eq 0 ]
}

@test "gitlore_is_migration_stub false for a dir holding real memory" {
  local dir="$TMP_REPO/cc-mem"
  mkdir -p "$dir"
  printf 'User is a senior engineer.\n' > "$dir/MEMORY.md"
  run gitlore_is_migration_stub "$dir"
  [ "$status" -ne 0 ]
}

@test "gitlore_is_migration_stub false for a dir with no MEMORY.md" {
  local dir="$TMP_REPO/cc-mem"
  mkdir -p "$dir"
  run gitlore_is_migration_stub "$dir"
  [ "$status" -ne 0 ]
}

# --- D13: gitlore_git lock-contention retry wrapper -------------------------

# Install a fake `git` on PATH that fails its first ($1) invocations writing
# the stderr line ($2), then succeeds printing "ok". Counts calls in
# $TMP_REPO/git-calls. Echoes the bin dir to prepend to PATH.
_fake_git() {
  local fail_until="$1" stderr_line="$2"
  local bin="$TMP_REPO/fakebin"
  mkdir -p "$bin"
  printf '0\n' > "$TMP_REPO/git-calls"
  cat > "$bin/git" <<EOF
#!/usr/bin/env bash
n=\$(cat "$TMP_REPO/git-calls")
n=\$((n + 1)); printf '%s\n' "\$n" > "$TMP_REPO/git-calls"
if [ "\$n" -le "$fail_until" ]; then
  printf '%s\n' "$stderr_line" >&2
  exit 128
fi
printf 'ok\n'
exit 0
EOF
  chmod +x "$bin/git"
  printf '%s\n' "$bin"
}

@test "gitlore_git_is_lock_error matches the documented lock signatures" {
  gitlore_git_is_lock_error "fatal: Unable to create '/r/.git/index.lock': File exists."
  gitlore_git_is_lock_error "error: cannot lock ref 'refs/heads/live': unable to..."
  gitlore_git_is_lock_error "fatal: Unable to create '/r/.git/refs/heads/x.lock': File exists"
  gitlore_git_is_lock_error "Another git process seems to be running in this repository"
}

@test "gitlore_git_is_lock_error does NOT match an unrelated error" {
  run gitlore_git_is_lock_error "fatal: not a git repository"
  [ "$status" -ne 0 ]
}

@test "gitlore_git retries on index.lock contention then succeeds" {
  local bin; bin="$(_fake_git 2 "fatal: Unable to create '/r/.git/index.lock': File exists.")"
  export GITLORE_GIT_RETRY_SCHEDULE="0 0 0 0 0 0 0"
  PATH="$bin:$PATH" run gitlore_git commit -m x
  [ "$status" -eq 0 ]
  [[ "$output" == *ok* ]]
  [ "$(cat "$TMP_REPO/git-calls")" = "3" ]   # 2 failures + 1 success
}

@test "gitlore_git fails fast on a non-lock error (no retry)" {
  local bin; bin="$(_fake_git 99 "fatal: not a git repository")"
  export GITLORE_GIT_RETRY_SCHEDULE="0 0 0 0 0 0 0"
  PATH="$bin:$PATH" run gitlore_git commit -m x
  [ "$status" -eq 128 ]
  [ "$(cat "$TMP_REPO/git-calls")" = "1" ]   # called exactly once
}

@test "gitlore_git surfaces the final stderr and exit code after exhausting retries" {
  local bin; bin="$(_fake_git 99 "fatal: Unable to create '/r/.git/index.lock': File exists.")"
  export GITLORE_GIT_RETRY_SCHEDULE="0 0 0"   # 3 retries
  PATH="$bin:$PATH" run gitlore_git commit -m x
  [ "$status" -eq 128 ]
  [[ "$output" == *index.lock* ]]
  [ "$(cat "$TMP_REPO/git-calls")" = "4" ]    # 1 initial + 3 retries
}

@test "gitlore_store_mid_merge reads a state file, a MERGE_HEAD, or neither" {
  git commit -q --allow-empty -m base
  run ! gitlore_store_mid_merge "$TMP_REPO"
  # Either half alone is enough: a preparation interrupted before it recorded
  # its state leaves the second, and one whose MERGE_HEAD was lost the first.
  : > "$(gitlore_merge_state_file "$TMP_REPO")"
  run gitlore_store_mid_merge "$TMP_REPO"
  [ "$status" -eq 0 ]
  rm -f "$(gitlore_merge_state_file "$TMP_REPO")"
  git rev-parse HEAD > "$(git rev-parse --git-path MERGE_HEAD)"
  run gitlore_store_mid_merge "$TMP_REPO"
  [ "$status" -eq 0 ]
}

# The store's .gitmodules comes from a shared remote; a tier path that leaves
# the store is not listed, so no caller runs git outside it.
@test "gitlore_tier_paths omits an empty, absolute or parent-escaping path" {
  mkdir memory
  local i=0 p
  for p in '..' '../x' '../..' 'a/../../x' 'a/..' '/abs/path' ''; do
    i=$((i + 1))
    git config --file memory/.gitmodules "submodule.bad$i.path" "$p"
  done
  git config --file memory/.gitmodules "submodule.ok.path" "ok"
  run gitlore_tier_paths memory
  [ "$status" -eq 0 ]
  [ "$output" = "ok" ]
}

# The output is one path per line: a path holding a newline would reach a
# caller as several paths, none of them checked.
@test "gitlore_tier_paths omits a path holding a newline" {
  mkdir memory
  git config --file memory/.gitmodules "submodule.nl.path" $'safe\n..'
  git config --file memory/.gitmodules "submodule.ok.path" "ok"
  run gitlore_tier_paths memory
  [ "$status" -eq 0 ]
  [ "$output" = "ok" ]
}

@test "gitlore_tier_paths lists a spaced, nested or dotted-name path" {
  mkdir memory
  git config --file memory/.gitmodules "submodule.org tier.path" "org tier"
  git config --file memory/.gitmodules "submodule.nest.path" "a/b"
  git config --file memory/.gitmodules "submodule.d1.path" "a..b"
  git config --file memory/.gitmodules "submodule.d2.path" "..a"
  run gitlore_tier_paths memory
  [ "$status" -eq 0 ]
  [ "$output" = $'org tier\na/b\na..b\n..a' ]
}
