#!/usr/bin/env bash
# The sandbox-mask exclude (D89): where a store's info/exclude lives, and
# whether it hides root masks.

# The absolute path of the exclude file of the store at $1.
exclude_of() {
  git -C "$1" rev-parse --path-format=absolute --git-path info/exclude
}

# Assert the store at $1 has its exclude at $2 and ignores root sandbox masks:
# planted masks leave its status clean, and the block's own line is in the file.
assert_store_ignores_masks() {
  local exclude
  exclude=$(exclude_of "$1")
  [ "$exclude" = "$2" ]
  mkdir -p "$1/.claude"
  : > "$1/.mcp.json"
  : > "$1/.claude/settings.json"
  [ -z "$(git -C "$1" status --porcelain)" ]
  # The block's own line is what ignores them.
  grep -Fqx -- '/.*' "$exclude"
}
