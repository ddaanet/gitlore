#!/usr/bin/env bats
# D70 guards on the gitlore repo AS A DISTRIBUTED PLUGIN: the bin/ entry points,
# the retired discovery keys and clause file, and the skill wording that names
# them. Companion to plugin_distribution.bats, which holds the other distribution
# guards; both inspect this repo's own tracked files, because /plugin install
# clones THIS repo recursively.

load helpers/setup

# D70: the entry points are the plugin's bin/ names. No script, skill, command
# or hook reaches one through a git-config discovery key, and the approval
# clause file and its key are gone; docs/ prose is swept separately.
@test "distribution: the approval clause file is gone" {
  [ ! -e "$PLUGIN_ROOT/reference/memory-approval-clause.txt" ]
}

@test "distribution: no discovery key or clause-file name survives outside docs" {
  run grep -rnE 'commitCommand|pushCommand|mergeCommand|memoryApprovalClauseFile|memory_approval_clause|memory-approval-clause' \
    "$PLUGIN_ROOT/scripts" "$PLUGIN_ROOT/skills" "$PLUGIN_ROOT/commands" \
    "$PLUGIN_ROOT/hooks" "$PLUGIN_ROOT/bin"
  # precommitCommand hits are D58's cleanup, not discovery keys.
  hits=$(printf '%s\n' "$output" | grep -v 'precommitCommand' || true)
  [ -z "$hits" ]
}

# Each skill that runs a memory command names its bin/ name, the one the agent's
# PATH resolves, and no skill or script header still names the retired script
# path as the way to call it.
@test "distribution: skills name the bin/ commands (D70)" {
  grep -qE '(^|[^[:alnum:]:/-])gitlore-commit([^[:alnum:]-]|$)' "$PLUGIN_ROOT/skills/commit/SKILL.md"
  grep -qE '(^|[^[:alnum:]:/-])gitlore-commit([^[:alnum:]-]|$)' "$PLUGIN_ROOT/skills/memory-writing/SKILL.md"
  grep -qE '(^|[^[:alnum:]:/-])gitlore-commit([^[:alnum:]-]|$)' "$PLUGIN_ROOT/skills/resolve/SKILL.md"
  grep -qF '/gitlore:commit' "$PLUGIN_ROOT/skills/push/SKILL.md"
}

# D70: a summary passed with the call is judged at that moment, so the resolve
# retry passes the summary again, re-approved when the merge brought content it
# did not cover; the old bare retry is false.
@test "distribution: resolve's retry passes the summary again (D70)" {
  local skill="$PLUGIN_ROOT/skills/resolve/SKILL.md"
  run grep -e 'Do not pass the original summary again' -e 'no .-m. and no .-F.' -e 'PostToolBatch' "$skill"
  [ "$status" -eq 1 ]
  grep -qiE 'summary.*again|again.*summary' "$skill"
  grep -qiE 're-?approv' "$skill"
}

# The memory submodule may be mounted at another path: a skill or command that
# runs a command on, or opens, the store takes the path from the store line.
@test "distribution: store paths in skills and commands come from the store line, not memory/" {
  for f in skills/recall/SKILL.md skills/merge/SKILL.md skills/memory-writing/SKILL.md commands/index-audit.md; do
    grep -qF 'gitlore: the memory store is at' "$PLUGIN_ROOT/$f"
  done
  # shellcheck disable=SC2016  # the backticks are grep pattern text, not a command substitution
  run grep -nE 'git -C memory|(wc( -[lc]+)+|awk .*|<) memory/MEMORY|prefix it with `memory/`|under `memory/` \(or' \
    "$PLUGIN_ROOT/skills/recall/SKILL.md" "$PLUGIN_ROOT/skills/merge/SKILL.md" \
    "$PLUGIN_ROOT/skills/memory-writing/SKILL.md" "$PLUGIN_ROOT/commands/index-audit.md"
  [ "$status" -eq 1 ]
}

# D103: the wiring contract the installing agent works from.
@test "the install command states the wiring contract: the gate command, and the verifier by plugin path" {
  cmd="$PLUGIN_ROOT/commands/install.md"
  # shellcheck disable=SC2016  # literal text the command file holds
  grep -qF '"$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"' "$cmd"
  # shellcheck disable=SC2016  # CC expands the variable, not this test
  grep -qF '"${CLAUDE_PLUGIN_ROOT}/bin/gitlore-verify-hook"' "$cmd"
  [ -x "$PLUGIN_ROOT/bin/gitlore-verify-hook" ]
}
