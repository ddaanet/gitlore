#!/usr/bin/env bats
# D89: SessionStart writes the sandbox-mask block into the local exclude file
# of memory/ and of each mounted tier, the file `git rev-parse --git-path
# info/exclude` names. The block ignores root dot-entries but the four a store
# commits; a rerun writes nothing, and the lines the file already holds stay.
#
# $output and $status are bats' captures; shellcheck cannot see them.
# shellcheck disable=SC2154
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/cc-hook-session-start

# The block as the contract spells it, independent of the lib's constant.
BLOCK='# gitlore: root dot-entries are sandbox masks; a store commits only the four named below
/.*
!/.gitlore-tiers
!/.gitmodules
!/.gitignore
!/.gitattributes'

start_session() {
  enable_gitlore
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
}

# The absolute path of the exclude file of the store at $1.
exclude_of() {
  local p
  p=$(git -C "$1" rev-parse --git-path info/exclude)
  case "$p" in /*) printf '%s\n' "$p" ;; *) printf '%s/%s\n' "$1" "$p" ;; esac
}

# Exit 0 when the exclude file of the store at $1 holds the block once, its
# lines contiguous and in order.
has_block_once() {
  local f text
  f=$(exclude_of "$1")
  [ -f "$f" ] || return 1
  text=$(cat "$f")
  [[ "$text" == *"$BLOCK"* ]] || return 1
  [ "$(grep -cFx -- '/.*' "$f")" -eq 1 ]
}

@test "SessionStart writes the block into memory's and a mounted tier's exclude" {
  make_parent_with_memory
  mount_tier_at_live ddaanet
  start_session
  has_block_once memory
  has_block_once memory/ddaanet
  # Each store has its own file, under the parent's .git/modules/.
  [ "$(exclude_of memory)" != "$(exclude_of memory/ddaanet)" ]
  [[ "$(exclude_of memory/ddaanet)" == "$TMP_REPO/.git/modules/"* ]] || false
}

@test "a tier the session's own tier stage clones gets the block in that session" {
  make_parent_with_memory
  mount_tier_at_live ddaanet
  git -C memory submodule deinit -q -f ddaanet
  rm -rf "$(git -C memory rev-parse --absolute-git-dir)/modules/ddaanet"
  [ ! -e memory/ddaanet/.git ]
  # The tier stage's clone is a `file` transport child; allow it for the fixture.
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always
  start_session
  [ -e memory/ddaanet/.git ]
  has_block_once memory/ddaanet
}

@test "a second SessionStart leaves every exclude byte-identical" {
  make_parent_with_memory
  mount_tier_at_live ddaanet
  start_session
  has_block_once memory
  cp "$(exclude_of memory)" "$BATS_TEST_TMPDIR/memory.1"
  cp "$(exclude_of memory/ddaanet)" "$BATS_TEST_TMPDIR/tier.1"
  start_session
  cmp "$BATS_TEST_TMPDIR/memory.1" "$(exclude_of memory)"
  cmp "$BATS_TEST_TMPDIR/tier.1" "$(exclude_of memory/ddaanet)"
}

@test "the lines an exclude already holds stay, an unterminated last one included" {
  make_parent_with_memory
  local f
  f=$(exclude_of memory)
  mkdir -p "$(dirname "$f")"
  printf '# git ls-files --others --exclude-from=.git/info/exclude\n*.swp\nscratch/' > "$f"
  start_session
  has_block_once memory
  [ "$(cat "$f")" = "$(printf '# git ls-files --others --exclude-from=.git/info/exclude\n*.swp\nscratch/\n%s' "$BLOCK")" ]
  # The user's own pattern still works.
  : > memory/note.swp
  [ -z "$(git -C memory status --porcelain -- note.swp)" ]
}

@test "with the block, add -A takes the four store dotfiles, a fact and a nested dot-entry, and no mask" {
  make_parent_with_memory
  start_session
  has_block_once memory
  (
    cd memory
    printf 't\n' > .gitlore-tiers
    printf '[submodule "x"]\n' > .gitmodules
    printf 'tmp/\n' > .gitignore
    printf '*.md text\n' > .gitattributes
    printf 'n\n' > notes.md
    mkdir -p sub && printf 'h\n' > sub/.hidden
    mkdir -p .claude && : > .claude/settings.json && : > .mcp.json && : > .bashrc
    git add -A -- .
  )
  run git -C memory diff --cached --name-only
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' .gitattributes .gitignore .gitlore-tiers .gitmodules notes.md sub/.hidden)" ]
}

@test "a tier whose path holds a space gets the block" {
  make_parent_with_memory
  mount_tier_at_live "org tier"
  start_session
  has_block_once memory
  has_block_once "memory/org tier"
  : > "memory/org tier/.mcp.json"
  [ -z "$(git -C "memory/org tier" status --porcelain)" ]
}

@test "a store gitdir with no info/ directory, as one made without git's templates, gets the block" {
  make_parent_with_memory
  rm -rf "$(dirname "$(exclude_of memory)")"
  [ ! -e "$(exclude_of memory)" ]
  start_session
  has_block_once memory
}

# A scratch store with an in-tree .git directory inside the parent repository:
# git names its exclude `.git/info/exclude`, relative to the store.
make_dir_gitdir_store() {
  mkdir -p "$TMP_REPO/dirstore"
  git -C "$TMP_REPO/dirstore" init -q
}

@test "a store whose .git is a directory gets the block in its own exclude, not the caller's repository" {
  make_dir_gitdir_store
  [ "$(git -C dirstore rev-parse --git-path info/exclude)" = ".git/info/exclude" ]
  source "$PLUGIN_ROOT/scripts/lib/session-mask-exclude.sh"
  # The caller's cwd is the parent repository, not the store.
  gitlore_exclude_store_masks dirstore
  grep -Fqx -- "$GITLORE_MASK_EXCLUDE_MARKER" dirstore/.git/info/exclude
  [ -f .git/info/exclude ]
  run ! grep -Fqx -- "$GITLORE_MASK_EXCLUDE_MARKER" .git/info/exclude
}

@test "a directory with no .git inside a parent repository leaves the parent's exclude alone" {
  mkdir -p "$TMP_REPO/unchecked"
  mkdir -p .git/info
  : > .git/info/exclude
  source "$PLUGIN_ROOT/scripts/lib/session-mask-exclude.sh"
  gitlore_exclude_store_masks unchecked
  [ ! -s .git/info/exclude ]
  # Without the guard the call would make a gitdir of its own in the directory.
  [ ! -e unchecked/.git ]
}

@test "a tier path of .. in the store's .gitmodules writes no block into the parent repository" {
  make_parent_with_memory
  mount_tier_at_live ddaanet
  git config --file memory/.gitmodules submodule.escape.path ..
  start_session
  has_block_once memory/ddaanet
  [ -f .git/info/exclude ]
  run ! grep -Fqx -- "$(printf '%s' "$BLOCK" | head -n 1)" .git/info/exclude
}
