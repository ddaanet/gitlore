#!/usr/bin/env bats
# The D94/D95 Vibe hook adapters: the shim's tool-name map and output
# translation, the index-sync pre/post and compose wrappers driving the
# scripts/cc-hooks/ guards on the Vibe payload, and the plugin-upgrade
# notice's record-then-report shape.
bats_require_minimum_version 1.5.0

load helpers/setup
load helpers/fixtures
load helpers/tier-fixtures
load helpers/vibe

setup() {
  setup_vibe_fixture pin
  SHIM="$PLUGIN_ROOT/scripts/vibe-hooks/_shim.sh"
  VPRE="$PLUGIN_ROOT/scripts/vibe-hooks/index-sync-pre.sh"
  VPOST="$PLUGIN_ROOT/scripts/vibe-hooks/index-sync-post.sh"
  VCOMPOSE="$PLUGIN_ROOT/scripts/vibe-hooks/index-compose.sh"
  VUPGRADE="$PLUGIN_ROOT/scripts/vibe-hooks/plugin-upgrade.sh"
}

teardown() { teardown_tmp_repo; }

# A Vibe pre_tool payload naming one of Vibe's edit tools. $1 = tool name,
# $2 = file path, $3 = cwd (default the repo).
edit_payload() {
  jq -nc --arg t "$1" --arg f "$2" --arg cwd "${3:-$TMP_REPO}" \
    '{hook_event_name:"pre_tool", cwd:$cwd, tool_name:$t, tool_call_id:"c1",
      tool_input:{file_path:$f, old_string:"a", new_string:"b"}}'
}

# A Vibe post_tool payload for a successful call. $1 = tool name, $2 = file path.
post_payload() {
  jq -nc --arg t "$1" --arg f "$2" --arg cwd "$TMP_REPO" \
    '{hook_event_name:"post_tool", cwd:$cwd, tool_name:$t, tool_call_id:"c1",
      tool_status:"success", tool_input:{file_path:$f}}'
}

# The post_tool payload of a read_file call, the one plugin-upgrade watches.
# $1 = session id.
upgrade_payload() {
  jq -nc --arg cwd "$TMP_REPO" --arg s "$1" \
    '{hook_event_name:"post_tool", cwd:$cwd, tool_name:"file_system.read_file",
      tool_call_id:"c1", session_id:$s, tool_status:"success", tool_input:{file_path:"x"}}'
}

@test "shim: Vibe tool names map onto the CC names and unmatched come back empty" {
  # shellcheck disable=SC1090
  . "$SHIM"
  [ "$(_vibe_map_tool_name file_system.search_replace)" = Edit ]
  [ "$(_vibe_map_tool_name file_system.write_file)" = Write ]
  [ "$(_vibe_map_tool_name file_system.bash)" = Bash ]
  [ -z "$(_vibe_map_tool_name file_system.read_file)" ]
  [ -z "$(_vibe_map_tool_name agents.spawn)" ]
}

@test "shim: additionalContext translates, systemMessage aliases to the user channel" {
  # shellcheck disable=SC1090
  . "$SHIM"
  out=$(printf '%s' '{"systemMessage":"s","suppressOutput":true,
        "hookSpecificOutput":{"hookEventName":"PostToolBatch","additionalContext":"c"}}' \
    | _vibe_translate_output)
  # Vibe's post_tool parser has no camelCase fallbacks at all: `system_message`
  # is the user-visible hook notice the model never sees, and the camel
  # spellings are dropped from the alias rather than carried inert.
  [ "$(jq -r '.system_message' <<<"$out")" = s ]
  [ "$(jq -r '.hook_specific_output.additional_context' <<<"$out")" = c ]
  jq -e 'has("systemMessage") | not' <<<"$out" >/dev/null
  jq -e 'has("hookSpecificOutput") | not' <<<"$out" >/dev/null
  jq -e 'has("suppressOutput") | not' <<<"$out" >/dev/null
  jq -e '.hook_specific_output | has("hookEventName") | not' <<<"$out" >/dev/null
  # A report whose context half is empty has no hookSpecificOutput at all: it
  # passes through without gaining one, its sysmsg half aliased for the user.
  out=$(printf '%s' '{"systemMessage":"s"}' | _vibe_translate_output)
  jq -e 'has("hook_specific_output") | not' <<<"$out" >/dev/null
  [ "$(jq -r '.system_message' <<<"$out")" = s ]
}

