#!/usr/bin/env bash
# Shared fixtures for the suites pinning where git's own error text goes. It can
# carry a hint an agent takes as an instruction, so under CLAUDECODE it appears
# on neither stream: the report names a file that holds it. The user's run
# prints it.
#
# $output, $stderr and $status come from bats' `run`.
# shellcheck disable=SC2154

# A marker no gitlore message holds: the text the failing git emits.
GIT_TEXT=zq-captured-git-text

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
# state (the fixture repo is restored between the two), each with a temp
# directory of its own. Sets AGENT_SAID, AGENT_STATUS, USER_SAID, USER_STATUS
# and USER_TMP.
run_both() {
  local snap="$BATS_TEST_TMPDIR/snapshot" here="$PWD"
  rm -rf "$snap"
  cp -Rp "$TMP_REPO" "$snap"
  rm -f "$SHIM/count"
  local agent_tmp="$BATS_TEST_TMPDIR/agent-tmp"
  USER_TMP="$BATS_TEST_TMPDIR/user-tmp"
  rm -rf "$agent_tmp" "$USER_TMP"
  mkdir -p "$agent_tmp" "$USER_TMP"
  TMPDIR="$agent_tmp" CLAUDECODE=1 PATH="$SHIM:$PATH" run --separate-stderr "$@"
  AGENT_SAID="$output
$stderr"
  AGENT_STATUS=$status
  cd /
  rm -rf "$TMP_REPO"
  cp -Rp "$snap" "$TMP_REPO"
  cd "$here" || return
  rm -f "$SHIM/count"
  TMPDIR="$USER_TMP" CLAUDECODE='' PATH="$SHIM:$PATH" run --separate-stderr "$@"
  USER_SAID="$output
$stderr"
  USER_STATUS=$status
}

# The agent's run holds no git text, holds each of "$@" (gitlore's own message),
# names a file that holds git's text, and exits as the user's does; the user's
# run holds git's text and saves no file.
assert_text_to_user_only() {
  local want
  [ "$AGENT_STATUS" -eq "$USER_STATUS" ] || { printf 'status %s for the agent, %s for the user\n' "$AGENT_STATUS" "$USER_STATUS" >&2; return 1; }
  [[ "$USER_SAID" == *"$GIT_TEXT"* ]] || { printf 'the user channel lacks git'\''s text:\n%s\n' "$USER_SAID" >&2; return 1; }
  assert_no_saved_output "$USER_TMP" || return 1
  assert_git_output_saved "$AGENT_SAID" "$GIT_TEXT" || return 1
  for want in "$@"; do
    [[ "$AGENT_SAID" == *"$want"* ]] || { printf 'the agent channel lacks [%s]:\n%s\n' "$want" "$AGENT_SAID" >&2; return 1; }
  done
}

# The report $1 lacks the text $2 and names an existing file that holds it.
assert_git_output_saved() {
  local re="Git's full output is in ([^[:cntrl:]]*/gitlore-git\.[A-Za-z0-9]{6})\."
  [[ "$1" != *"$2"* ]] || { printf 'the agent channel carries git'\''s text:\n%s\n' "$1" >&2; return 1; }
  [[ "$1" =~ $re ]] || { printf 'the agent channel names no file of git'\''s output:\n%s\n' "$1" >&2; return 1; }
  grep -qF -- "$2" "${BASH_REMATCH[1]}" || { printf 'the file %s lacks [%s]\n' "${BASH_REMATCH[1]}" "$2" >&2; return 1; }
}

# The directory $1 holds no saved git output.
assert_no_saved_output() {
  local f
  for f in "$1"/gitlore-git.*; do
    [ ! -e "$f" ] || { printf 'git'\''s output was saved in %s\n' "$f" >&2; return 1; }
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
