# Mistral Vibe platform — rejected alternatives

The argument behind each name in the *Rejected* line of
[vibe-platform.md](vibe-platform.md), which holds the decisions they protect.
Read it when weighing a change that would revive one.

**Removing the other scope's hook block on every install.** A default install in
repository B deleted the user-wide block that repository A wired with `--user`
and runs on. Both scopes at once are harmless: the same-named hook fires once,
from the project entry in a trusted folder and from the user entry in an
untrusted one, so an install writes its own scope's block and leaves the other
alone (D93).

**A `vibe-plugin/` subdirectory beside the Claude tree.** A second tracked tree
kept in lockstep with `skills/` by hand — the drift between two co-maintained
versions of one fact that the examine-evidence rule exists to break. The
native-precedence probe removed the only reason for it (D90).

**A symlink into the versioned Claude Code plugin cache.** The path the consumer
docs shipped before this decision: every plugin update left the link pointing at
a stale or pruned `~/.claude/plugins/cache/…/<version>`, and the stable path the
brief asked for did not exist (D91).

**A live-checkout install with `git pull` as the update story.** A synced
checkout breaks isolation between parallel sessions working in gitlore itself,
and an update racing an in-flight session changes the skill text it loaded
(D91).

**A harness-filtered copy of each skill body, assembled at install.** The port
drafted a `skills-vibe/` tree for everything the harnesses differ on. The copy
meant every skill edit lands twice or drifts; the harness-neutral body with an
entry clause naming both mechanisms carries the same load in one file (D90).

**A comment-marked `AGENTS.md` block.** An HTML marker line above the store
line, appended at the end of the file. Vibe splices `AGENTS.md` into context
verbatim, so the marker reaches the model as noise, and in a hand-written file
the pair reads as cruft. The store line's own prefix — the one the skills key on
— identifies it for replacement, so the marker carried nothing; a lead-in line
was weighed and dropped for the same reason, the prefix already saying whose
line it is (D91).

**Keeping the inert rewrite hook for D87.** A `pre_tool` hook matching `task`
that prepends the store line fires on no call under the Unified Harness, where a
dispatch is `agents.spawn` and its rewrite is inert; a wired hook that delivers
nothing reads as a working guarantee (D93).

**A spawn deny-gate for D87.** Denying every `agents.spawn` whose brief lacks
the store line is the one act a hook can express on a dispatch, but it blocks
every unrelated dispatch in a wired repository until its briefs comply, for a
line the child's own `AGENTS.md` already names the path of (D93).

**User-wide-only wiring for the hooks, or dropping the hook's per-repo gate.** A
`--user` block fires in every Vibe session in every folder, so per-repo consent
would vanish or become a machine-wide edit; the user's call cuts the other way —
`--user` exists as an option, the per-repo default stands, and in the user-wired
form the hook's `gitlore.hooksDir` gate is what keeps repos that never ran the
install silent. Shadowing the hook's name is no opt-out either: with the name in
both scopes Vibe 3.0.1 keeps the project entry and drops the user one as a
duplicate (`Duplicate hook name`, probed 2026-11-27), so the shadow changes
nothing in a trusted folder (D93).

**Plugin hooks.toml as the shipping vehicle** is not a rejected alternative kept
open — it was the iteration's first premise, and the probe killed it: the file
parses, the loader resolves it, no harness calls it (D93).

**A per-call worktree-drift check.** The D15 predicate is constant per session
in Vibe (the session cwd never moves), so a check on every watched call costs
per call and can never fire; a `post_agent` check fires once at turn end, too
late to matter. The guard stays a Claude Code workaround (D94).

**The upgrade notice through `systemMessage`.** The direct port of CC's user
channel — probed dead on 3.0.1: dropped on both tool points, nowhere in the
journal. The live post-tool context channel is what the model actually reads
(D95).
