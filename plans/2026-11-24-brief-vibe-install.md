## Brief: an install path for gitlore under Mistral Vibe

2026-11-24 — from a handoff (autodrive-handoff) session

### Decisions

- handoff now ships a native Vibe port (`vibe-plugin/` in the handoff repo).
  At a boundary, its checkpoint names gitlore's `gitlore:commit` skill when
  the repo's `gitlore-memory` submodule is dirty. Under Vibe, that line can
  only be acted on if gitlore's skills are installed there.
- Today the port's README tells the user to symlink gitlore's Claude Code
  plugin cache into Vibe's plugins directory:
  `ln -s ~/.claude/plugins/cache/ddaanet/gitlore/<version> ~/.vibe/plugins/gitlore`.
  Vibe's foreign-format adapter imports Claude-format skills and exposes them
  under their plugin namespace, so `gitlore:commit` resolves.
- My human partner ruled that this install path is gitlore's to own. The
  handoff session wrote nothing in gitlore beyond this brief.

### Constraints

- The symlink points into a versioned cache directory: every gitlore update
  leaves it pointing at a stale or pruned version. gitlore should publish
  a stable path to link, or an install step for Vibe.
- Vibe has no SessionStart-class hook (only `post_agent`, `pre_tool` and
  `post_tool`) and no launcher. So under Vibe, neither the launcher shim's
  `autoMemoryDirectory` injection nor the session-start guard runs. Check
  which of gitlore's skills (commit, push, merge, recall) still work without
  them, and say so in whatever install note gitlore ships.
- Vibe reads AGENTS.md and never reads CLAUDE.md. A headless `vibe -p` in an
  untrusted folder ignores AGENTS.md too.

### Rejected approaches

- handoff vendoring or copying gitlore's skills into its own Vibe port:
  that forks gitlore's maintained copy.

### Additional context

- handoff's `vibe-plugin/README.md`, section "Memory", holds the current
  symlink instruction; once gitlore ships its own path, the handoff README
  will point at it.
