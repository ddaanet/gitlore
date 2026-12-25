#!/usr/bin/env bash
# Shared fixtures for the suites pinning where git's own error text goes: it can
# carry text a remote chose, so under CLAUDECODE it appears on neither stream,
# and the user's run holds it.
#
# $output, $stderr and $status come from bats' `run`.
# shellcheck disable=SC2154

# A marker no gitlore message holds: the text the failing git emits.
GIT_TEXT=zq-remote-chosen-text

# Put a `git` first on $SHIM_PATH that fails each call whose arguments match the
# case pattern $1, from the $3rd such call on (default 1), printing $2 (default:
# the marker), and runs the real git otherwise.
refuse_git() {
  local real
  real=$(command -v git)
  SHIM="$BATS_TEST_TMPDIR/shim"
  mkdir -p "$SHIM"
  printf '%s\n' "${2-fatal: $GIT_TEXT}" > "$SHIM/text"
  cat > "$SHIM/git" <<SH
#!/usr/bin/env bash
case " \$* " in
  $1)
    n=\$(cat "$SHIM/count" 2>/dev/null || echo 0)
    n=\$((n + 1))
    echo "\$n" > "$SHIM/count"
    if [ "\$n" -ge ${3:-1} ]; then cat "$SHIM/text" >&2; exit 128; fi
    ;;
esac
exec "$real" "\$@"
SH
  chmod +x "$SHIM/git"
}

# Run "$@" once under CLAUDECODE and once without, each over the same fixture
# state (the fixture repo is restored between the two). Sets AGENT_SAID,
# AGENT_STATUS, USER_SAID and USER_STATUS.
run_both() {
  local snap="$BATS_TEST_TMPDIR/snapshot" here="$PWD"
  rm -rf "$snap"
  cp -Rp "$TMP_REPO" "$snap"
  rm -f "$SHIM/count"
  CLAUDECODE=1 PATH="$SHIM:$PATH" run --separate-stderr "$@"
  AGENT_SAID="$output
$stderr"
  AGENT_STATUS=$status
  cd /
  rm -rf "$TMP_REPO"
  cp -Rp "$snap" "$TMP_REPO"
  cd "$here" || return
  rm -f "$SHIM/count"
  CLAUDECODE='' PATH="$SHIM:$PATH" run --separate-stderr "$@"
  USER_SAID="$output
$stderr"
  USER_STATUS=$status
}

# The agent's run holds no git text, holds each of "$@" (gitlore's own message
# and the command that shows git's), and exits as the user's does; the user's
# run holds git's text.
assert_text_to_user_only() {
  local want
  [ "$AGENT_STATUS" -eq "$USER_STATUS" ] || { printf 'status %s for the agent, %s for the user\n' "$AGENT_STATUS" "$USER_STATUS" >&2; return 1; }
  [[ "$USER_SAID" == *"$GIT_TEXT"* ]] || { printf 'the user channel lacks git'\''s text:\n%s\n' "$USER_SAID" >&2; return 1; }
  [[ "$AGENT_SAID" != *"$GIT_TEXT"* ]] || { printf 'the agent channel carries git'\''s text:\n%s\n' "$AGENT_SAID" >&2; return 1; }
  [[ "$AGENT_SAID" == *"in their own terminal"* ]] || { printf 'the agent is not told how the user sees it:\n%s\n' "$AGENT_SAID" >&2; return 1; }
  for want in "$@"; do
    [[ "$AGENT_SAID" == *"$want"* ]] || { printf 'the agent channel lacks [%s]:\n%s\n' "$want" "$AGENT_SAID" >&2; return 1; }
  done
}

# Run the shell text $1 with the libraries sourced, under the flags the entry
# points set.
lib() {
  bash -c "set -euo pipefail
source '$PLUGIN_ROOT/scripts/lib/util.sh'
source '$PLUGIN_ROOT/scripts/lib/log.sh'
source '$PLUGIN_ROOT/scripts/lib/resolve.sh'
$1"
}
