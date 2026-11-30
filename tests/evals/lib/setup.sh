#!/usr/bin/env bash
# Eval repo lifecycle helpers.
# Source this file, then call setup_eval_repo <initial_memory> and teardown_eval_repo.
set -euo pipefail

unset CDPATH   # else `cd` may echo its target into the $(cd … && pwd) captures below
EVAL_LIB_DIR="${EVAL_LIB_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
PLUGIN_ROOT="${PLUGIN_ROOT:-$(cd "$EVAL_LIB_DIR/../../.." && pwd)}"

# shellcheck disable=SC1091
source "$EVAL_LIB_DIR/../../helpers/gh-mock.bash"

setup_eval_repo() {
  local initial_memory="$1"

  EVAL_REPO="$(mktemp -d "${TMPDIR:-/tmp}/gitlore-eval.XXXXXX")"
  export EVAL_REPO
  # gh-mock.bash uses TMP_REPO as the bindir location
  TMP_REPO="$EVAL_REPO"
  export TMP_REPO

  cd "$EVAL_REPO"
  git init -q -b main
  git config user.email "eval@test.com"
  git config user.name "Eval Test"

  # Fake gh binary (writes to $TMP_REPO/.gh-mock-bin/)
  install_gh_mock
  export GH_MOCK_STDOUT_API_USER="alice"
  export GH_MOCK_REMOTE_URL="$EVAL_REPO/.fake-gh-remote.git"
  git init -q --bare "$GH_MOCK_REMOTE_URL"

  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  export CLAUDECODE=1
  # No eval may reach the network, so every remote in a fixture is a local bare
  # repo — and `protocol.file.allow` defaults to `user`, which blocks exactly the
  # clone `git submodule add` performs when mounting a tier. Repo config does not
  # reach it: the transport policy is read by the CLONE, a fresh process with a
  # fresh repo. GIT_CONFIG_* does reach it, and survives the hooks' local-env-var
  # unset (that list has no GIT_CONFIG_*). Exported here rather than per fixture
  # so it also reaches the `claude` subprocess, whose hooks run the real mount.
  export GIT_CONFIG_COUNT=1
  export GIT_CONFIG_KEY_0=protocol.file.allow
  export GIT_CONFIG_VALUE_0=always
  # Suppress launcher warning: eval bypasses the shim intentionally
  export GITLORE_LAUNCHED=1
  # A marketplace install appends the plugin's `bin/` to PATH, last; the eval
  # repo has no plugin installed, so the same entry is added here. Exported so it
  # reaches the `claude` subprocess and the Bash tool commands it runs.
  export PATH="$PATH:$PLUGIN_ROOT/bin"

  # Install detects no hook manager and wires the direct pre-push stub itself,
  # so the fixture carries the same git-hook wiring a real install does. The
  # parent has no pre-commit hook: memory is committed by the agent's own act.
  bash "$PLUGIN_ROOT/scripts/install/run.sh" memory

  # Wire the CC hooks into settings.json, copied wholesale from the plugin's own
  # hooks/hooks.json with ${CLAUDE_PLUGIN_ROOT} resolved. This bypasses the plugin
  # marketplace (which requires a cached install) and works in both interactive and
  # eval runs; the eval runner passes `--setting-sources project`, so claude loads
  # hooks from <cwd>/.claude/settings.json.
  #
  # Derived, never hand-listed: a hand-written subset is a registration the evals
  # never exercise, and the whole point of an eval is that it walks the wiring
  # production ships ([[feedback_test_the_invocation_path]]). A subset would leave
  # hooks dark — the PostToolBatch ones (composition, add-tier)
  # among them.
  local tmp
  tmp=$(mktemp)
  jq --arg plugin_root "$PLUGIN_ROOT" --slurpfile hooks "$PLUGIN_ROOT/hooks/hooks.json" '
    .hooks = ($hooks[0].hooks
              | walk(if type == "string"
                     then gsub("\\$\\{CLAUDE_PLUGIN_ROOT\\}"; $plugin_root)
                     else . end))
  ' .claude/settings.json > "$tmp" && mv "$tmp" .claude/settings.json

  # Skills and commands are plugin-scoped, and the eval repo has no plugin
  # installed — copy them in so their prompt contracts are what the agent reads.
  # Copied in as project skills, they carry no plugin prefix: the Skill tool
  # names the commit skill `commit` here, where an install names it `gitlore:commit`.
  # Without this, /add-tier is an unknown command and the recall skill never
  # activates, and the scenario silently grades a different flow.
  mkdir -p .claude/skills .claude/commands
  cp -R "$PLUGIN_ROOT/skills/." .claude/skills/
  cp "$PLUGIN_ROOT"/commands/*.md .claude/commands/

  git add .claude/settings.json .claude/gitlore-hook-setup .claude/skills .claude/commands
  git commit -q -m "Add project configuration"

  printf '%s\n' "$initial_memory" > memory/MEMORY.md
  git -C memory add MEMORY.md
  git -C memory commit -q -m "initial memory"
}

# Records memory's current HEAD in the parent, so the agent starts with a clean
# parent. A fixture commits in memory after setup_eval_repo does, and each such
# commit leaves `M memory` in the git status Claude Code shows; an agent reading
# that goes to `git diff memory` instead of the task. Only the `memory` gitlink
# is committed, so a tier's gitlink inside memory is covered by memory's own
# commit. Run after the scenario fixture, which is the last thing to commit there.
commit_eval_parent() {
  : "${EVAL_REPO:?}"
  git -C "$EVAL_REPO" add memory
  git -C "$EVAL_REPO" diff --cached --quiet -- memory ||
    git -C "$EVAL_REPO" commit -q -m "Record memory" -- memory
}

# The baseline arm's view: everything gitlore puts in the agent's view is removed
# from the repo, and the memory store, its content and its tiers stay — they are
# the data the scenario is about (.gitmodules too). Gone: the whole
# .claude/settings.json (install and setup_eval_repo write nothing else into it:
# the gitlore key and the hooks), the copied skills and commands, the install's
# other files (.claude/gitlore-hook-setup, .gitlore/, .envrc) and the
# `.claude/settings.local.json` line install adds to .gitignore. The removal is
# committed under a neutral message, so the parent is as clean as the treatment
# arm's and its history names nothing. The rest of the baseline, gitlore off
# PATH and out of the environment, is eval_path_without_gitlore and run-evals.sh,
# applied to the claude subprocess only.
strip_gitlore_view() {
  : "${EVAL_REPO:?}"
  local kept
  printf '{}\n' > "$EVAL_REPO/.claude/settings.json"
  rm -rf "$EVAL_REPO/.claude/skills" "$EVAL_REPO/.claude/commands" \
    "$EVAL_REPO/.claude/gitlore-hook-setup" "$EVAL_REPO/.gitlore" "$EVAL_REPO/.envrc"
  if [ -f "$EVAL_REPO/.gitignore" ]; then
    # grep -v exits 1 when nothing survives the filter: an empty .gitignore goes.
    kept=$(grep -vxF '.claude/settings.local.json' "$EVAL_REPO/.gitignore" || :)
    if [ -n "$kept" ]; then
      printf '%s\n' "$kept" > "$EVAL_REPO/.gitignore"
    else
      rm -f "$EVAL_REPO/.gitignore"
    fi
  fi
  # -u: tracked files only, so the fixture's untracked files stay untracked as in
  # the treatment arm.
  git -C "$EVAL_REPO" add -u
  git -C "$EVAL_REPO" commit -q -m "Update project configuration"
}

# Prints $PATH without every entry that holds an executable gitlore-* file: the
# plugin's bin, which setup_eval_repo appended, and any other directory a gitlore
# command resolves from (a developer's own install). The rule is the file, not a
# directory name, so a differently spelled or relocated copy is dropped too. PATH
# is split on ':' only, one entry at a time, so a name with spaces survives; an
# empty entry (the working directory) is kept.
eval_path_without_gitlore() {
  local rest="$PATH:" entry f kept="" holds
  while [ -n "$rest" ]; do
    entry="${rest%%:*}"
    rest="${rest#*:}"
    holds=""
    if [ -n "$entry" ]; then
      for f in "$entry"/gitlore-*; do
        if [ -f "$f" ] && [ -x "$f" ]; then holds=1; break; fi
      done
    fi
    [ -n "$holds" ] || kept="$kept:$entry"
  done
  printf '%s' "${kept#:}"
}

teardown_eval_repo() {
  if [ -n "${EVAL_REPO:-}" ] && [ -d "$EVAL_REPO" ]; then
    rm -rf "$EVAL_REPO"
  fi
}
