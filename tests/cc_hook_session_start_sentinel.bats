#!/usr/bin/env bats
# The hook-wiring sentinel's empty-first-line arm: a notice on systemMessage,
# since stderr reaches nobody on exit 0 (D14), and none of the retired "replay"
# wording.
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/divergence-fixtures
load helpers/cc-hook-session-start

@test "an empty sentinel line gets a systemMessage notice, not stderr" {
  make_parent_with_memory
  enable_gitlore
  printf '\n' > .claude/gitlore-hook-setup
  run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  jq -e '.systemMessage // "" | contains(".claude/gitlore-hook-setup has an empty first line")' <<<"$output"
  jq -e '.systemMessage // "" | contains("replay") | not' <<<"$output"
  [[ "$stderr" != *"sentinel"* ]]
}

# The `direct` sentinel reaches wire-direct.sh, which retires the managed
# pre-commit shim an earlier gitlore wrote. Fails when SessionStart exits before
# the sentinel block, or the sentinel arm stops calling wire-direct.sh.
@test "a SessionStart under sentinel 'direct' removes a managed pre-commit shim" {
  make_parent_with_memory
  enable_gitlore
  printf 'direct\n' > .claude/gitlore-hook-setup
  # shellcheck disable=SC2016  # the shim text is literal; git expands it at hook time
  printf '#!/usr/bin/env sh\n# gitlore: managed\nexec "$(git rev-parse --git-common-dir)/gitlore-pre-commit" "$@"\n' > .git/hooks/pre-commit
  chmod +x .git/hooks/pre-commit
  # The shim is the 102 bytes the survey recorded: the fixture is the real one.
  [ "$(wc -c < .git/hooks/pre-commit | tr -d ' ')" -eq 102 ]
  run --separate-stderr bash "$SESSION_START" <<<'{}'
  [ "$status" -eq 0 ]
  # The hook reached its JSON, so the shim's absence is not an early exit.
  jq -e '.hookSpecificOutput.additionalContext' <<<"$output" >/dev/null
  [ ! -e .git/hooks/pre-commit ]
  [ -x .git/hooks/pre-push ]
}
