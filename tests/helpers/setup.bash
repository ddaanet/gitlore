#!/usr/bin/env bash
# Common bats setup. Source from each .bats file with: `load helpers/setup`.
set -euo pipefail

# Every entry point under scripts/ opens with this, and the fixtures and suites
# carry the same `$(cd … && pwd)` pattern: with CDPATH set in the environment,
# `cd` echoes its resolved target on stdout and the capture takes two lines.
unset CDPATH

# commit-memory.sh and the hooks enter CLAUDE_PROJECT_DIR when it is set, so a
# value inherited from the caller's shell would take a run out of its fixture
# into that project. A test that needs it sets it itself.
unset CLAUDE_PROJECT_DIR

# gitlore_cc_memory_dir roots Claude Code's projects at it, so a value inherited
# from the developer's shell would point a run at their real config directory.
# A test that needs it sets it itself.
unset CLAUDE_CONFIG_DIR

# Several messages have an agent arm and a user arm chosen by CLAUDECODE, and
# preflight warns on CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS: inherited from the
# session that runs the gates, either one picks a test's variant for it. A test
# that relies on one sets it on its own `run`.
unset CLAUDECODE CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS

# The suites assert with `[[ … == *glob* ]]`, and under bash < 4.1 a failing
# non-final `[[ ]]` does not fail a bats test, so a run there reports green for
# assertions it never checked. Refused here, where every suite loads, rather
# than converted: `[ ]` has no glob match to convert them to.
require_assertion_bash() {
  local major="$1" minor="$2"
  if [ "$major" -gt 4 ] || { [ "$major" -eq 4 ] && [ "$minor" -ge 1 ]; }; then return 0; fi
  echo "gitlore tests: bats is running under bash $major.$minor, where a failing non-final [[ ]] passes silently." >&2
  echo "Run bats with bash >= 4.1; on macOS, tools/test-macos.sh does that while the scripts under test still meet the system's 3.2." >&2
  # `exit`, not `return`: bats acts on what a `load`ed file returns only from
  # 1.13 — under 1.11 a returned refusal prints its reason to stderr and every
  # test still reports ok. A guard that enforces a floor cannot be enforceable
  # only above it, so it exits, which fails the load on every bats.
  exit 1
}
require_assertion_bash "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}"

# Before 1.13, a merged `run` leaves `$stderr` holding whatever an earlier
# `run --separate-stderr` captured; from 1.13 it unsets the pair. A suite that
# asserts on `$stderr` after a merged `run` therefore reads a stale capture and
# passes under the older bats, and dies on an unbound variable under the newer.
# Refused rather than accommodated: the repo pins no tool versions, so the floor
# is what keeps one machine's green from being another's red. Debian's package
# is 1.11 and cannot satisfy this — `brew install bats-core` or `npm i -g bats`.
require_bats_version() {
  local version="$1" major minor
  major="${version%%.*}"
  minor="${version#*.}"; minor="${minor%%.*}"
  case "$major$minor" in *[!0-9]*|'') major=0; minor=0 ;; esac
  if [ "$major" -gt 1 ] || { [ "$major" -eq 1 ] && [ "$minor" -ge 13 ]; }; then return 0; fi
  echo "gitlore tests: bats reports version '$version'; the suites need >= 1.13." >&2
  echo "Below it a merged \`run\` leaves \$stderr set from an earlier --separate-stderr run, so an assertion on it passes against a stale capture." >&2
  echo "brew install bats-core, or npm i -g bats (Debian's package is 1.11)." >&2
  exit 1   # see require_assertion_bash: a `return` refuses nothing under 1.11
}
require_bats_version "${BATS_VERSION:-}"

PLUGIN_ROOT="${BATS_TEST_DIRNAME}/.."
export PLUGIN_ROOT

# Trigger strings shared between a negative assertion and the positive that
# pins the wording. Loaded here so every suite has them without a second `load`.
# shellcheck source=tests/helpers/triggers.bash
source "${BATS_TEST_DIRNAME}/helpers/triggers.bash"

# commit_with / commit_sections: the sectioned summary commit-memory.sh reads on stdin.
# shellcheck source=tests/helpers/commit-summary.bash
source "${BATS_TEST_DIRNAME}/helpers/commit-summary.bash"

setup_tmp_repo() {
  # A hook reads its payload with `payload=$(cat)`, and a test that invokes one
  # without piping anything into it inherits bats' own stdin — a socket or a
  # terminal under an interactive run, never a closed pipe — so that `cat`
  # blocks until the harness dies. `exec` rather than a per-call `</dev/null`:
  # the redirection has to hold for every invocation in the body, and bats runs
  # setup and the test in one process, so it does not leak to the next test. A
  # test that means to feed a payload still pipes one, which overrides this.
  exec 0</dev/null
  use_test_bash
  # `pwd -P`, not the raw mktemp output: on macOS `$TMPDIR` is a symlinked
  # `/var/folders/…` path, and git and the scripts under test report the
  # physical `/private/var/…` one. A fixture that keeps the logical form makes
  # every `== *"$TMP_REPO"/…*` assertion compare two spellings of one path.
  TMP_REPO="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/gitlore-test.XXXXXX")" && pwd -P)"
  export TMP_REPO
  cd "$TMP_REPO"
  isolate_git_config
  git init -q -b main
  git config user.email "test@example.com"
  git config user.name  "Test"
}

