#!/usr/bin/env bats
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures

SHIM_SRC="$PLUGIN_ROOT/scripts/install/launcher-shim"

setup() {
  setup_tmp_repo
  # Clean baseline: the suite may be run from inside a gitlore-launched session
  # (GITLORE_LAUNCHED=1 in the ambient env), which would make the inject tests
  # see the anti-double-inject sentinel and pass through. The one test that
  # needs the sentinel sets it inline.
  unset GITLORE_LAUNCHED
  SHIMDIR="$TMP_REPO/.shimdir"; STUBDIR="$TMP_REPO/.stubdir"
  mkdir -p "$SHIMDIR" "$STUBDIR"
  cp "$SHIM_SRC" "$SHIMDIR/claude"; chmod 755 "$SHIMDIR/claude"
  # Recording stub: prints its args so we can assert what the shim forwarded.
  printf '#!/bin/sh\necho "REAL:$*"\n' > "$STUBDIR/claude"; chmod 755 "$STUBDIR/claude"
  export PATH="$SHIMDIR:$STUBDIR:$PATH"
}
teardown() { teardown_tmp_repo; }

@test "passthrough when not in a gitlore repo" {
  run "$SHIMDIR/claude" hello
  [ "$status" -eq 0 ]
  [ "$output" = "REAL:hello" ]
}

# The shim finds its own directory on PATH to look for the real claude after it,
# and a comparison that misses re-execs the shim forever. A `//` is how that arrives in
# practice: macOS `$TMPDIR` ends in `/`, so every path built from it carries
# one. The call is bounded because the regression is a hang — an unbounded
# `run` would take the suite down with it instead of failing here.
bounded() {
  local secs="$1" pid dog st
  shift
  "$@" &
  pid=$!
  # The kill is expected to find nothing on the happy path; that is the point.
  # Its output is closed off because the `sleep` outlives the kill below and
  # would hold `run`'s pipe, and bats' own fd 3, open for the whole delay.
  ( sleep "$secs"; kill -9 "$pid" 2>/dev/null ) >/dev/null 2>&1 3>&- &
  dog=$!
  wait "$pid"; st=$?
  kill "$dog" 2>/dev/null
  return "$st"
}

@test "finds the real claude however PATH spells the shim's own directory" {
  local spelling
  for spelling in "$SHIMDIR/" "${SHIMDIR%/*}//${SHIMDIR##*/}"; do
    PATH="$spelling:$STUBDIR:$PATH" run bounded 10 "$SHIMDIR/claude" hello
    [ "$status" -eq 0 ]
    [ "$output" = "REAL:hello" ]
  done
}

# Both placements on PATH is a supported setup. A copy that searched the entries
# before its own would find the other one, which would find it back, forever. The stub brackets each argument and adds a newline
# per call, so a second call or a split argument changes the output.

# assert_through_two_copies <expected stub output> <args>…: with two copies of
# the shim ahead of the stub, a launch through either one prints exactly that.
assert_through_two_copies() {
  local want="$1" second="$TMP_REPO/.second copy" dir out st
  shift
  mkdir -p "$second"
  cp "$SHIM_SRC" "$second/claude"; chmod 755 "$second/claude"
  printf '#!/bin/sh\nprintf "[%%s]" "$@"\necho\n' > "$STUBDIR/claude"
  for dir in "$SHIMDIR" "$second"; do
    st=0
    out=$(PATH="$SHIMDIR:$second:${PATH#"$SHIMDIR:"}" bounded 5 "$dir/claude" "$@" 2>&1) || st=$?
    [ "$st" -eq 0 ] || { echo "$dir: status $st, output [$out]"; return 1; }
    [ "$out" = "$want" ] || { echo "$dir: forwarded [$out]"; return 1; }
  done
}

@test "two copies on PATH reach the real claude outside a repo" {
  mkdir "$TMP_REPO/norepo"; cd "$TMP_REPO/norepo" || return 1
  GIT_CEILING_DIRECTORIES="$TMP_REPO" assert_through_two_copies "[hi][a b]" hi "a b"
}

@test "two copies on PATH reach the real claude on a session-free verb" {
  contain_repo memory
  assert_through_two_copies "[plugin][test][a b]" plugin test "a b"
}

@test "two copies on PATH reach the real claude on remote-control with the user's --settings" {
  contain_repo memory
  assert_through_two_copies "[rc][--settings][my file.json]" rc --settings "my file.json"
}