@test "adapter pre: a Vibe search_replace naming the index stashes the preimage and stamps" {
  printf -- '- [a](a.md) — before\n' > memory/MEMORY.md
  edit_payload file_system.search_replace "$TMP_REPO/memory/MEMORY.md" \
    > "$BATS_RUN_TMPDIR/payload"
  # Vibe spawns hooks in the session cwd; the test runs from it, as the real
  # invocation does.
  run -0 bash "$VPRE" < "$BATS_RUN_TMPDIR/payload"
  [ -f "$(git -C memory rev-parse --git-path gitlore-index-preimage)" ]
  [ -f "$(git -C memory rev-parse --git-path gitlore-compose-stamp)" ]
}

@test "adapter pre: a Vibe tool outside the watcher leaves nothing" {
  printf -- '- [a](a.md) — before\n' > memory/MEMORY.md
  jq -nc --arg cwd "$TMP_REPO" --arg f "$TMP_REPO/memory/other.md" \
    '{hook_event_name:"pre_tool", cwd:$cwd, tool_name:"file_system.write_file",
      tool_call_id:"c1", tool_input:{file_path:$f}}' > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$VPRE" < "$BATS_RUN_TMPDIR/payload"
  [ ! -f "$(git -C memory rev-parse --git-path gitlore-index-preimage)" ]
}

