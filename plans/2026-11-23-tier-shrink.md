# Shrink the always-on ddaanet tier

The shrink-the-tier project: what is left of it, then its orchestration record.
The rest is in `TODO.md`.

## Left

- The second cut: the recall rule, the volatile-state rule,
  `cc-memory-frontmatter-stamping` and
  `gitlore-placeholder-remote-is-by-design`, listed in
  `## Deferred to gitlore's release` of plans/2026-11-17-report-cut.md (with
  plans/2026-11-17-report-cut-facts.md, which it points at); both reports go
  when the second cut is done. Each moved fact keeps a trimmed index line in the
  tier pointing at the skill (decided 2026-11-17, gitlore's own share).
- The "where both exist the skill is the maintained copy" clause of the "Recall
  reads two routing tables" rule in `shared-claude.md` goes with the second cut;
  default from `report-cut` point 3 and `report-gitlore-own-share`: let it go.
- `owned-projects.md`'s edify row gains `skills/requirements/` and
  `agents/guides/` once edify commits content there (both empty on 2026-11-20);
  `report-cut` point 5.
- `uv tool uninstall edify-cli`: `edify-cli` v0.0.2 is still installed on
  2026-11-23.

## Record

### Orchestration

Orchestrating the shrink-the-tier agents, dispatched 2026-11-17 from
`/tmp/claude/gitlore-shared-claude/dispatch/<project>.md`; each writes
`/Users/david/code/gitlore/inbox/2026-11-17-report-<project>.md`. A subagent's
bare Bash call runs in the main session's cwd as it stands at that call, so
releases serialize: the agent stops after preflight and replies "ready"; `cd`
the session into its repo alone in its call, send the go (bare `pwd`, then bare
`just release <bump>`), and run only subshell commands until its notification
arrives.

Done 2026-11-17: craft 0.3.0, plugin-craft 0.2.0, shell-scripting 0.7.0,
sandbox-lies 0.4.0 (released over three pre-existing `readonly-path` hook
findings by my human partner's choice), edify 0.4.0 (notes
inbox/2026-11-17-report-edify.md and -edify-reviews.md; kept a dev-only
`pyproject.toml`/`uv.lock`; its Left undone lists `plugin-craft-creation-status`
findings on edify's `.envrc` and `.gitmodules` url). The fork 2 brief for
`edify:dispatch` is dropped at
/Users/david/code/edify/inbox/2026-11-17-brief-mutation-step-scope.md.

sandbox-lies 0.4.1 released 2026-11-17 (the `readonly-path` hook slice; the "do
not redo unprompted" act keys on any refused `.claude` path; note
inbox/2026-11-17-report-sandbox-lies-hook.md). gitlore own share done (six
commits, note inbox/2026-11-17-report-gitlore-own-share.md; decided 2026-11-17:
a trimmed index line per moved fact stays in the tier pointing at the skill,
applied at the second cut).

Decided by my human partner on 2026-11-17 (defaults validated): craft fork 1, a
`size.exempt` entry never replaces the split but may hold one scheduled with a
known end named in its reason, added to the tier rule at the cut and to craft's
plan-contracts node; craft fork 2, the mutation step runs the test files that
exercise the subject, found by grep, as a stated exception to the touched-files
scope, in craft's genuine-red node now and in `edify:dispatch` by the brief in
edify's inbox; craft 0.3.1 released 2026-11-17 with both (note
inbox/2026-11-17-report-craft-2.md).

plugin-craft 0.2.1 released 2026-11-17 (note
inbox/2026-11-17-report-plugin-craft-2.md): the `toolkit-release` skill no
longer claims a `.claude` exemption; the Fable review then landed two mediums on
the replacement clause, so dd7c58b on plugin-craft `dev` drops it (gated, medium
review lows only) and awaits a go for a `patch` 0.2.2 and a
`claude plugin update plugin-craft@ddaanet`.

Installed 2026-11-17 at user scope: craft 0.3.1, plugin-craft 0.2.1,
sandbox-lies 0.4.1, shell-scripting 0.7.0, edify 0.4.0 (my human partner reloads
the marketplace).

The ddaanet tier `live`/`origin/live` divergence was merged (no conflict) and
published 2026-11-17.

The cut landed 2026-11-17 (dispatch/cut.md; note plans/2026-11-17-report-cut.md
with a `## Draft summary` for the memory commit through `gitlore:commit`):
shared-claude.md 32.8KB to 15.3KB, 46 tier facts deleted. Its medium review
returned ten findings; a fix agent runs from dispatch/cut-fix.md (accepted: the
two gitlore facts and the recall and volatile-state rules come back whole
because installed gitlore 0.12.1 lacks their destinations, cut again after
gitlore's release; open mask list; review-fix exception in
feedback-atomic-commits rule 2; claude-plugin-dev restored as the
`unknown dependency prerelease` routing; tier header, worktree-freeze pointer,
stale `modified:`; declined: the always-on-prohibitions finding).

Five review rounds landed (report's `## Review rounds`); my human partner
approved the summary on 2026-11-18 and the cut is committed (tier and memory
`live` published, pointer staged in the parent, riding the next content commit).

Still to do from the cut: the second cut, unblocked since gitlore 0.14.0 is
released and installed (recall rule, volatile-state rule,
`cc-memory-frontmatter-stamping`, `gitlore-placeholder-remote-is-by-design`,
listed in the report's `## Deferred to gitlore's release`);
`uv tool uninstall edify-cli` (still installed on 2026-11-20;
`~/.claude/skills/release-ritual` is gone); notes dropped in edify's and
claude-plugin-dev's inboxes for links to cut facts (their sessions' work).

The classifier denies an Agent dispatch that commits removals or releases unless
the user's message names it. After the reports: the cut, as the items below say.

### The project

Shrinking the always-on ddaanet context (`memory/ddaanet/shared-claude.md`,
32.8KB, plus the tier's 23KB of index lines) by moving when-needed content into
skills. Scratch, under /tmp/claude/gitlore-shared-claude/: `seam-map.md` (what
moves where and what stays; written before edify was chosen, so the briefs
supersede it for destinations), `overlap-rules.md` and `overlap-tier.md` (what
installed skills already carry), `briefs/` (copies of the six briefs). My human
partner's direction on 2026-11-17: the release ritual, the per-commit review
loop and the dispatch rules replace all of `edify`, name and repository reused
(given as a hunch and built on; a fresh plugin and the name `ritual` were
dropped); tier index lines count as always-on context; report files are no
longer written by default; and the changes are made directly next session by six
parallel agents, one per project, in place of one session per project. Which
skill each rule or fact lands in is this session's proposal, and every brief
lists what is not decided and tells its reader to surface the choice: a
dispatched agent cannot ask, so before dispatch the orchestrating session
settles each brief's undecided items with my human partner and passes the
answers in the agent's prompt. Each project's contract is the brief dated
2026-11-17 in its `inbox/`:

- Contracts: the brief dated 2026-11-17 in each project's `inbox/` (edify on
  `main`, craft on `main`, plugin-craft, shell-gotchas as plugin
  `shell-scripting`, and sandbox-lies on `dev`), with the open points settled in
  the dispatch prompts under `/tmp/claude/gitlore-shared-claude/dispatch/`.
  `uv tool uninstall edify-cli` runs from gitlore at the cut.
- After the five reports land: gitlore's own share (below), then the cut, then
  `uv tool uninstall edify-cli` and deleting `~/.claude/skills/release-ritual`.
- handoff: brief withdrawn on 2026-11-17. The compaction hook would restate the
  environment block plus one consequence sentence in a state only an in-process
  worktree entry produces; the "After a compaction, verify the session root"
  rule is cut outright at the cut stage, with no replacement.
- gitlore's own share, a seventh and not an agent's:
  `skills/memory-writing/SKILL.md` §2 takes what the "No volatile git state in
  memory files" rule has beyond it; `skills/recall/SKILL.md` takes the "Recall
  reads two routing tables" rule;
  `memory/ddaanet/cc-memory-frontmatter-stamping.md` and
  `gitlore-placeholder-remote-is-by-design.md` go to the gitlore skills that own
  their moment.
- The cut comes last, from a gitlore session: a rule leaves `shared-claude.md`,
  and a fact the tier, only once its destination is released and installed. It
  includes the stubs that replace the review-loop and dispatch rules, the sweep
  of tier facts describing the old edify (`edify-release-flow`,
  `token-counting`, `claude-plugin-dev`, `cc-nested-subagent-spawning`,
  `cc-project-dir-encoding`, `cc-plugin-dir-edits-sensitive`, `owned-projects`),
  and the cuts that need no other repo: the "Never bundle a red task into a
  green-task subagent" rule (in installed `craft:test-discipline`), and
  `frontmatter-hooks-dispatch-name-demotes` and
  `frontmatter-hooks-two-silent-gates` (in installed
  `plugin-craft:hook-authoring`; `frontmatter-hooks-trust-key-exact` links to
  both and has no index line). The tier's `live` and `origin/live` hold
  identical trees under different commits, to reconcile before the first tier
  commit.

### Triage of the 2026-11-17 reports

Triage of the twelve 2026-11-17 reports in `inbox/`, delegated on 2026-11-20 at
my human partner's request. Everything they report as done is released and
installed (craft 0.3.1, plugin-craft 0.2.1, shell-scripting 0.7.0, sandbox-lies
0.4.2, edify 0.4.0, gitlore 0.14.0).

Ten were deleted on 2026-11-20 with my human partner's yes (`craft`, `craft-2`,
`plugin-craft`, `plugin-craft-2`, `sandbox-lies`, `sandbox-lies-hook`,
`shell-gotchas`, `edify`, `edify-reviews`, `gitlore-own-share`), so the
citations of them above name files that are gone. `report-cut` stays as the
second cut's spec (its `## Deferred to gitlore's release` section) with
`report-cut-facts`, which it points at; both go when the second cut is done.

Their sibling findings ended as notes or were settled: the `edify:dispatch`
mutation scope and the edify token counter's macOS config path are briefs in
edify's `inbox/`, the stale FR-10 and D-11 a brief in sandbox-lies' `inbox/`,
the bash 3.2 build recipe is already in a brief in shell-gotchas' `inbox/`, and
the `release-preflight.sh` comment about a gitlore pre-commit hook is fixed in
claude-plugin-dev's source (gitlore's vendored copy at toolkit 0.13.0 still
carries it until the next `just update-plugin-dev`). Carried here from them,
gitlore's own: the clause and the `owned-projects.md` row, now under `## Left`.