@test "two copies on PATH inject the redirect once" {
  contain_repo memory
  local want
  want=$(jq -nc --arg p "$CROOT/memory" '{autoMemoryDirectory:$p,env:{GITLORE_LAUNCHED:"1"}}')
  assert_through_two_copies "[--settings][$want][hi][a b]" hi "a b"
}

@test "passthrough when GITLORE_LAUNCHED already set (anti-double-inject)" {
  make_parent_with_memory
  mkdir -p .claude; printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  GITLORE_LAUNCHED=1 run "$SHIMDIR/claude" hi
  [ "$output" = "REAL:hi" ]
}

@test "passthrough when submodule present but gitlore disabled" {
  make_parent_with_memory
  mkdir -p .claude; printf '{"gitlore":{"enabled":false}}\n' > .claude/settings.json
  run "$SHIMDIR/claude" hi
  [ "$output" = "REAL:hi" ]
}

@test "injects --settings autoMemoryDirectory in an enabled gitlore repo" {
  make_parent_with_memory
  mkdir -p .claude; printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  run "$SHIMDIR/claude" hi
  [ "$status" -eq 0 ]
  [[ "$output" == *"--settings"* ]]
  [[ "$output" == *"autoMemoryDirectory"* ]]
  [[ "$output" == *"$TMP_REPO/memory"* ]]
  [[ "$output" == *"hi"* ]]
}

@test "exit 127 when no real claude is reachable" {
  # PATH = shim dir + a minimal toolbox (the utilities the shim needs) but no claude.
  tools="$TMP_REPO/.tools"; mkdir -p "$tools"
  for t in sh git jq dirname env; do ln -s "$(command -v "$t")" "$tools/$t"; done
  run -127 env -i HOME="$HOME" PATH="$SHIMDIR:$tools" "$SHIMDIR/claude"
  [ "$status" -eq 127 ]
}

# Nothing is left to search when the shim's entry is the last one, and an empty
# PATH makes the shell look in the launch directory, which a checkout controls.
@test "exit 127, never ./claude, when the shim's own entry is last on PATH" {
  printf '#!/bin/sh\necho "LOCAL:$*"\n' > claude; chmod 755 claude
  # The stub stays ahead of the machine's own PATH, so that a shim that gets
  # this wrong never launches the real Claude Code.
  PATH="${PATH#"$SHIMDIR:"}:$SHIMDIR" run -127 bounded 5 "$SHIMDIR/claude" hi
  [ "$output" = "gitlore: real claude not found" ]
}

# --- Memory-path containment -------------------------------------------------
# `.gitmodules` and `.claude/settings.json` are the checkout's to write, so the
# path the shim promotes to `autoMemoryDirectory` must stay inside the repo.
# Every case runs both placements as production reaches them, by the bare name
# `claude` on PATH: the per-repo copy emit-launcher.sh writes to
# `.gitlore/bin/claude` (direnv puts that directory first), and the copy
# global-shim.sh writes to `$GITLORE_HOME/bin/claude`. The repo root carries a
# space.

# contain_repo <mempath> [nogitlink]: an enabled gitlore repo whose `.gitmodules`
# names <mempath>, with a submodule gitlink staged at <mempath> as a fresh
# clone has one before `git submodule update --init` — unless `nogitlink`, or
# git itself refuses the path (`..`, absolute, `.git`). Nothing is checked out
# there, so each refusal case reaches the check it names rather than the gitlink
# one. Sets CROOT and leaves the cwd there.
contain_repo() {
  CROOT="$TMP_REPO/repo with space"
  mkdir -p "$CROOT/.claude"
  cd "$CROOT" || return 1
  git init -q -b main
  git config --file .gitmodules submodule.gitlore-memory.path "$1"
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  [ "${2:-}" = nogitlink ] && return 0
  # Refusal is the expected outcome for the paths git will not index, and its
  # message would only add noise to a failing test's output.
  git update-index --add --cacheinfo \
    "160000,1111111111111111111111111111111111111111,$1" 2>/dev/null || true
}