@test "adapter post: the line change propagates into the file's description" {
  printf -- '---\nname: a\ndescription: ""\n---\n\nbody\n' > memory/a.md
  printf -- '- [a](a.md) — before\n' > memory/MEMORY.md
  abs="$TMP_REPO/memory/MEMORY.md"
  edit_payload file_system.search_replace "$abs" > "$BATS_RUN_TMPDIR/pre"
  run -0 bash "$VPRE" < "$BATS_RUN_TMPDIR/pre"
  # The watched edit lands: the index line's hook text changes.
  printf -- '- [a](a.md) — after\n' > memory/MEMORY.md
  post_payload file_system.search_replace "$abs" > "$BATS_RUN_TMPDIR/post"
  run -0 bash "$VPOST" < "$BATS_RUN_TMPDIR/post"
  # The propagated hook reaches the file's frontmatter, and the report (when
  # there is one) carries Vibe's snake_case context key, not CC's.
  [[ "$(awk -F'"' '/^description:/{print $2}' memory/a.md)" = "after" ]]
  if [ -n "$output" ]; then
    jq -e '.hook_specific_output.additional_context' <<<"$output" >/dev/null
  fi
  rm -f "$(git -C memory rev-parse --git-path gitlore-index-preimage)"
}

@test "adapter compose: a carrier edit leaves the root index composed and the stamp consumed" {
  make_tier_in_memory ddaanet
  set_tier_manifest ddaanet
  seed_tier_bullet ddaanet shared.md "a portable fact"
  gitlore_compose memory >/dev/null   # helpers/setup sources every scripts/lib
  # The watched call names the tier carrier.
  carrier="$TMP_REPO/memory/ddaanet/MEMORY.md"
  edit_payload file_system.write_file "$carrier" > "$BATS_RUN_TMPDIR/pre"
  run -0 bash "$VPRE" < "$BATS_RUN_TMPDIR/pre"
  # The carrier's bullet is revised in place — appending would duplicate the
  # pointer path and a compose rightly refuses that store.
  sed 's/a portable fact/a portable fact, revised/' "$carrier" > "$BATS_RUN_TMPDIR/carrier" \
    && mv -f -- "$BATS_RUN_TMPDIR/carrier" "$carrier"
  post_payload file_system.write_file "$carrier" > "$BATS_RUN_TMPDIR/post"
  run -0 bash "$VCOMPOSE" < "$BATS_RUN_TMPDIR/post"
  # Composition's text flows root-down only: the root index keeps its spliced
  # tier line, the carrier is re-texted back to match it, and the stamp is
  # consumed — the per-call firings absorbed, nothing left for a later compose.
  [[ "$output" == *system_message* ]]
  grep -Fq 'a portable fact' memory/MEMORY.md
  grep -Fq 'a portable fact' memory/ddaanet/MEMORY.md
  [ ! -f "$(git -C memory rev-parse --git-path gitlore-compose-stamp)" ]
}

@test "upgrade: the first watched call records the version silently" {
  upgrade_payload sess-1 > "$BATS_RUN_TMPDIR/payload"
  run -0 env GITLORE_VIBE_SNAPSHOT_TAG=dist-v1.2.3 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
  marker=$(git -C memory rev-parse --git-path gitlore-vibe-snapshot-sess-1)
  [ "$(cat -- "$marker")" = "dist-v1.2.3" ]
}

@test "upgrade: a changed snapshot reports once naming the remedy, then goes quiet" {
  upgrade_payload sess-1 > "$BATS_RUN_TMPDIR/payload"
  run -0 env GITLORE_VIBE_SNAPSHOT_TAG=dist-v1.2.3 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
  run -0 env GITLORE_VIBE_SNAPSHOT_TAG=dist-v3.0.0 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  # The notice names both versions and the one remedy, in Vibe's delivery
  # shape: post_tool's additional_context, which Vibe appends to the tool
  # result (systemMessage is dropped, probed 2026-11-26).
  [[ "$output" == *"dist-v1.2.3"* && "$output" == *"dist-v3.0.0"* ]]
  # shellcheck disable=SC2016 # the backticks are fixture text: the remedy the notice names
  [[ "$output" == *'`vibe -c`'* ]]
  jq -e '.hook_specific_output.additional_context' <<<"$output" >/dev/null
  # A rerun at the new version sees the rewritten marker and stays silent; the
  # marker now holds what the session would restart onto.
  run -0 env GITLORE_VIBE_SNAPSHOT_TAG=dist-v3.0.0 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
  marker=$(git -C memory rev-parse --git-path gitlore-vibe-snapshot-sess-1)
  [ "$(cat -- "$marker")" = "dist-v3.0.0" ]
}

@test "upgrade: sessions are keyed separately, so a fresh session re-arms" {
  upgrade_payload sess-1 > "$BATS_RUN_TMPDIR/payload"
  run -0 env GITLORE_VIBE_SNAPSHOT_TAG=dist-v1.2.3 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  run -0 env GITLORE_VIBE_SNAPSHOT_TAG=dist-v2.0.0 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  # A second session records its own marker at its own start: it notices only
  # what changes under IT.
  upgrade_payload sess-2 > "$BATS_RUN_TMPDIR/payload"
  run -0 env GITLORE_VIBE_SNAPSHOT_TAG=dist-v2.0.0 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
  [ "$(cat -- "$(git -C memory rev-parse --git-path gitlore-vibe-snapshot-sess-2)")" = "dist-v2.0.0" ]
}

@test "upgrade: a repo without the pin or the submodule is silent and unwritten" {
  git -C "$TMP_REPO" config --unset gitlore.hooksDir
  upgrade_payload sess-1 > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
  [ ! -e "$(git -C memory rev-parse --git-path gitlore-vibe-snapshot-sess-1)" ]
}

@test "adapter pre: an unpinned repo gets no preimage and no stamp" {
  git -C "$TMP_REPO" config --local --unset gitlore.hooksDir
  printf -- '- [a](a.md) — before\n' > memory/MEMORY.md
  edit_payload file_system.search_replace "$TMP_REPO/memory/MEMORY.md" \
    > "$BATS_RUN_TMPDIR/payload"
  run -0 bash "$VPRE" < "$BATS_RUN_TMPDIR/payload"
  [ ! -f "$(git -C memory rev-parse --git-path gitlore-index-preimage)" ]
  [ ! -f "$(git -C memory rev-parse --git-path gitlore-compose-stamp)" ]
}

@test "adapter pre: a launch from a repo subdirectory still stashes the preimage" {
  mkdir -p docs
  printf -- '- [a](a.md) — before\n' > memory/MEMORY.md
  edit_payload file_system.search_replace "$TMP_REPO/memory/MEMORY.md" "$TMP_REPO/docs" \
    > "$BATS_RUN_TMPDIR/payload"
  run -0 bash -c "cd docs && bash '$VPRE' < '$BATS_RUN_TMPDIR/payload'"
  [ -f "$(git -C memory rev-parse --git-path gitlore-index-preimage)" ]
  [ -f "$(git -C memory rev-parse --git-path gitlore-compose-stamp)" ]
}

@test "adapter post and compose: an unpinned repo is silent and keeps its stash" {
  printf -- '- [a](a.md) — before\n' > memory/MEMORY.md
  abs="$TMP_REPO/memory/MEMORY.md"
  edit_payload file_system.search_replace "$abs" > "$BATS_RUN_TMPDIR/pre"
  run -0 bash "$VPRE" < "$BATS_RUN_TMPDIR/pre"
  git -C "$TMP_REPO" config --local --unset gitlore.hooksDir
  printf -- '- [a](a.md) — after\n' > memory/MEMORY.md
  post_payload file_system.search_replace "$abs" > "$BATS_RUN_TMPDIR/post"
  run -0 bash "$VPOST" < "$BATS_RUN_TMPDIR/post"
  [ -z "$output" ]
  [ -f "$(git -C memory rev-parse --git-path gitlore-index-preimage)" ]
  run -0 bash "$VCOMPOSE" < "$BATS_RUN_TMPDIR/post"
  [ -z "$output" ]
  [ -f "$(git -C memory rev-parse --git-path gitlore-compose-stamp)" ]
}

@test "upgrade: a registered submodule that is not checked out writes no marker" {
  git -C "$TMP_REPO" submodule deinit -f memory >/dev/null 2>&1
  [ ! -e memory/.git ]
  upgrade_payload sess-1 > "$BATS_RUN_TMPDIR/payload"
  run -0 env GITLORE_VIBE_SNAPSHOT_TAG=dist-v1.2.3 bash "$VUPGRADE" < "$BATS_RUN_TMPDIR/payload"
  [ -z "$output" ]
  [ -z "$(find "$(git -C "$TMP_REPO" rev-parse --git-common-dir)" -name 'gitlore-vibe-snapshot-*' -print -quit)" ]
}

@test "wiring: the five adapter scripts and the shim are shipped executable" {
  # Invocation path, not just code: the install bakes these paths into
  # hooks.toml, and a non-executable wrapper dies in the command sandbox
  # as Vibe's fail-open warning on every watched call.
  [ -x "$PLUGIN_ROOT/scripts/vibe-hooks/index-sync-pre.sh" ]
  [ -x "$PLUGIN_ROOT/scripts/vibe-hooks/index-sync-post.sh" ]
  [ -x "$PLUGIN_ROOT/scripts/vibe-hooks/index-compose.sh" ]
  [ -x "$PLUGIN_ROOT/scripts/vibe-hooks/plugin-upgrade.sh" ]
  [ -x "$PLUGIN_ROOT/scripts/vibe-hooks/subagent-store-line.sh" ]
  grep -Fq "vibe-hooks" "$PLUGIN_ROOT/scripts/vibe/install.sh"
}
