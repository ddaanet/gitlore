#!/usr/bin/env bats
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/divergence-fixtures
load helpers/cc-hook-session-start

# What "no-op" means here, asserted as one thing so every negative below says
# it. settings.local.json is NOT it: D10 forbids writing that file on the
# enabled path too, so its absence is true either way and pins nothing. The
# config keys, the wrappers and the stdout JSON are what the enabled path
# produces, and a no-op is their absence.
assert_session_start_did_nothing() {
  [ "$status" -eq 0 ]
  [ -z "$output" ]                                  # no JSON on the CC channel
  run git config --get gitlore.hooksDir
  [ "$status" -ne 0 ]
  [ ! -e .git/gitlore-pre-push ]
}

@test "no-op when there is no settings.json at all" {
  make_parent_with_memory
  run --separate-stderr bash "$SESSION_START"
  assert_session_start_did_nothing
}

@test "no-op when gitlore.enabled is false" {
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":false}}\n' > .claude/settings.json
  run --separate-stderr bash "$SESSION_START"
  assert_session_start_did_nothing
}

@test "a malformed settings.json no-ops but says why on the user-visible channel" {
  # Why the file-existence guard is separate from the jq read rather than folded
  # into a `2>/dev/null`: absent is the ordinary not-a-gitlore-repo case, but
  # unparseable is a fault. `enabled=$(jq ... || echo false)` used to swallow
  # jq's complaint into "false", downgrading a real fault to silent
  # "gitlore disabled" — jq's own parse error still reached stderr, but
  # SessionStart's stderr is invisible to the user outside --verbose (the
  # comment above `exec 3>&1 1>&2` below), so nowhere the user actually looks
  # said anything was wrong.
  make_parent_with_memory
  mkdir -p .claude
  printf 'this is not json\n' > .claude/settings.json
  run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  hook_output="$output"   # `run` below would otherwise overwrite it
  run git config --get gitlore.hooksDir
  [ "$status" -ne 0 ]
  [ ! -e .git/gitlore-pre-push ]
  # The user-visible channel: SessionStart's own JSON systemMessage, not stderr.
  [[ "$(printf '%s' "$hook_output" | jq -r '.systemMessage')" == *"could not be parsed"* ]]
}

@test "no-op when .gitmodules has no gitlore-memory entry" {
  mkdir .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  run --separate-stderr bash "$SESSION_START"
  assert_session_start_did_nothing
}

@test "does not write settings.local.json (D10); sets hooksDir and emits wrappers" {
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  run bash "$SESSION_START"
  [ "$status" -eq 0 ]
  [ ! -f .claude/settings.local.json ]
  [ "$(git config gitlore.hooksDir)" = "$CLAUDE_PLUGIN_ROOT/scripts/git-hooks" ]
  [ -x .git/gitlore-pre-push ]
}

@test "a SessionStart deletes a gitlore-pre-commit stub an earlier version left" {
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  printf '#!/usr/bin/env sh\nexit 0\n' > .git/gitlore-pre-commit
  chmod +x .git/gitlore-pre-commit
  run bash "$SESSION_START"
  [ "$status" -eq 0 ]
  [ ! -e .git/gitlore-pre-commit ]
  [ -x .git/gitlore-pre-push ]
}

@test "a SessionStart keeps the gitlore-pre-commit stub while a pre-commit hook names it" {
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  printf '#!/usr/bin/env sh\nexit 0\n' > .git/gitlore-pre-commit
  chmod +x .git/gitlore-pre-commit
  # shellcheck disable=SC2016  # the line is literal; the hook expands it when it runs
  printf '#!/usr/bin/env sh\nexec "$(git rev-parse --git-common-dir)/gitlore-pre-commit" "$@"\n' > .git/hooks/pre-commit
  chmod +x .git/hooks/pre-commit
  run bash "$SESSION_START"
  [ "$status" -eq 0 ]
  [ -x .git/gitlore-pre-commit ]
}

