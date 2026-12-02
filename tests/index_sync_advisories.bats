#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031
# Routing-key advisories: the literal-token heuristic, frontmatter type
# lookup, the index size budget, and the post hook's advisory channel.

# `run` here takes flags (`!`, `--separate-stderr`), which bats honours
# only once the suite declares the version that introduced them.
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/index-sync

# shellcheck disable=SC1090
setup() { setup_tmp_repo; . "$SRC"; }
teardown() { teardown_tmp_repo; }

# --- routing-key advisories ---------------------------------------------------

# shellcheck disable=SC2016   # literal backticks/$VAR are the fixture text
@test "has_literal: accepts the token classes a real query would carry" {
  for h in 'a `backticked` span' 'pass --print to it' 'lives in scripts/lib' \
           'the .gitmodules file' 'see docs/design.md' 'when $TMPDIR is unset' \
           'set protocol.ext.allow=never' 'fixed in 2.47.3' \
           'clear GIT_INDEX_FILE first' 'the autoMemoryDirectory setting' \
           'CC freezes it' 'the FR11 gate'; do
    run gitlore_index_has_literal "$h"
    [ "$status" -eq 0 ] || { echo "missed literal in: $h"; return 1; }
  done
}

@test "has_literal: a prose hook carries none" {
  run ! gitlore_index_has_literal 'run new code on the real target the day it ships'
  run ! gitlore_index_has_literal 'current state, next steps, design doc location'
}

@test "has_literal: a hyphenated word is prose, not a flag" {
  # The whole point of splitting on whitespace: an ERE for `-x` with no portable
  # word boundary would match the tail of every hyphenated compound.
  run ! gitlore_index_has_literal 'a well-known model-dependent trade-off'
}

@test "has_literal: strips surrounding punctuation before classifying" {
  run gitlore_index_has_literal 'wraps it (--print), then exits'
  [ "$status" -eq 0 ]
  run ! gitlore_index_has_literal 'the index, the store; the pass.'
}

@test "frontmatter_type: reads the indented metadata form and ignores node_type" {
  printf -- '---\nname: a\nmetadata:\n  node_type: memory\n  type: reference\n---\nbody\n' > f.md
  run gitlore_frontmatter_type f.md
  [ "$output" = "reference" ]
}

@test "frontmatter_type: reads the older top-level form" {
  printf -- '---\nname: a\ntype: feedback\n---\nbody\n' > f.md
  run gitlore_frontmatter_type f.md
  [ "$output" = "feedback" ]
}

@test "frontmatter_type: fails when there is no type, and ignores the body" {
  printf -- '---\nname: a\n---\ntype: reference\n' > f.md
  run gitlore_frontmatter_type f.md
  [ "$status" -ne 0 ]
  [ -z "$output" ]
}

@test "index_budget_pct: floored percent of the byte budget" {
  printf '%0.sx' $(seq 1 512) > MEMORY.md      # 512 bytes, no trailing newline
  GITLORE_INDEX_BUDGET_BYTES=1024
  run gitlore_index_budget_pct MEMORY.md
  [ "$output" = "50" ]
}

# shellcheck disable=SC2016   # literal backticks/$VAR are the fixture text
@test "post: flags a reference line whose hook carries no trigger token" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  printf -- '---\nmetadata:\n  type: reference\n---\nbody\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — old hook with `code`\n' > "$stash"
  printf -- '- [A](a.md) — hidden scaffolding channel, model dependent\n' > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  [ "$status" -eq 0 ]
  json="$output"
  run jq -r '.hookSpecificOutput.additionalContext' <<<"$json"
  [[ "$output" == *"a.md"* ]]
  [[ "$output" == *"trigger"* ]]
  run jq -r '.systemMessage' <<<"$json"
  [[ "$output" == *"routing key"* ]]
}

@test "post: does NOT flag a prose hook on a feedback memory" {
  # A behavioural rule is found by topic, not by an error string; prose is
  # correct there. Type-conditioning is what keeps this check out of the way.
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  printf -- '---\nmetadata:\n  type: feedback\n---\nbody\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — old\n' > "$stash"
  printf -- '- [A](a.md) — run new code on the real target the day it ships\n' > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.hookSpecificOutput.additionalContext // ""' <<<"$output"
  [[ "$output" != *"trigger"* ]]
}

