#!/usr/bin/env bats

# shellcheck source=tests/helpers/run-asserts.bash
source "$BATS_TEST_DIRNAME/../../helpers/run-asserts.bash"

EVAL_LIB_DIR="$BATS_TEST_DIRNAME"
export EVAL_LIB_DIR

setup() {
  # shellcheck disable=SC1091  # dynamic path resolved at runtime; not followable here
  source "$EVAL_LIB_DIR/setup.sh"
}

teardown() {
  teardown_eval_repo
}

@test "setup_eval_repo creates EVAL_REPO with memory/MEMORY.md containing initial content" {
  setup_eval_repo "# Initial Memory"
  [ -f "$EVAL_REPO/memory/MEMORY.md" ]
  assert_grep "# Initial Memory" "$EVAL_REPO/memory/MEMORY.md"
}

@test "setup_eval_repo appends the plugin bin to PATH, last, so gitlore-commit resolves" {
  setup_eval_repo "# Memory"
  [ "${PATH##*:}" = "$PLUGIN_ROOT/bin" ]
  [ -x "$PLUGIN_ROOT/bin/gitlore-commit" ]
}

@test "setup_eval_repo copies the commit skill in as the project skill the eval names commit" {
  setup_eval_repo "# Memory"
  [ -f "$EVAL_REPO/.claude/skills/commit/SKILL.md" ]
}

@test "setup_eval_repo creates at least one memory commit" {
  setup_eval_repo "# Memory"
  run git -C "$EVAL_REPO/memory" log --oneline
  assert_ok
  [ "${#lines[@]}" -ge 1 ]
}

@test "teardown_eval_repo removes EVAL_REPO" {
  setup_eval_repo "# Memory"
  local repo="$EVAL_REPO"
  teardown_eval_repo
  [ ! -d "$repo" ]
}

# The agent's git status must not open with `M memory`: arm C's agent went to
# `git diff memory` on it instead of the task.
@test "commit_eval_parent leaves no uncommitted memory gitlink after a fixture that commits in memory" {
  setup_eval_repo "# Memory"
  [ -n "$(git -C "$EVAL_REPO" status --porcelain --untracked-files=no)" ]
  ( cd "$EVAL_REPO" && bash "$BATS_TEST_DIRNAME/../setups/recall-corpus.sh" )
  commit_eval_parent
  [ -z "$(git -C "$EVAL_REPO" status --porcelain --untracked-files=no)" ]
  [ "$(git -C "$EVAL_REPO" rev-parse HEAD:memory)" = "$(git -C "$EVAL_REPO/memory" rev-parse HEAD)" ]
}

@test "commit_eval_parent is a no-op on a clean parent" {
  setup_eval_repo "# Memory"
  commit_eval_parent
  head=$(git -C "$EVAL_REPO" rev-parse HEAD)
  commit_eval_parent
  [ "$(git -C "$EVAL_REPO" rev-parse HEAD)" = "$head" ]
}

@test "strip_gitlore_view removes hooks, every settings key, skills and commands, and commits it" {
  setup_eval_repo "# Memory"
  jq -e '.hooks and .gitlore' "$EVAL_REPO/.claude/settings.json" >/dev/null
  commit_eval_parent
  strip_gitlore_view
  [ "$(jq -c . "$EVAL_REPO/.claude/settings.json")" = "{}" ]
  [ ! -e "$EVAL_REPO/.claude/skills" ]
  [ ! -e "$EVAL_REPO/.claude/commands" ]
  [ -z "$(git -C "$EVAL_REPO" status --porcelain --untracked-files=no)" ]
}

@test "strip_gitlore_view leaves the memory store, its content and its tiers" {
  setup_eval_repo "# Memory"
  ( cd "$EVAL_REPO" && bash "$BATS_TEST_DIRNAME/../setups/recall-corpus.sh" )
  commit_eval_parent
  before=$(git -C "$EVAL_REPO/memory" rev-parse HEAD)
  strip_gitlore_view
  [ "$(git -C "$EVAL_REPO/memory" rev-parse HEAD)" = "$before" ]
  [ -e "$EVAL_REPO/memory/acme/.git" ]
  assert_grep "ORBITAL-PANGOLIN-4471" "$EVAL_REPO/memory/acme/reference_deploy_lock.md"
  assert_grep "(acme/reference_deploy_lock.md)" "$EVAL_REPO/memory/MEMORY.md"
}

@test "eval_path_without_gitlore drops every entry holding an executable gitlore-* file and keeps the rest, spaces included" {
  local p="$BATS_TEST_TMPDIR"
  mkdir -p "$p/plug in/bin" "$p/other/bin" "$p/plain dir" "$p/inert"
  : > "$p/plug in/bin/gitlore-commit"; chmod +x "$p/plug in/bin/gitlore-commit"
  : > "$p/other/bin/gitlore-recall"; chmod +x "$p/other/bin/gitlore-recall"
  : > "$p/plain dir/tool"; chmod +x "$p/plain dir/tool"
  : > "$p/inert/gitlore-note"   # not executable
  # shellcheck disable=SC2016  # $1 belongs to the inner shell
  run env PATH="/usr/bin:$p/plug in/bin:$p/plain dir:$p/other/bin/:$p/inert:$p/missing:/bin" \
    "$BASH" -c 'source "$1/setup.sh"; eval_path_without_gitlore' _ "$BATS_TEST_DIRNAME"
  [ "$status" -eq 0 ]
  [ "$output" = "/usr/bin:$p/plain dir:$p/inert:$p/missing:/bin" ]
}

@test "eval_path_without_gitlore drops the plugin bin and leaves the caller's PATH alone" {
  setup_eval_repo "# Memory"
  before="$PATH"
  stripped=$(eval_path_without_gitlore)
  [ "$PATH" = "$before" ]
  [[ ":$before:" == *":$PLUGIN_ROOT/bin:"* ]]
  [[ ":$stripped:" != *":$PLUGIN_ROOT/bin:"* ]]
}

@test "setup and strip commits carry neutral messages, and the strip removes the install's other files" {
  setup_eval_repo "# Memory"
  [ -e "$EVAL_REPO/.gitlore" ] && [ -e "$EVAL_REPO/.envrc" ] && [ -e "$EVAL_REPO/.claude/gitlore-hook-setup" ]
  commit_eval_parent
  strip_gitlore_view
  [ ! -e "$EVAL_REPO/.gitlore" ]
  [ ! -e "$EVAL_REPO/.envrc" ]
  [ ! -e "$EVAL_REPO/.claude/gitlore-hook-setup" ]
  [ ! -f "$EVAL_REPO/.gitignore" ] || run ! grep -qxF '.claude/settings.local.json' "$EVAL_REPO/.gitignore"
  [ -z "$(git -C "$EVAL_REPO" status --porcelain --untracked-files=no)" ]
  run git -C "$EVAL_REPO" log --format=%s
  [[ "$output" != *[Gg]itlore* ]]
  # .gitmodules stays: it is the data.
  [ -f "$EVAL_REPO/.gitmodules" ]
}