# D70: the entry points are plugin bin/ names; SessionStart pins no discovery
# key for them and no approval-clause file key (gitlore.hooksDir stays, above).
@test "pins no discovery key and no approval-clause key" {
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  run bash "$SESSION_START"
  [ "$status" -eq 0 ]
  [ -n "$(git config gitlore.hooksDir)" ]
  run git config --local --get-regexp '^gitlore\.(commit|push|merge)command$|^gitlore\.memoryapprovalclausefile$'
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "emits launcher-guard JSON on stdout when GITLORE_LAUNCHED is unset" {
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  unset GITLORE_LAUNCHED
  run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  echo "$output" | jq -e '.systemMessage | test("direnv allow")'
  echo "$output" | jq -e '.hookSpecificOutput.hookEventName == "SessionStart"'
  echo "$output" | jq -e '.hookSpecificOutput.additionalContext | test("GITLORE_LAUNCHED")'
  # The no-direnv remedy is a command that exists: /gitlore:install.
  for channel in .systemMessage .hookSpecificOutput.additionalContext; do
    echo "$output" | jq -e "$channel | test(\"'/gitlore:install'\")"
    echo "$output" | jq -e "$channel | test(\"install-launcher\") | not"
    # A launch with the user's own --settings, plain or Remote Control, lands here
    # too, and direnv is not its cure.
    echo "$output" | jq -e "$channel | test(\"claude remote-control\") and test(\"without --settings\")"
    echo "$output" | jq -e "$channel | test(\"own --settings|--settings of your own\")"
  done
  # The prohibition stays, with D10's reason: an absolute path, fixed at launch.
  echo "$output" | jq -e '.hookSpecificOutput.additionalContext
    | test("Do NOT write autoMemoryDirectory to any settings file") and test("absolute path") and (test("tier is ignored") | not)'
}

@test "clean launched session: success confirmation on systemMessage, no launcher warning (D14)" {
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  # D14 always-confirm: a clean start rides a success confirmation on systemMessage:
  # the session line listing memory in sync, which replaces the old ready line...
  assert_memory_in_sync "$output"
  # ...and it is NOT the launcher warning (shim ran).
  echo "$output" | jq -e '.systemMessage | test("direnv allow") | not'
  # The standing commit-protocol orientation (Fix B) is always present.
  echo "$output" | jq -e '.hookSpecificOutput.additionalContext | test("memory submodule")'
  # A store WITH a root index gets no repair and no repair notice.
  echo "$output" | jq -e '.systemMessage | test("no root MEMORY.md") | not'
  [ -z "$(git -C memory status --porcelain)" ]
}

@test "a store with no root MEMORY.md gets the scaffold as a dirty file, and says so (D14)" {
  # An install seeded from an auto-memory dir that existed but held nothing
  # used to commit an empty tree: no root index for a tier to compose into,
  # nothing for a merge continuation to stage. Every path downstream assumes
  # the scaffold exists, so SessionStart writes it back — as an uncommitted
  # file the next FR11 commit reviews, never as a commit of its own.
  make_parent_with_memory
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  # Live and the detached HEAD both lack the index, so the ff-merge has nothing
  # to restore it from and the working tree is clean before the hook runs.
  git -C memory rm -q MEMORY.md
  git -C memory -c user.email=t@t -c user.name=t commit -q -m "no index"
  git -C memory update-ref refs/heads/live HEAD
  before=$(git -C memory rev-parse HEAD)
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  [ "$(head -1 memory/MEMORY.md)" = "# Memory Index" ]
  # Untracked, not committed: HEAD did not move, and status reports the file.
  [ "$(git -C memory rev-parse HEAD)" = "$before" ]
  [ "$(git -C memory status --porcelain -- MEMORY.md)" = "?? MEMORY.md" ]
  echo "$output" | jq -e '.systemMessage | test("no root MEMORY.md")'
  assert_memory_in_sync "$output"
}

@test "leaves memory HEAD on the named branch it arrives on" {
  # SessionStart moves no module: a memory worktree attached to a branch stays
  # attached, at the same commit. A store attached to a branch breaks a
  # precondition and gets no handling; init-submodule and add-tier both detach.
  make_parent_with_memory
  (cd memory && git checkout -q -b legacy-branch)
  before=$(git -C memory rev-parse HEAD)
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  run bash "$SESSION_START"
  [ "$status" -eq 0 ]
  [ "$(git -C memory symbolic-ref -q --short HEAD)" = "legacy-branch" ]
  [ "$(git -C memory rev-parse HEAD)" = "$before" ]
}

@test "parent branch named 'live' is no longer a collision" {
  # The old model named memory's working branch after the parent branch, so a
  # parent on 'live' collided with the memory trunk. Detached HEADs cannot.
  make_parent_with_memory
  git checkout -q -b live
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  echo "$output" | jq -e '.systemMessage | test("collides|rename"; "i")' && return 1
  assert_memory_in_sync "$output"
}

@test "dangling index pointers: one capped systemMessage + a capped additionalContext (D14)" {
  make_parent_with_memory
  # Seven root pointers whose target files do not exist — a dangling report
  # longer than the 5-line cap. It must arrive as ONE notice that lists five and
  # counts the rest, on BOTH the user channel (systemMessage) and the agent
  # channel (additionalContext), never the full flood the raw report would be.
  for i in 1 2 3 4 5 6 7; do
    printf -- '- [missing %s](gone_%s.md) — a hook\n' "$i" "$i" >> memory/MEMORY.md
  done
  mkdir -p .claude
  printf '{"gitlore":{"enabled":true}}\n' > .claude/settings.json
  GITLORE_LAUNCHED=1 run --separate-stderr bash "$SESSION_START"
  [ "$status" -eq 0 ]
  # systemMessage: names the count, lists exactly five targets, summarizes the rest.
  echo "$output" | jq -e '.systemMessage | test("points at 7 missing files")'
  echo "$output" | jq -e '.systemMessage | test("… and 2 more")'
  [ "$(echo "$output" | jq -r '.systemMessage' | grep -c 'names no file')" -eq 5 ]
  # additionalContext: the agent is told the index is stale — also capped, so the
  # always-loaded index it is about to trust is not silently believed.
  echo "$output" | jq -e '.hookSpecificOutput.additionalContext | test("STALE")'
  echo "$output" | jq -e '.hookSpecificOutput.additionalContext | test("… and 2 more")'
  [ "$(echo "$output" | jq -r '.hookSpecificOutput.additionalContext' | grep -c 'names no file')" -eq 5 ]
}

@test "creates the memory worktree detached at live in a linked (CC-created) worktree" {
  make_parent_with_memory
  WT="$TMP_REPO-wt"
  git worktree add -q -b feat-x "$WT" >/dev/null 2>&1
  # git populates the gitlink dir but does not check out the submodule:
  [ ! -e "$WT/memory/.git" ]
  mkdir -p "$WT/.claude"
  printf '{"gitlore":{"enabled":true}}\n' > "$WT/.claude/settings.json"

  CLAUDE_PROJECT_DIR="$WT" GITLORE_LAUNCHED=1 run bash "$SESSION_START"
  [ "$status" -eq 0 ]
  [ -e "$WT/memory/.git" ]
  # Detached at live — the reason one memory gitdir can serve many parent
  # worktrees at once (a named branch could only be checked out in one).
  run git -C "$WT/memory" symbolic-ref -q HEAD
  [ "$status" -ne 0 ]
  [ "$(git -C "$WT/memory" rev-parse HEAD)" = "$(git -C "$WT/memory" rev-parse live)" ]
}