# shellcheck disable=SC2016   # literal backticks/$VAR are the fixture text
@test "post: does NOT flag a reference line that already carries a token" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  printf -- '---\nmetadata:\n  type: reference\n---\nbody\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — old\n' > "$stash"
  printf -- '- [A](a.md) — `git rev-parse --local-env-vars` clears them\n' > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.hookSpecificOutput.additionalContext // ""' <<<"$output"
  [[ "$output" != *"trigger"* ]]
}

# shellcheck disable=SC2016   # literal backticks/$VAR are the fixture text
@test "post: does NOT re-flag an UNCHANGED weak line" {
  # Advisories are diff-keyed like the sync: an old thin hook is not news every
  # time some other line is edited, or the channel becomes noise to scroll past.
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  printf -- '---\nmetadata:\n  type: reference\n---\nbody\n' > memory/a.md
  printf -- '---\nmetadata:\n  type: reference\n---\nbody\n' > memory/b.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — thin prose\n- [B](b.md) — old\n' > "$stash"
  printf -- '- [A](a.md) — thin prose\n- [B](b.md) — now `tokenised`\n' > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.hookSpecificOutput.additionalContext // ""' <<<"$output"
  # b.md IS flagged over the same fixture, in the same channel: without it the
  # absence of a.md is satisfied by the advisory never running at all.
  [[ "$output" == *"b.md"* ]]
  [[ "$output" != *"a.md"* ]]
}

@test "post: flags an ADDED weak line even though its authored description is kept" {
  # fill-if-empty declines to touch the frontmatter here, but the index line is
  # still the canonical routing key — so the advisory must not ride on the sync.
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  printf -- '---\ndescription: authored prose\nmetadata:\n  type: reference\n---\nbody\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '# Memory Index\n' > "$stash"
  printf -- '# Memory Index\n- [A](a.md) — hidden channel, model dependent\n' > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  json="$output"
  run grep '^description:' memory/a.md
  [ "$output" = 'description: authored prose' ]   # untouched, as before
  run jq -r '.hookSpecificOutput.additionalContext' <<<"$json"
  [[ "$output" == *"a.md"* ]]
  [[ "$output" == *"trigger"* ]]
}

@test "post: notes the size past the byte threshold, states pct and the hard limit only" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" GITLORE_INDEX_BUDGET_BYTES=200
  hook="$(printf '%0.sx' $(seq 1 190))"
  # frontmatter already matches the hook, so the routine sync stays silent
  # (no "replaced" bullets) and the additionalContext carries ONLY the
  # budget advisory — isolates the assertion below from the sync's own bullets.
  printf -- '---\ndescription: "%s"\nmetadata:\n  type: feedback\n---\n' "$hook" > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — old\n' > "$stash"
  printf -- '- [A](a.md) — %s\n' "$hook" > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  [ "$status" -eq 0 ]
  json="$output"
  pct=$(( $(wc -c < memory/MEMORY.md) * 100 / 200 ))
  # Exact blocks, not a presence check paired with the absence of wording no
  # producer emits. The fixture keeps the sync itself silent, so each channel
  # carries the advisory and nothing else — and an equality catches an added
  # rationale line, a dropped clause and a reworded one alike, where refuting a
  # phrase production never had could only ever pass.
  run jq -r '.systemMessage' <<<"$json"
  [ "$output" = "gitlore: MEMORY.md is at ${pct}% of the 200-byte budget — a size notice, nothing to act on" ]
  run jq -r '.hookSpecificOutput.additionalContext' <<<"$json"
  [ "$output" = "MEMORY.md is at ${pct}% of the 200-byte budget. This is ambient information about the store, not a task: the fact just written stands, and nothing here asks for curation now or says any particular line should go. What the number is for: Claude Code preloads this file by default, cut at 200 lines or 25,000 characters, and a session that is cut reports it in a '> WARNING: MEMORY.md is ...' line, so entries beyond the cut may not reach it. Curation is a deliberate store-wide pass — /gitlore:index-audit — run when it is asked for." ]
}

