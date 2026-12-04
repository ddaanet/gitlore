#!/usr/bin/env bash
# The launcher shim under test, ahead of a recording stub `claude` on PATH.
# Loaded after helpers/setup. Sets SHIMDIR and STUBDIR.

SHIM_SRC="$PLUGIN_ROOT/scripts/install/launcher-shim"

setup_launcher_shim() {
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

# A shim that takes a launcher for the real claude re-execs forever, so every
# launch here is bounded: an unbounded one would take the suite down with it
# instead of failing.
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
