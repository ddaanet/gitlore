#!/usr/bin/env bats
# Each @test is its own subshell; what a test sets is read within that test, so
# SC2030/SC2031 are false positives here.
# shellcheck disable=SC2030,SC2031
# How the launcher shim finds the real claude on PATH. What it does with the
# launch once found is launcher_shim.bats.
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/launcher-shim

setup() { setup_launcher_shim; }
teardown() { teardown_tmp_repo; }

# make_tools: TOOLS, a directory holding the utilities the shim needs and no
# claude. A PATH that ends in it cannot reach the machine's own claude, whatever
# a broken shim does. The stub claude then also prints the PATH it was given.
make_tools() {
  local t
  TOOLS="$TMP_REPO/.tool dir"; mkdir -p "$TOOLS"
  for t in sh git jq env tr; do ln -s "$(command -v "$t")" "$TOOLS/$t"; done
  # shellcheck disable=SC2016 # the stub expands them
  printf '#!/bin/sh\necho "REAL:$*"\necho "PATH:$PATH"\n' > "$STUBDIR/claude"
}

# run_on_path <PATH> <command>…: run it, bounded, on exactly that PATH.
run_on_path() {
  local path="$1"
  shift
  run bounded 5 env PATH="$path" "$@"
}

# assert_launched <PATH>: the real claude ran once, with the argument `hello`
# and exactly that PATH.
assert_launched() {
  [ "$status" -eq 0 ] || { echo "status $status"; return 1; }
  [ "$output" = "REAL:hello
PATH:$1" ] || { echo "got [$output]"; echo "want PATH [$1]"; return 1; }
}

# make_wrapper <kind>: WRAPDIR, another `claude` wrapper, which adds a line to
# WRAPLOG each time it runs. It looks for the next claude
#   old        as the launcher of 0.16.2 does: anywhere on PATH but its own
#              directory, then runs it on the full PATH
#   naive      after its own directory, then runs it on the full PATH
#   exporting  as the shim does: on a PATH without its own directory, which it
#              passes on
# shellcheck disable=SC2016 # the wrapper expands them
make_wrapper() {
  WRAPDIR="$TMP_REPO/.wrapper dir"; WRAPLOG="$TMP_REPO/.wrapper log"
  export WRAPDIR WRAPLOG
  mkdir -p "$WRAPDIR"
  {
    cat <<'HEAD'
#!/usr/bin/env sh
echo ran >> "$WRAPLOG"
all=:$PATH:
after=${all#*":$WRAPDIR:"}
before=${all%%":$WRAPDIR:"*}
before=${before#:}
others=${before:+$before:}$after
HEAD
    case "$1" in
      old)       echo 'real=$(PATH="${others%:}" command -v claude) || exit 127' ;;
      naive)     echo 'real=$(PATH="${after%:}" command -v claude) || exit 127' ;;
      exporting) echo 'export PATH="${others%:}"; real=claude' ;;
    esac
    echo 'exec "$real" "$@"'
  } > "$WRAPDIR/claude"
  chmod 755 "$WRAPDIR/claude"
}

# Only the odd spelling is on PATH here: a plain one beside it would hide a
# search that depends on how the directory is spelled.
@test "takes its own directory off PATH however PATH spells it" {
  local spelling
  make_tools
  ln -s "$SHIMDIR" "$TMP_REPO/.shim link"
  for spelling in "$SHIMDIR" "$SHIMDIR/" "${SHIMDIR%/*}//${SHIMDIR##*/}" \
    "$STUBDIR/../${SHIMDIR##*/}" "$TMP_REPO/.shim link"; do
    run_on_path "$spelling:$STUBDIR:$TOOLS" claude hello
    assert_launched "$STUBDIR:$TOOLS"
  done
}

# Run from the shim's own directory, where `.` and an empty entry both name it.
@test "takes its own directory off PATH when the entry is relative" {
  local spelling
  make_tools
  cd "$SHIMDIR" || return 1
  for spelling in . ""; do
    run_on_path "$spelling:$STUBDIR:$TOOLS" claude hello
    assert_launched "$STUBDIR:$TOOLS"
  done
}

