#!/usr/bin/env bash
# Shared fixtures for the check-docs-links suites: the throwaway repo each
# case plants docs/ and docs/references/ content into, and the planters that
# write the hub and a reference node.
# Planted file contents carry backticked spans and literal link syntax on
# purpose — they are fixtures for the checker to read, not expansions this
# suite wants.
# shellcheck disable=SC2016

CHECKER=
export CHECKER

setup() {
  setup_tmp_repo
  CHECKER="$PLUGIN_ROOT/tools/check-docs-links.py"
  mkdir -p docs/references
  plant_hub 'No decision yet.'
}
teardown() { teardown_tmp_repo; }

# The hub. Args are body lines appended after a fixed preamble.
plant_hub() {
  {
    printf '# gitlore Design Document\n\n'
    printf '## Design Decisions\n\n'
    printf '%s\n' "$@"
  } > docs/design.md
}

# A reference node. $1 = basename under docs/references/, rest are body lines.
plant_ref() {
  local name="$1"
  shift
  printf '%s\n' "$@" > "docs/references/$name"
}