# Move the fixture root to <path>, a fresh repository with a memory remote path
# under it, and enter it: for a root path holding characters mktemp's lacks.
reroot_repo() { # <path>
  rm -rf "$TMP_REPO"
  TMP_REPO="$1"
  MEMORY_REMOTE="$TMP_REPO/.memory-remote.git"
  # shellcheck disable=SC2090 # a path, never word-split or re-parsed
  export MEMORY_REMOTE
  mkdir -p "$TMP_REPO"
  cd "$TMP_REPO" || return 1
  git init -q -b main
  git config user.email "test@example.com"
  git config user.name "Test"
}

# The developer's global and system git config never reach a test: a global
# core.hooksPath would send every fixture's hook installs, overwrites and
# deletions into the developer's own hooks directory. The global config is a
# per-test file holding only the identity the suites commit under and the
# default branch they create bare remotes with (`git init --bare` is not given
# `-b main`); a test that runs `git config --global` writes there. Needs BATS_TEST_TMPDIR, so it runs
# from setup, never at load time.
isolate_git_config() {
  GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig-global"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
  GIT_CONFIG_NOSYSTEM=1
  export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
}

# A throwaway second checkout, for a fixture to publish from: <remote> cloned into
# <dir> with <branch> checked out (default: the remote's HEAD), under an identity
# of its own. `|| return 1` at every call: `git -C` on an unfilled <dir> walks up
# into the fixture repo around it.
scratch_clone() { # <remote> <dir> [<branch>]
  git clone -q ${3:+-b "$3"} "$1" "$2" || return 1
  git -C "$2" config user.email "other@example.com" || return 1
  git -C "$2" config user.name "Other"
}

# Commit everything changed in <dir>, then push the <refspec>s to its origin.
# With no refspec the commit stays unpublished.
scratch_publish() { # <dir> <message> [<refspec>…]
  local dir="$1" message="$2"
  shift 2
  git -C "$dir" add -A || return 1
  git -C "$dir" commit -q -m "$message" || return 1
  [ "$#" -eq 0 ] || git -C "$dir" push -q origin "$@"
}

# The command lines of printed text ($1): `cd <dir> && ...`, the directory in
# double quotes or in `printf %q` form, with the indentation and an optional
# `gitlore:` prefix removed.
printed_commands() { # <text>
  printf '%s\n' "$1" \
    | sed -n 's/^[[:space:]]*\(gitlore:[[:space:]]*\)\{0,1\}\(cd [^[:space:]].* && .*\)$/\2/p'
}

# A macOS check drives bats with a modern bash while the scripts under test
# have to meet the system's 3.2. A directory holding the `bash` of the caller's
# choosing goes first on PATH, so every `#!/usr/bin/env bash` and `bash "$CMD"`
# a test execs resolves there. Called from `setup`, never at load time: bats
# sources a suite before it spawns each test through `env bash`, and a PATH
# exported that early puts the test body itself under the chosen bash.
# Libraries sourced below still run in the test's own bash.
use_test_bash() {
  [ -n "${GITLORE_TEST_BASH_DIR:-}" ] || return 0
  PATH="$GITLORE_TEST_BASH_DIR:$PATH"
  export PATH
}

# A file's permission bits in octal. The GNU form is tried first and its
# failure is the probe: BSD/macOS stat spells the same field `-f '%Lp'`.
file_mode() {
  stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"
}

teardown_tmp_repo() {
  if [ -n "${TMP_REPO:-}" ] && [ -d "$TMP_REPO" ]; then
    rm -rf "$TMP_REPO"
  fi
}

# A suite that drives scripts/install/run.sh calls this from setup. run.sh ends by
# leaving the fixture: `direnv allow` records under XDG_DATA_HOME
# (default $HOME/.local/share), without direnv the global shim goes under
# GITLORE_HOME (default $HOME/.gitlore), and gitlore_cc_memory_dir reads
# ${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects (CLAUDE_CONFIG_DIR is unset here).
# Every one of them is pointed at a directory of the test's own, outside the fixture repo so the repo's status is not disturbed.
# Needs BATS_TEST_TMPDIR, so it runs from setup, never at load time.
isolate_home() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export XDG_DATA_HOME="$HOME/.local/share" XDG_CONFIG_HOME="$HOME/.config"
  export GITLORE_HOME="$HOME/.gitlore"
  mkdir -p "$HOME"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$HOME/.gitconfig"
}

# Load every script under scripts/lib so library functions are in scope.
# The glob may expand to nothing if the directory doesn't exist yet; that's fine.
shopt -s nullglob
for f in "$PLUGIN_ROOT"/scripts/lib/*.sh; do
  # shellcheck disable=SC1090
  source "$f"
done
shopt -u nullglob