# run_both_placements <args>…: install both placements from the cwd, then run
# `claude <args>` through each, leaving OUT_/ERR_/ST_<placement> behind. The
# asserts read them through `eval`, which shellcheck cannot follow.
# shellcheck disable=SC2034
run_both_placements() {
  local base="${PATH#"$SHIMDIR:$STUBDIR:"}"
  CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" bash "$PLUGIN_ROOT/scripts/install/emit-launcher.sh"
  # The PATH instruction global-shim.sh prints is for a human and asserted in
  # tests/global_shim.bats.
  CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" GITLORE_HOME="$TMP_REPO/.gitlore-home" SHELL=/bin/sh \
    bash "$PLUGIN_ROOT/scripts/install/global-shim.sh" 2>/dev/null
  ST_repo=0 ST_global=0
  OUT_repo=$(PATH="$CROOT/.gitlore/bin:$STUBDIR:$base" claude "$@" 2>"$TMP_REPO/.err") \
    || ST_repo=$?
  ERR_repo=$(cat "$TMP_REPO/.err")
  OUT_global=$(PATH="$TMP_REPO/.gitlore-home/bin:$STUBDIR:$base" claude "$@" 2>"$TMP_REPO/.err") \
    || ST_global=$?
  ERR_global=$(cat "$TMP_REPO/.err")
}

# assert_refused <reason>: both placements launched the real claude with the
# original args and no --settings, and said why — <reason> — on one stderr line.
assert_refused() {
  local p out err st
  for p in repo global; do
    eval "out=\$OUT_$p err=\$ERR_$p st=\$ST_$p"
    [ "$st" -eq 0 ] || { echo "$p: status $st"; return 1; }
    [ "$out" = "REAL:hi" ] || { echo "$p: forwarded [$out]"; return 1; }
    [[ "$err" == "gitlore: "*"$1"*"memory redirect"* ]] || { echo "$p: stderr [$err]"; return 1; }
    [[ "$err" != *$'\n'* ]] || { echo "$p: stderr is not one line [$err]"; return 1; }
  done
}

# assert_injected <mempath>: both placements forwarded exactly the redirect to
# "$CROOT/<mempath>" ahead of the original args, and said nothing.
assert_injected() {
  local p out err want
  want=$(jq -nc --arg p "$CROOT/$1" '{autoMemoryDirectory:$p,env:{GITLORE_LAUNCHED:"1"}}')
  for p in repo global; do
    eval "out=\$OUT_$p err=\$ERR_$p"
    [ "$out" = "REAL:--settings $want hi" ] || { echo "$p: forwarded [$out]"; return 1; }
    [ -z "$err" ] || { echo "$p: stderr [$err]"; return 1; }
  done
}

@test "refuses a memory path that climbs out with a leading .." {
  contain_repo ../x
  run_both_placements hi
  assert_refused "has a '..' component"
}

@test "refuses a memory path whose .. components climb past the root" {
  contain_repo a/../..
  run_both_placements hi
  assert_refused "has a '..' component"
}

@test "refuses an absolute memory path" {
  contain_repo /etc/gitlore-memory
  run_both_placements hi
  assert_refused "is absolute"
}

@test "refuses the repo root as the memory path" {
  contain_repo .
  run_both_placements hi
  assert_refused "has a '.' component"
}

# Claude Code auto-allows writes under autoMemoryDirectory, so a memory
# directory of `.claude` would let a session rewrite its own hooks unprompted.
@test "refuses a repo control directory as the memory path" {
  contain_repo .claude
  run_both_placements hi
  assert_refused "names a control directory"
}

# Compared case-insensitively: on macOS `.GIT` is `.git`.
@test "refuses a control directory spelled in another case" {
  contain_repo .GIT/x
  run_both_placements hi
  assert_refused "names a control directory"
}

@test "refuses a memory path the index holds no submodule gitlink for" {
  contain_repo memory nogitlink
  mkdir "$CROOT/memory"
  run_both_placements hi
  assert_refused "is not a submodule gitlink"
}

# The path reaches the user's terminal in the refusal line, so one carrying an
# escape sequence is refused without being printed.
@test "refuses a memory path with a control character and does not echo it" {
  contain_repo "$(printf 'mem\033]0;pwned\007ory')"
  run_both_placements hi
  assert_refused "contains a control character"
  [[ "$ERR_repo$ERR_global" != *$'\033'* ]]
}

@test "refuses a memory directory that is a symlink out of the repo" {
  contain_repo memory
  mkdir "$TMP_REPO/outside"
  ln -s "$TMP_REPO/outside" "$CROOT/memory"
  run_both_placements hi
  assert_refused "resolves outside the repo"
}

