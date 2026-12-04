#!/usr/bin/env bats
# $stderr is populated by bats `run --separate-stderr`; shellcheck cannot see it.
# Each @test is its own subshell, so SC2030/SC2031 are false positives here.
# shellcheck disable=SC2154,SC2030,SC2031
bats_require_minimum_version 1.5.0

# The install's migration of a pre-existing Claude Code auto-memory dir, split
# from install_run.bats; each test points HOME at its own fake home.

load helpers/setup
load helpers/gh-mock
load helpers/mask-exclude

RUN_INSTALL="$PLUGIN_ROOT/scripts/install/run.sh"

setup() {
  setup_tmp_repo
  isolate_home
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  install_gh_mock
  export GH_MOCK_STDOUT_API_USER="alice"
  export GH_MOCK_REMOTE_URL="$TMP_REPO/.fake-gh-remote.git"
  git init -q --bare "$GH_MOCK_REMOTE_URL"
}
teardown() { teardown_tmp_repo; }

@test "install migrates pre-existing CC auto-memory at the mangled path" {
  fake_home="$TMP_REPO/.fake-home"
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  mkdir -p "$fake_home/.claude/projects/$encoded/memory"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$fake_home/.gitconfig"
  printf 'User is a senior engineer working on distributed systems.\n' > "$fake_home/.claude/projects/$encoded/memory/MEMORY.md"
  printf 'fact\n' > "$fake_home/.claude/projects/$encoded/memory/user_role.md"

  run env HOME="$fake_home" bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  # The announcement commands/install.md keys its review step on: without it,
  # an install that seeded real facts is indistinguishable from a scaffold.
  [[ "$output" == *"migrated auto-memory from"* ]]
  [ -f memory/MEMORY.md ]
  grep -q "senior engineer" memory/MEMORY.md
  [ -f memory/user_role.md ]
  # migrated content removed from source, replaced by a stub MEMORY.md
  src="$fake_home/.claude/projects/$encoded/memory"
  [ ! -f "$src/user_role.md" ]
  run grep -q "senior engineer" "$src/MEMORY.md"
  [ "$status" -ne 0 ]
  # backticks are literal text in the stub; single quotes are intentional.
  # shellcheck disable=SC2016
  grep -q 'migrated in-tree by `/gitlore:install`' "$src/MEMORY.md"
}