# An exported CDPATH makes `cd` print its target for a relative entry.
@test "an exported CDPATH does not hide a relative entry, and is passed on" {
  make_tools
  # shellcheck disable=SC2016 # the stub expands it
  echo 'echo "CDPATH:$CDPATH"' >> "$STUBDIR/claude"
  cd "$TMP_REPO" || return 1
  CDPATH="$TMP_REPO" run_on_path "$STUBDIR:.shimdir:$TOOLS" "$SHIMDIR/claude" hello
  [ "$status" -eq 0 ]
  [ "$output" = "REAL:hello
PATH:$STUBDIR:$TOOLS
CDPATH:$TMP_REPO" ]
}

# fish with `set -gx PATH ~/.gitlore/bin $PATH` in config.fish and the real
# claude's directory in fish_user_paths: a nested shell gets this PATH.
@test "finds the real claude between two entries for the shim's own directory" {
  make_tools
  run_on_path "$SHIMDIR:$STUBDIR:$SHIMDIR:$TOOLS" claude hello
  assert_launched "$STUBDIR:$TOOLS"
}

@test "finds the real claude ahead of the shim's directory when run by absolute path" {
  make_tools
  run_on_path "$STUBDIR:$SHIMDIR:$TOOLS" "$SHIMDIR/claude" hello
  assert_launched "$STUBDIR:$TOOLS"
}

@test "passes every other entry on as it is, in order" {
  local others
  make_tools
  # A glob that would match, a directory that does not exist, an empty entry, a
  # relative one and a repeated one.
  mkdir -p "$TMP_REPO/.glob a" "$TMP_REPO/.glob b"
  others=":$TMP_REPO/.glob*:$TMP_REPO/.no such dir::some dir:$STUBDIR:$TOOLS:$STUBDIR"
  run_on_path "${others%:"$TOOLS"*}:$SHIMDIR:$TOOLS:$STUBDIR" "$SHIMDIR/claude" hello
  assert_launched "$others"
}

@test "two copies on PATH launch once, on a PATH without either" {
  local second="$TMP_REPO/.second copy"
  make_tools
  mkdir "$second"; cp "$SHIMDIR/claude" "$second/claude"
  run_on_path "$SHIMDIR:$second:$STUBDIR:$TOOLS" claude hello
  assert_launched "$STUBDIR:$TOOLS"
}

# A wrapper that leaves PATH alone can be run again by the shim behind it, so how
# often it runs is not asserted; the launch ending in one real claude is.
@test "a launcher from 0.16.2 on either side of the shim launches once" {
  make_tools; make_wrapper old
  run_on_path "$WRAPDIR:$SHIMDIR:$STUBDIR:$TOOLS" claude hello
  assert_launched "$WRAPDIR:$STUBDIR:$TOOLS"
  rm "$WRAPLOG"
  run_on_path "$SHIMDIR:$WRAPDIR:$STUBDIR:$TOOLS" claude hello
  assert_launched "$WRAPDIR:$STUBDIR:$TOOLS"
  [ -s "$WRAPLOG" ]
}

@test "a wrapper that leaves PATH alone, on either side of the shim, launches once" {
  make_tools; make_wrapper naive
  run_on_path "$WRAPDIR:$SHIMDIR:$STUBDIR:$TOOLS" claude hello
  assert_launched "$WRAPDIR:$STUBDIR:$TOOLS"
  rm "$WRAPLOG"
  run_on_path "$SHIMDIR:$WRAPDIR:$STUBDIR:$TOOLS" claude hello
  assert_launched "$WRAPDIR:$STUBDIR:$TOOLS"
  [ -s "$WRAPLOG" ]
}

@test "a wrapper that shortens PATH, on either side of the shim, launches once" {
  make_tools; make_wrapper exporting
  run_on_path "$WRAPDIR:$SHIMDIR:$STUBDIR:$TOOLS" claude hello
  assert_launched "$STUBDIR:$TOOLS"
  rm "$WRAPLOG"
  run_on_path "$SHIMDIR:$WRAPDIR:$STUBDIR:$TOOLS" claude hello
  assert_launched "$STUBDIR:$TOOLS"
  [ -s "$WRAPLOG" ]
}

@test "skips a claude directory and a claude that is not executable" {
  make_tools
  mkdir -p "$TMP_REPO/.a dir/claude" "$TMP_REPO/.no exec"
  printf '#!/bin/sh\necho WRONG\n' > "$TMP_REPO/.no exec/claude"
  chmod 644 "$TMP_REPO/.no exec/claude"
  run_on_path "$SHIMDIR:$TMP_REPO/.a dir:$STUBDIR:$TOOLS" claude hello
  assert_launched "$TMP_REPO/.a dir:$STUBDIR:$TOOLS"
  run_on_path "$SHIMDIR:$TMP_REPO/.no exec:$STUBDIR:$TOOLS" claude hello
  assert_launched "$TMP_REPO/.no exec:$STUBDIR:$TOOLS"
}

# The failure of a shim that found no real claude names the repair, since an
# outdated shim can be its cause and no session starts through a broken one to
# say so: the plugin's current copy, over this file.
assert_not_found_names_repair() {
  [[ "$output" == "gitlore: real claude not found."* ]]
  [[ "$output" == *"scripts/install/launcher-shim"* ]]
  [[ "$output" == *"$SHIMDIR/claude"* ]]
}

@test "exit 127 when no real claude is reachable" {
  make_tools
  run -127 bounded 5 env -i HOME="$HOME" PATH="$SHIMDIR:$TOOLS" "$SHIMDIR/claude"
  assert_not_found_names_repair
}

# An empty PATH entry means the launch directory to a shell, and a checkout
# controls what that holds.
@test "exit 127, never ./claude, for an empty PATH entry" {
  local path
  make_tools
  printf '#!/bin/sh\necho "LOCAL:$*"\n' > claude; chmod 755 claude
  for path in "$SHIMDIR:$TOOLS::$TOOLS" ":$SHIMDIR:$TOOLS" "$SHIMDIR:$TOOLS:" "$TOOLS:$SHIMDIR"; do
    run_on_path "$path" "$SHIMDIR/claude" hi
    [ "$status" -eq 127 ]
    assert_not_found_names_repair
  done
}