# Before the submodule is initialised the directory does not exist, so the
# check falls to its nearest existing ancestor: a symlinked parent would have
# Claude Code create the memory directory outside the repo.
@test "refuses a missing memory directory below a parent symlinked out of the repo" {
  contain_repo a/memory
  mkdir "$TMP_REPO/outside"
  ln -s "$TMP_REPO/outside" "$CROOT/a"
  run_both_placements hi
  assert_refused "resolves outside the repo"
}

@test "refuses a memory path that is a dangling symlink" {
  contain_repo memory
  ln -s "$TMP_REPO/not-yet" "$CROOT/memory"
  run_both_placements hi
  assert_refused "crosses a symlink that names no directory"
}

# `.claude/memory` is the documented alternative layout (docs/design.md,
# Memory Submodule); every other `.claude/<dir>` is something Claude Code loads.
@test "injects the .claude/memory layout before the submodule is initialised" {
  contain_repo .claude/memory
  run_both_placements hi
  assert_injected .claude/memory
}

@test "injects the .claude/memory layout once its directory exists" {
  contain_repo .claude/memory
  mkdir "$CROOT/.claude/memory"
  run_both_placements hi
  assert_injected .claude/memory
}

@test "refuses a .claude directory other than .claude/memory" {
  contain_repo .claude/skills
  run_both_placements hi
  assert_refused "names a control directory"
}

# A parent merge where both sides moved the memory gitlink leaves it unmerged,
# one index entry per stage — exactly when the user launches claude to resolve
# the merge.
@test "injects while the memory gitlink is unmerged after a parent merge conflict" {
  contain_repo memory
  git add .gitmodules
  git -c user.name=t -c user.email=t@t commit -q -m base
  git checkout -q -b side
  git update-index --cacheinfo "160000,2222222222222222222222222222222222222222,memory"
  git -c user.name=t -c user.email=t@t commit -q -m side
  git checkout -q main
  git update-index --cacheinfo "160000,3333333333333333333333333333333333333333,memory"
  git -c user.name=t -c user.email=t@t commit -q -m main
  run -1 git -c user.name=t -c user.email=t@t merge -q side
  [ "$(git ls-files -s -- memory | wc -l)" -eq 3 ]
  run_both_placements hi
  assert_injected memory
}

@test "accepts a memory directory whose name contains two dots" {
  contain_repo my..memory
  mkdir "$CROOT/my..memory"
  run_both_placements hi
  assert_injected my..memory
}

@test "still injects before the memory submodule is initialised" {
  contain_repo memory
  run_both_placements hi
  assert_injected memory
}

# Claude Code dispatches these verbs only as its first argument: `claude
# --settings … plugin test` exits 1, and the background-session verbs lose their
# by-name form. The stub reports the sentinel too: none of these launches is
# redirected, so none may carry it.
@test "passes a verb that opens no session through untouched, sentinel unset" {
  contain_repo memory
  # shellcheck disable=SC2016 # the stub expands them
  printf '#!/bin/sh\necho "REAL:$* launched=${GITLORE_LAUNCHED-unset}"\n' > "$STUBDIR/claude"
  local verb p out
  for verb in plugin plugins attach logs stop kill rm respawn daemon; do
    run_both_placements "$verb" test "a b"
    for p in repo global; do
      eval "out=\$OUT_$p"
      [ "$out" = "REAL:$verb test a b launched=unset" ] \
        || { echo "$p: $verb forwarded [$out]"; return 1; }
    done
  done
}

# The verb is the whole first argument, as Claude Code reads it: a prompt that
# only opens with the word, a word after `--`, and `agents`, whose dispatched
# sessions take `--settings`, are session launches.
@test "still injects where a verb's word does not make the launch session-free" {
  contain_repo memory
  local want
  want=$(jq -nc --arg p "$CROOT/memory" '{autoMemoryDirectory:$p,env:{GITLORE_LAUNCHED:"1"}}')
  run_both_placements "plugin test fails, why?"
  [ "$OUT_repo" = "REAL:--settings $want plugin test fails, why?" ]
  run_both_placements -- plugin
  [ "$OUT_repo" = "REAL:--settings $want -- plugin" ]
  run_both_placements agents
  [ "$OUT_repo" = "REAL:--settings $want agents" ]
}