# An index of $1 filler lines (no pointer bullets) then the one pointer line.
# The pre-image gets the same filler, so the sync sees one changed line only.
line_fixture() {
  local n="$1" stash
  printf -- '---\ndescription: "new"\nmetadata:\n  type: feedback\n---\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  { awk -v n="$n" 'BEGIN { for (i = 1; i < n; i++) print "filler " i }'; printf -- '- [A](a.md) — old\n'; } > "$stash"
  { awk -v n="$n" 'BEGIN { for (i = 1; i < n; i++) print "filler " i }'; printf -- '- [A](a.md) — new\n'; } > memory/MEMORY.md
}

@test "post: notes the line count past 200 lines under the byte threshold, both channels exact" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  line_fixture 201
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  [ "$status" -eq 0 ]
  json="$output"
  run jq -r '.systemMessage' <<<"$json"
  [ "$output" = "gitlore: MEMORY.md is 201 lines; Claude Code's preload of the index is cut at 200 lines, then at 25,000 characters — /gitlore:index-audit curates it" ]
  run jq -r '.hookSpecificOutput.additionalContext' <<<"$json"
  [ "$output" = "MEMORY.md is 201 lines. Claude Code preloads this file by default, cut at 200 lines, then at 25,000 characters, so the entries past the cut do not reach a session that preloads it. This is ambient information about the store, not a task: the fact just written stands, and nothing here asks for curation now or says any particular line should go. Curation is a deliberate store-wide pass — /gitlore:index-audit — run when it is asked for." ]
}

@test "post: 200 lines under the byte threshold is silent" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  line_fixture 200
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  [ "$status" -eq 0 ]
  run jq -r '.systemMessage // ""' <<<"$output"
  [[ "$output" != *"lines"* ]] || false
  [[ "$output" != *"budget"* ]]
}

@test "post: the line notice shares the budget marker, a second batch in the session is silent" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" TEST_SESSION_ID=lines-session
  line_fixture 201
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.systemMessage' <<<"$output"
  [[ "$output" == *"201 lines"* ]]

  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  cp memory/MEMORY.md "$stash"
  printf -- 'one more\n' >> memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.systemMessage // ""' <<<"$output"
  [[ "$output" != *"lines"* ]] || false
  [[ "$output" != *"budget"* ]]
}

@test "post: does NOT re-warn the SAME session on a later over-threshold batch" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" GITLORE_INDEX_BUDGET_BYTES=200
  export TEST_SESSION_ID=same-session
  printf -- '---\nmetadata:\n  type: feedback\n---\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — old\n' > "$stash"
  printf -- '- [A](a.md) — %s\n' "$(printf '%0.sx' $(seq 1 190))" > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.systemMessage' <<<"$output"
  [[ "$output" == *"budget"* ]]

  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — %s\n' "$(printf '%0.sx' $(seq 1 190))" > "$stash"
  printf -- '- [A](a.md) — %s\n' "$(printf '%0.sy' $(seq 1 190))" > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.systemMessage // ""' <<<"$output"
  [[ "$output" != *"budget"* ]]
}

@test "post: a DIFFERENT session still gets the full budget warning" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" GITLORE_INDEX_BUDGET_BYTES=200
  printf -- '---\nmetadata:\n  type: feedback\n---\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — old\n' > "$stash"
  printf -- '- [A](a.md) — %s\n' "$(printf '%0.sx' $(seq 1 190))" > memory/MEMORY.md
  run post_stdin "$(TEST_SESSION_ID=session-one batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.systemMessage' <<<"$output"
  [[ "$output" == *"budget"* ]]

  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — %s\n' "$(printf '%0.sx' $(seq 1 190))" > "$stash"
  printf -- '- [A](a.md) — %s\n' "$(printf '%0.sy' $(seq 1 190))" > memory/MEMORY.md
  run post_stdin "$(TEST_SESSION_ID=session-two batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.systemMessage' <<<"$output"
  [[ "$output" == *"budget"* ]]
}

@test "gitlore_index_budget_nudge_reset: re-arms the warning for its session" {
  make_parent_with_memory
  session="reset-session"
  marker=$(gitlore_index_budget_nudge_file memory "$session")
  mkdir -p "$(dirname "$marker")"
  touch "$marker"
  [ -f "$marker" ]
  gitlore_index_budget_nudge_reset memory "$session"
  [ ! -f "$marker" ]
}

