#!/usr/bin/env bats
# The resolve skill's Vibe route: Vibe has no Task tool, so the memory-merger
# child is spawned and resumed through the agents namespace (D96).

load helpers/setup

SKILL="$PLUGIN_ROOT/skills/resolve/SKILL.md"
ROUTE="$PLUGIN_ROOT/skills/resolve/references/vibe-dispatch.md"

@test "resolve skill names the Vibe spawn and resume calls and links the route" {
  grep -Fq 'agents.spawn' "$SKILL"
  grep -Fq 'agents.send_message' "$SKILL"
  grep -Fq 'references/vibe-dispatch.md' "$SKILL"
}

@test "the Vibe route spawns by name, waits, reads the profile and resumes by agent_path" {
  [ -f "$ROUTE" ]
  grep -Fq 'tools.agents.spawn({name: "memory-merger"' "$ROUTE"
  grep -Fq 'run_typescript' "$ROUTE"
  grep -Fq 'Subagent memory-merger completed turn' "$ROUTE"
  grep -Fq 'tools.agents.send_message({agent_path: "memory-merger"' "$ROUTE"
  grep -Fq 'agents/memory-merger.md' "$ROUTE"
  grep -Fq 'base directory' "$ROUTE"
}

@test "the resolve skill hub stays under its 10000-byte cap" {
  [ "$(wc -c < "$SKILL")" -lt 10000 ]
}

@test "the memory-merger profile names tools for both harnesses" {
  grep -Fq 'read_file' "$PLUGIN_ROOT/agents/memory-merger.md"
}