# Remote Control refuses an option ahead of its verb and an inline JSON value
# after it, so the redirect goes in a file. A running server refuses to start
# sessions once that file's path or content differs, so both must be the same on
# every launch.
@test "redirects remote-control through a settings file after the verb" {
  contain_repo memory
  # shellcheck disable=SC2016 # the stub expands them
  printf '#!/bin/sh\nprintf "[%%s]" "$@"\necho " launched=${GITLORE_LAUNCHED-unset}"\n' > "$STUBDIR/claude"
  local verb p out err file want
  file="$(git rev-parse --absolute-git-dir)/gitlore-launch-settings.json"
  want=$(jq -nc --arg p "$CROOT/memory" '{autoMemoryDirectory:$p,env:{GITLORE_LAUNCHED:"1"}}')
  for verb in remote-control rc remote sync bridge; do
    rm -f "$file"
    run_both_placements "$verb" --name "a b"
    for p in repo global; do
      eval "out=\$OUT_$p err=\$ERR_$p"
      [ "$out" = "[$verb][--settings][$file][--name][a b] launched=1" ] \
        || { echo "$p: $verb forwarded [$out]"; return 1; }
      [ -z "$err" ] || { echo "$p: stderr [$err]"; return 1; }
    done
    [ "$(cat "$file")" = "$want" ]
  done
  # nothing but the settings file is left behind
  [ "$(find .git -name 'gitlore-launch-settings*' | wc -l)" -eq 1 ]
}

@test "each linked worktree gets a remote-control settings file of its own" {
  contain_repo memory
  git add .gitmodules .claude
  git commit -qm init
  git worktree add -q -b linked "$TMP_REPO/linked tree"
  cd "$TMP_REPO/linked tree" || return 1
  CROOT=$PWD
  run_both_placements rc
  local file
  file="$(git rev-parse --absolute-git-dir)/gitlore-launch-settings.json"
  [ "$OUT_repo" = "REAL:rc --settings $file" ]
  [ "$(jq -r .autoMemoryDirectory "$file")" = "$CROOT/memory" ]
  [ ! -e "$TMP_REPO/repo with space/.git/gitlore-launch-settings.json" ]
}

@test "remote-control with the user's own --settings passes through, sentinel unset" {
  contain_repo memory
  # shellcheck disable=SC2016 # the stub expands them
  printf '#!/bin/sh\necho "REAL:$* launched=${GITLORE_LAUNCHED-unset}"\n' > "$STUBDIR/claude"
  run_both_placements rc --name x --settings mine.json
  [ "$OUT_repo" = "REAL:rc --name x --settings mine.json launched=unset" ]
  [ "$OUT_global" = "$OUT_repo" ]
  run_both_placements rc --settings=mine.json
  [ "$OUT_repo" = "REAL:rc --settings=mine.json launched=unset" ]
  [ "$OUT_global" = "$OUT_repo" ]
  [ ! -e .git/gitlore-launch-settings.json ]
}

@test "remote-control launches unredirected, and says so, when its settings file cannot be written" {
  contain_repo memory
  # shellcheck disable=SC2016 # the stub expands them
  printf '#!/bin/sh\necho "REAL:$* launched=${GITLORE_LAUNCHED-unset}"\n' > "$STUBDIR/claude"
  # A failing mv rather than a read-only directory, which root writes to anyway.
  printf '#!/bin/sh\necho "mv: refused" >&2\nexit 1\n' > "$STUBDIR/mv"; chmod 755 "$STUBDIR/mv"
  run_both_placements rc --name x
  [ "$OUT_repo" = "REAL:rc --name x launched=unset" ]
  [ "$OUT_global" = "$OUT_repo" ]
  [[ "$ERR_repo" == *"gitlore: "*"without the memory redirect"* ]]
  [ -z "$(find .git -name 'gitlore-launch-settings*')" ]
}

@test "remote-control outside a gitlore repo passes through untouched" {
  run "$SHIMDIR/claude" rc --name x
  [ "$output" = "REAL:rc --name x" ]
}

@test "outside any repo both placements pass through silently" {
  CROOT="$TMP_REPO/norepo"; mkdir -p "$CROOT"; cd "$CROOT" || return 1
  export GIT_CEILING_DIRECTORIES="$TMP_REPO"
  run_both_placements hi
  [ "$OUT_repo" = "REAL:hi" ] && [ -z "$ERR_repo" ]
  [ "$OUT_global" = "REAL:hi" ] && [ -z "$ERR_global" ]
}