# shellcheck disable=SC2016   # literal backticks/$VAR are the fixture text
@test "post: stays silent about the budget below the threshold" {
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT" GITLORE_INDEX_BUDGET_BYTES=100000
  printf -- '---\nmetadata:\n  type: feedback\n---\ndescription\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — old\n' > "$stash"
  printf -- '- [A](a.md) — new `token`\n' > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  run jq -r '.systemMessage // ""' <<<"$output"
  [[ "$output" != *"budget"* ]]
}

# shellcheck disable=SC2016   # literal backticks are the fixture text
@test "post: an advisory-only batch still emits (nothing was propagated)" {
  # The frontmatter already matches, so the sync itself has no news — the
  # advisory must not be gated behind a replacement.
  make_parent_with_memory
  export CLAUDE_PLUGIN_ROOT="$PLUGIN_ROOT"
  printf -- '---\ndescription: "thin prose here"\nmetadata:\n  type: reference\n---\n' > memory/a.md
  stash=$(git -C memory rev-parse --git-path gitlore-index-preimage)
  printf -- '- [A](a.md) — old `hook`\n' > "$stash"
  printf -- '- [A](a.md) — thin prose here\n' > memory/MEMORY.md
  run post_stdin "$(batch_payload "$PWD/memory/MEMORY.md")"
  [ "$status" -eq 0 ]
  [ -n "$output" ]
  run jq -r '.hookSpecificOutput.additionalContext' <<<"$output"
  [[ "$output" == *"trigger"* ]]
}

# --- gitlore_index_mount_size_line ---------------------------------------------

# $1 filler lines of $2 bytes each, written to MEMORY.md.
fill_index() {
  awk -v n="$1" -v w="$2" 'BEGIN { pad = sprintf("%" w "s", ""); gsub(/ /, "x", pad); for (i = 0; i < n; i++) print pad }' > MEMORY.md
}

@test "mount_size_line: over 200 lines with few bytes prints the line notice" {
  fill_index 230 4
  run gitlore_index_mount_size_line MEMORY.md
  [ "$status" -eq 0 ]
  [[ "$output" == "gitlore: memory/MEMORY.md is 230 lines and 1150 bytes after the mount; Claude Code's preload of the index is cut at 200 lines, then at 25,000 characters — "* ]]
  [[ "$output" == *"/gitlore:index-audit"* ]]
}

@test "mount_size_line: the line notice wins over the byte-percentage arm" {
  # 230 lines of 90 bytes: 20 930 bytes, 81% of the 25 600 budget, under 25 000.
  fill_index 230 90
  run gitlore_index_mount_size_line MEMORY.md
  [[ "$output" == *"230 lines"* ]] || false
  [[ "$output" != *"nothing to act on"* ]]
}

@test "mount_size_line: over both limits prints the line notice once" {
  fill_index 230 200
  run gitlore_index_mount_size_line MEMORY.md
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" = 1 ]
  [[ "$output" == *"230 lines"* ]] || false
  [[ "$output" == *"cut at 200 lines, then at 25,000 characters"* ]] || false
  [[ "$output" != *"past the 25000-byte mark"* ]]
}

@test "mount_size_line: 200 lines with few bytes is silent, 201 fires" {
  fill_index 200 4
  run gitlore_index_mount_size_line MEMORY.md
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  fill_index 201 4
  run gitlore_index_mount_size_line MEMORY.md
  [[ "$output" == *"201 lines"* ]]
}

@test "mount_size_line: 201 lines with an unterminated last line fires" {
  fill_index 200 4
  printf 'tail' >> MEMORY.md
  run gitlore_index_mount_size_line MEMORY.md
  [[ "$output" == *"201 lines"* ]]
}

@test "mount_size_line: 200 lines followed by blank lines is silent" {
  fill_index 200 4
  printf '\n\n   \n' >> MEMORY.md
  run gitlore_index_mount_size_line MEMORY.md
  [ -z "$output" ]
}

@test "mount_size_line: the byte arms keep their text" {
  fill_index 100 260                               # 26 100 bytes, over the mark
  run gitlore_index_mount_size_line MEMORY.md
  [[ "$output" == *"past the 25000-byte mark where Claude Code's preload of the index may cut its tail"* ]]
  fill_index 100 210                               # 21 100 bytes, 82%
  run gitlore_index_mount_size_line MEMORY.md
  [[ "$output" == *"a size notice, nothing to act on."* ]]
}
