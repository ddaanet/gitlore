#!/usr/bin/env bats
# The PyYAML merge in wire-lefthook.sh and wire-overcommit.sh (D102): a key
# written with no value, and the user's key order.
bats_require_minimum_version 1.5.0

load helpers/setup

WIRE_LEFTHOOK="$PLUGIN_ROOT/scripts/hook-manager/wire-lefthook.sh"
WIRE_OVERCOMMIT="$PLUGIN_ROOT/scripts/hook-manager/wire-overcommit.sh"

setup() { setup_tmp_repo; }
teardown() { teardown_tmp_repo; }

@test "wire-lefthook merges into an empty pre-push key" {
  printf 'pre-push:\n' > lefthook.yml
  run bash "$WIRE_LEFTHOOK"
  [ "$status" -eq 0 ]
  grep -q 'gitlore-pre-push' lefthook.yml
}

@test "wire-lefthook merges into an empty pre-push commands key" {
  printf 'pre-push:\n  commands:\n' > lefthook.yml
  run bash "$WIRE_LEFTHOOK"
  [ "$status" -eq 0 ]
  grep -q 'gitlore-pre-push' lefthook.yml
}

@test "wire-lefthook keeps the config's key order" {
  cat > lefthook.yml <<'EOF'
skip_output:
  - meta
pre-commit:
  commands:
    eslint:
      run: eslint {staged_files}
EOF
  bash "$WIRE_LEFTHOOK"
  [ "$(grep -E '^[a-z_-]+:' lefthook.yml | tr '\n' ' ')" = "skip_output: pre-commit: pre-push: " ]
}

@test "wire-overcommit merges into an empty PrePush key" {
  printf 'PrePush:\n' > .overcommit.yml
  run bash "$WIRE_OVERCOMMIT"
  [ "$status" -eq 0 ]
  grep -q 'gitlore-pre-push' .overcommit.yml
}

@test "wire-overcommit keeps the config's key order" {
  cat > .overcommit.yml <<'EOF'
PreCommit:
  RuboCop:
    enabled: true
CommitMsg:
  TextWidth:
    enabled: true
EOF
  bash "$WIRE_OVERCOMMIT"
  [ "$(grep -E '^[A-Za-z]+:' .overcommit.yml | tr '\n' ' ')" = "PreCommit: CommitMsg: PrePush: " ]
}
