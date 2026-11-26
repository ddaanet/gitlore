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