@test "install migrates auto-memory from under the key of an accented path" {
  # Claude Code keys é (U+00E9) and the emoji U+1F600 on one and two dashes.
  repo="$BATS_TEST_TMPDIR/jos$(printf '\303\251') p$(printf '\360\237\230\200')"
  fake_home="$BATS_TEST_TMPDIR/accent home"
  git init -q -b main "$repo"
  cd "$repo"
  repo=$(pwd -P)
  # The directory above the repo is ASCII; the key's tail is written out by hand.
  expected="$(printf '%s' "${repo%/*}" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')-jos--p--"
  src="$fake_home/.claude/projects/$expected/memory"
  mkdir -p "$src"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$fake_home/.gitconfig"
  printf 'User prefers terse answers.\n' > "$src/MEMORY.md"
  printf 'fact\n' > "$src/user_role.md"

  run env HOME="$fake_home" bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  [[ "$output" == *"migrated auto-memory from"* ]]
  [ -f memory/user_role.md ]
  grep -q "terse answers" memory/MEMORY.md
}

@test "install leaves no stub when there was no auto-memory to migrate" {
  fake_home="$TMP_REPO/.fake-home"
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  mkdir -p "$fake_home"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$fake_home/.gitconfig"

  # No ~/.claude/projects/<encoded>/memory exists. Install must NOT fabricate a
  # stub dir under the user's real home — there was nothing to migrate.
  HOME="$fake_home" bash "$RUN_INSTALL" memory
  [ ! -d "$fake_home/.claude/projects/$encoded/memory" ]
}

@test "install seeds the scaffold when the auto-memory dir exists but is empty" {
  fake_home="$TMP_REPO/.fake-home"
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  # Dir exists (e.g. from a prior failed install) but holds nothing. There is
  # no memory to migrate, so this is the scaffold branch: a store seeded from
  # an empty dir has no root index, and every later compose and merge path
  # assumes one — the continuation used to die on `add -- MEMORY.md` there.
  src="$fake_home/.claude/projects/$encoded/memory"
  mkdir -p "$src"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$fake_home/.gitconfig"

  run env HOME="$fake_home" bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  # Scaffolded, so there is nothing for the review step to hold against the
  # skill — and no announcement to trigger it.
  [[ "$output" != *"migrated auto-memory from"* ]]
  grep -qx '# Memory Index' memory/MEMORY.md
  git -C memory cat-file -e HEAD:MEMORY.md
  # The breadcrumb still lands, so a shimless session finds it rather than
  # writing into the empty dir; nothing was migrated, so it is not announced.
  # shellcheck disable=SC2016  # backticks are literal text in the stub
  grep -q 'migrated in-tree by `/gitlore:install`' "$src/MEMORY.md"
}

@test "install scaffolds the root index when the migrated auto-memory carried none" {
  # An auto-memory dir holding facts but no MEMORY.md — a session interrupted
  # before Claude Code wrote the index, or a dir whose index was deleted. The
  # emptiness guard passes it to the copy, and the copy brings no index: every
  # later compose, check and merge path keys on a file that would not be there.
  fake_home="$TMP_REPO/.fake-home"
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  src="$fake_home/.claude/projects/$encoded/memory"
  mkdir -p "$src"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$fake_home/.gitconfig"
  printf 'fact\n' > "$src/user_role.md"

  run env HOME="$fake_home" bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  # The facts migrated, and the announcement still fires: this is the migration
  # branch with a scaffold added, not a fall-through to the scaffold branch.
  [[ "$output" == *"migrated auto-memory from"* ]]
  [ -f memory/user_role.md ]
  grep -qx '# Memory Index' memory/MEMORY.md
  git -C memory cat-file -e HEAD:MEMORY.md
}

@test "install tracks the root dot-entries it migrates and then writes the mask exclude" {
  fake_home="$TMP_REPO/.fake-home"
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  src="$fake_home/.claude/projects/$encoded/memory"
  mkdir -p "$src/.archive"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$fake_home/.gitconfig"
  printf '# Memory Index\n' > "$src/MEMORY.md"
  printf 'note\n' > "$src/.notes.md"
  printf 'old\n' > "$src/.archive/old.md"

  run env HOME="$fake_home" bash "$RUN_INSTALL" memory
  [ "$status" -eq 0 ]
  run git -C memory ls-files
  [ "$status" -eq 0 ]
  [[ "$output" == *".notes.md"* ]]
  [[ "$output" == *".archive/old.md"* ]]
  [[ "$output" == *"MEMORY.md"* ]]
  exclude=$(exclude_of memory)
  grep -Fqx '# gitlore: root dot-entries are sandbox masks; a store commits only the four named below' "$exclude"
}

@test "install migration stub is idempotent across re-runs" {
  fake_home="$TMP_REPO/.fake-home"
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  src="$fake_home/.claude/projects/$encoded/memory"
  stub="$src/MEMORY.md"
  mkdir -p "$src"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$fake_home/.gitconfig"
  printf 'some migrated fact\n' > "$stub"

  HOME="$fake_home" bash "$RUN_INSTALL" memory
  # backticks are literal text in the stub; single quotes are intentional.
  # shellcheck disable=SC2016
  grep -q 'migrated in-tree by `/gitlore:install`' "$stub"
  mtime1=$(stat -c '%Y' "$stub" 2>/dev/null || stat -f '%m' "$stub")
  HOME="$fake_home" bash "$RUN_INSTALL" memory
  mtime2=$(stat -c '%Y' "$stub" 2>/dev/null || stat -f '%m' "$stub")
  # second run recognizes the existing stub and leaves it untouched
  [ "$mtime1" = "$mtime2" ]
}

@test "a re-run leaves auto-memory that has content byte-identical and claims nothing about it" {
  export HOME="$BATS_TEST_TMPDIR/fake home"
  mkdir -p "$HOME"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$HOME/.gitconfig"
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  project="$HOME/.claude/projects/$encoded"
  src="$project/memory"
  bash "$RUN_INSTALL" memory local
  [ ! -e "$src" ]

  # Facts with no note, then facts beside one.
  mkdir -p "$src/sub dir"
  printf 'index\n' > "$src/MEMORY.md"
  printf 'fact\n' > "$src/sub dir/a fact.md"
  for note in without with; do
    if [ "$note" = with ]; then gitlore_migration_note > "$src/MEMORY.md"; fi
    before=$(cd "$project" && find . -type f -exec cksum {} + | LC_ALL=C sort)
    run bash "$RUN_INSTALL" memory local
    [ "$status" -eq 0 ]
    [ "$(cd "$project" && find . -type f -exec cksum {} + | LC_ALL=C sort)" = "$before" ]
    [[ "$output" == *"install complete"* ]] || false
    [[ "$output" != *"$src"* ]] || false
    [ ! -e "memory/sub dir" ]
  done
}

@test "a re-run leaves the note in an empty auto-memory dir" {
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  src="$HOME/.claude/projects/$encoded/memory"
  bash "$RUN_INSTALL" memory local
  mkdir -p "$src"
  run bash "$RUN_INSTALL" memory local
  [ "$status" -eq 0 ]
  [ "$(cat "$src/MEMORY.md")" = "$(gitlore_migration_note)" ]
}

@test "install seeds the scaffold, not the migration stub, when the source is an already-migrated stub" {
  fake_home="$TMP_REPO/.fake-home"
  encoded=$(printf '%s' "$TMP_REPO" | LC_ALL=C sed 's/[^A-Za-z0-9]/-/g')
  src="$fake_home/.claude/projects/$encoded/memory"
  mkdir -p "$src"
  printf '[user]\n\tname = Test\n\temail = test@example.com\n' > "$fake_home/.gitconfig"
  # A prior install/run left the migration breadcrumb at the source. It is NOT
  # real memory — install must fall through to the scaffold, never seed the
  # submodule with "Do not add memory here".
  cat > "$src/MEMORY.md" <<'EOF'
# Memory migrated in-tree

This project's auto-memory was migrated in-tree by `/gitlore:install`. It now
lives in the `gitlore-memory` submodule, versioned in git alongside the code.

Do not add memory here.
EOF

  HOME="$fake_home" bash "$RUN_INSTALL" memory
  [ -f memory/MEMORY.md ]
  grep -q '# Memory Index' memory/MEMORY.md
  run grep -q 'migrated in-tree' memory/MEMORY.md
  [ "$status" -ne 0 ]
  run grep -q 'Do not add memory here' memory/MEMORY.md
  [ "$status" -ne 0 ]
}
