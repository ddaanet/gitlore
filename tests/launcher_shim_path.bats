#!/usr/bin/env bats
# How the launcher shim finds the real claude on PATH. What it does with the
# launch once found is launcher_shim.bats.
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/launcher-shim

setup() { setup_launcher_shim; }
teardown() { teardown_tmp_repo; }

# make_tools: TOOLS, a directory holding the utilities the shim needs and no
# claude. A PATH that ends in it cannot reach the machine's own claude, whatever
# a broken shim does.
make_tools() {
  local t
  TOOLS="$TMP_REPO/.tool dir"; mkdir -p "$TOOLS"
  for t in sh git jq env tr; do ln -s "$(command -v "$t")" "$TOOLS/$t"; done
}

# run_on_path <PATH> <command>…: run it, bounded, on exactly that PATH.
run_on_path() {
  local path="$1"
  shift
  run bounded 5 env PATH="$path" "$@"
}

# make_old_launcher: OLDDIR, a launcher from before launchers recognised each
# other. It has their header, strips only its own directory from PATH and execs
# the next `claude`, so it hands back to a launcher ahead of it. One "old" line
# in OLDLOG per run.
make_old_launcher() {
  OLDDIR="$TMP_REPO/.old copy"; OLDLOG="$TMP_REPO/.old log"
  export OLDDIR OLDLOG
  mkdir -p "$OLDDIR"
  cat > "$OLDDIR/claude" <<'OLD'
#!/usr/bin/env sh
# gitlore launcher shim. Injects --settings '{"autoMemoryDirectory":…}' so CC's
echo old >> "$OLDLOG"
kept= rest=$PATH:
while [ -n "$rest" ]; do
  d=${rest%%:*} rest=${rest#*:}
  [ "$d" = "$OLDDIR" ] || kept="${kept:+$kept:}$d"
done
real=$(PATH="$kept" command -v claude) || exit 127
exec "$real" "$@"
OLD
  chmod 755 "$OLDDIR/claude"
}

# Installed copies look for these words on this line, so a reworded header makes
# every later copy look like the real claude to them.
@test "the second line of the shim is the header launchers recognise each other by" {
  [[ "$(sed -n 2p "$SHIM_SRC")" == "# gitlore launcher shim"* ]]
}

# Only the odd spelling is on PATH here: a plain one beside it would hide a
# search that depends on how the directory is spelled.
@test "finds the real claude however PATH spells the shim's own directory" {
  local spelling
  make_tools
  ln -s "$SHIMDIR" "$TMP_REPO/.shim link"
  for spelling in "$SHIMDIR/" "${SHIMDIR%/*}//${SHIMDIR##*/}" \
    "$STUBDIR/../${SHIMDIR##*/}" "$TMP_REPO/.shim link"; do
    run_on_path "$spelling:$STUBDIR:$TOOLS" claude hello
    [ "$status" -eq 0 ]
    [ "$output" = "REAL:hello" ]
  done
}

# fish with `set -gx PATH ~/.gitlore/bin $PATH` in config.fish and the real
# claude's directory in fish_user_paths: a nested shell gets this PATH.
@test "finds the real claude between two entries for the shim's own directory" {
  make_tools
  run_on_path "$SHIMDIR:$STUBDIR:$SHIMDIR:$TOOLS" claude hello
  [ "$status" -eq 0 ]
  [ "$output" = "REAL:hello" ]
}

@test "finds the real claude ahead of the shim's directory when run by absolute path" {
  make_tools
  run_on_path "$STUBDIR:$SHIMDIR:$TOOLS" "$SHIMDIR/claude" hello
  [ "$status" -eq 0 ]
  [ "$output" = "REAL:hello" ]
}

@test "skips an older launcher later on PATH" {
  make_tools; make_old_launcher
  run_on_path "$SHIMDIR:$OLDDIR:$STUBDIR:$TOOLS" claude hello
  [ "$status" -eq 0 ]
  [ "$output" = "REAL:hello" ]
  [ ! -e "$OLDLOG" ]
}

@test "ends the chain when an older launcher is first on PATH" {
  make_tools; make_old_launcher
  run_on_path "$OLDDIR:$SHIMDIR:$STUBDIR:$TOOLS" claude hello
  [ "$status" -eq 0 ]
  [ "$output" = "REAL:hello" ]
  [ "$(cat "$OLDLOG")" = old ]
}

@test "skips a claude directory and a claude that is not executable" {
  make_tools
  mkdir -p "$TMP_REPO/.a dir/claude" "$TMP_REPO/.no exec"
  printf '#!/bin/sh\necho WRONG\n' > "$TMP_REPO/.no exec/claude"
  chmod 644 "$TMP_REPO/.no exec/claude"
  run_on_path "$SHIMDIR:$TMP_REPO/.a dir:$STUBDIR:$TOOLS" claude hello
  [ "$output" = "REAL:hello" ]
  run_on_path "$SHIMDIR:$TMP_REPO/.no exec:$STUBDIR:$TOOLS" claude hello
  [ "$output" = "REAL:hello" ]
}

@test "exit 127 when no real claude is reachable" {
  make_tools
  run -127 bounded 5 env -i HOME="$HOME" PATH="$SHIMDIR:$TOOLS" "$SHIMDIR/claude"
  [ "$output" = "gitlore: real claude not found" ]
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
    [ "$output" = "gitlore: real claude not found" ]
  done
}
