#!/usr/bin/env bash
# Shared adapter for the Vibe foreign hooks that drive the Claude Code
# PostToolBatch guards (D94). Not executable: each wrapper sources it with
# BASH_SOURCE[0] still pointing at the wrapper.
#
# _vibe_install_root resolves the installed snapshot root from the wrapper's
# own path (the fixed-directory install, D91, is what makes a resolution from
# BASH_SOURCE honest) and prints it for the wrapper to export as PLUGIN_ROOT —
# the variable the CC scripts source their libs from.
#
# _vibe_map_tool_name translates Vibe's qualified tool names onto the CC names
# the PreToolUse gate and the file_path read in scripts/cc-hooks/index-sync-pre.sh
# select on. An unmatched name comes back empty, which the CC gate treats as
# "not a watched tool".
#
# _vibe_translate_output rewrites the guards' emitted PostToolBatch shape into
# what Vibe's post_tool parser reads: hook_specific_output.additional_context
# and the snake-case system_message — and nothing else, because the parser has
# no camelCase fallbacks at all (an untranslated systemMessage renders into
# nothing). system_message is the user-visible hook notice; the model never
# sees it, and the model's text channel stays additional_context — which is
# exactly when the guards omit hookSpecificOutput (their context half is
# empty) that their report is sysmsg-only and reaches the user alone.
#
# The wrappers unset CC's launch-env variables before the exec — a Vibe session
# nested inside a Claude Code session would otherwise inherit
# CLAUDE_PLUGIN_ROOT and CLAUDE_PROJECT_DIR and point every hook at the CC
# session's repo — and then re-point CLAUDE_PLUGIN_ROOT at the resolved
# install root, which is the variable the CC scripts root themselves on. On
# Vibe the hook runs in the session cwd and there is no in-session worktree
# drift, so the session cwd is the launch repo; the CC scripts' own fallback
# (cd $PWD) needs no variable.

_vibe_install_root() {
  # $1 is the wrapper's directory (scripts/vibe-hooks), so the install root
  # is two parents up: no dirname — the component it would strip is the one
  # the path still counts on.
  (cd "$1/../.." && pwd)
}

# _vibe_enter_env <wrapper-dir> unsets CC's launch-env variables, sets ROOT to
# the install root and re-points CLAUDE_PLUGIN_ROOT at it; the CC scripts read
# no other root variable.
_vibe_enter_env() {
  unset CLAUDE_PLUGIN_ROOT CLAUDE_PROJECT_DIR
  ROOT=$(_vibe_install_root "$1")
  CLAUDE_PLUGIN_ROOT=$ROOT
  export CLAUDE_PLUGIN_ROOT
}

# _vibe_run_post_guard <wrapper-dir> <cc-script-name>: behind the wired-repo
# gate (which leaves the cwd at the launch repo root), run the named
# scripts/cc-hooks guard on the stdin payload, translate its report on the way out, and
# re-raise its exit code. stderr is untouched.
_vibe_run_post_guard() {
  local report rc=0 payload
  payload=$(cat)
  _vibe_wired_gate "$1" "$(jq -r '.cwd // empty' <<<"$payload")"
  _vibe_enter_env "$1"
  report=$("$ROOT/scripts/cc-hooks/$2" <<<"$payload") || rc=$?
  if [ -n "$report" ]; then
    printf '%s\n' "$report" | _vibe_translate_output
  fi
  exit "$rc"
}

# _vibe_wired_gate <wrapper-dir> <payload-cwd>: the wired-repo gate shared by
# the foreign hooks that act only in a gitlore-wired repo. Sets ROOT (the
# install the hook command baked), sources the util lib, enters the payload's
# cwd when it names a directory, and exits 0 unless the launch repo carries the
# install's gitlore.hooksDir pin and a checked-out memory submodule, whose
# path it leaves in mempath, with the cwd at the launch repo root; it unsets
# CLAUDE_PROJECT_DIR and CLAUDE_PLUGIN_ROOT first.
_vibe_wired_gate() {
  ROOT=$(_vibe_install_root "$1")
  # An inherited CLAUDE_PROJECT_DIR (a Vibe session nested in Claude Code)
  # would make the climb act on the CC session's repo.
  unset CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_ROOT
  # shellcheck disable=SC1091
  source "$ROOT/scripts/lib/util.sh"
  if [ -n "$2" ] && [ -d "$2" ]; then
    cd "$2" || exit 1
  fi
  gitlore_cd_launch_repo || exit 0
  git config --local --get gitlore.hooksDir >/dev/null || exit 0
  # shellcheck disable=SC2034 # mempath is read by the sourcing hook
  mempath=$(gitlore_memory_path) || exit 0
  # A registered submodule that is not checked out makes git -C operate on
  # the parent.
  [ -e "$mempath/.git" ] || exit 0
}

# _vibe_snapshot_name <install-dir> [<untagged-prefix>]: print the install's
# exact tag, else its short HEAD sha behind the prefix; fail when neither
# resolves, leaving the caller's own fallback to apply.
_vibe_snapshot_name() {
  local sha
  git -C "$1" describe --tags --exact-match 2>/dev/null && return 0
  sha=$(git -C "$1" rev-parse --short HEAD 2>/dev/null) || return 1
  printf '%s%s\n' "${2:-}" "$sha"
}

_vibe_map_tool_name() {
  case "$1" in
    file_system.write_file)     printf 'Write\n' ;;
    file_system.search_replace) printf 'Edit\n' ;;
    file_system.bash)           printf 'Bash\n' ;;
    *) printf '' ;;
  esac
}

_vibe_translate_output() {
  jq 'if ((.hookSpecificOutput // "") | type) == "object"
      then
        .hook_specific_output =
          ((.hookSpecificOutput
            + {additional_context: .hookSpecificOutput.additionalContext})
           | del(.additionalContext, .hookEventName))
      else . end
    | if has("systemMessage") then .system_message = .systemMessage else . end
    | del(.hookSpecificOutput, .suppressOutput, .systemMessage)'
}
