# Tiered memory — decisions D17, D26–D28

The entry node for FR15 (tiered memory) — the mechanism `design.md`'s D17 points
at. Motivation, FR15 itself and the Architecture overview live in `design.md`;
the decision-level detail is here and in ten sibling nodes. Most of it is needed
only when touching this subsystem; the exception is the tier-store decisions
D42–D44, D52, D77 and D78, which the commit and merge paths reach from outside
it.

*Rejected:* a flat merge-everything store · a content classifier routing each
new fact.

---

**D17 — Tiered memory (FR15): nested submodules plus structural index
composition**

FR15 calls for shared tiers (a truly-global `lore`, an org-scoped `ddaanet`, …)
surfacing in *every* participating repo alongside its local memory, without a
flat merge that would blow the always-loaded index budget. Across N sibling
repos, `user`, CC-platform `reference` and portable `feedback` facts duplicate
and drift, while `project` facts are correctly repo-local. The design keeps
Anthropic's memory structure — index, files, agentic recall — and upgrades only
gitlore's *composition* of the root index.

**The pin model.** A tier is a nested submodule, so memory's tree records a
gitlink for it: the commit root's block for the tier was last composed against.
The gitlink moves by an explicit act — a memory commit's `add -A`, a take —
never at session start (D43, D59). A tier on its gitlink composes as placement;
a take merges one it moves into root three-way, against the carrier at the
gitlink (D78); one off it is refused at the commit and the pass (D50).

The mechanism is a subsystem rather than a single call, so its decisions are
recorded individually as
**D26–D40, D42–D44, D47, D48, D52, D57, D69, D71, D77 and D78**, across this
node and ten siblings:

- **D17** tiered memory (FR15): nested submodules plus structural index
  composition
- Retrieval and routing, here — **D26** the root index one-liner is canonical ·
  **D27** materialization by enclosure · **D28** routing without a content
  classifier
- Mounting a tier, in [tier-mount.md](tier-mount.md) — **D32** mount and create
  · **D33** a tier's always-on conventions · **D71** add-tier is a direct call
  with the intent on stdin, run sandboxed with the url's host in
  `allowed_domains`, the mount committing itself under a canned message when the
  memory store held no unapproved work
- Composition, in [index-composition.md](index-composition.md) — **D29**
  composition is placement · **D30** the tier manifest · **D31** compose
  triggers and validation · **D36** two projections · **D37** order as a merge
  input; the edit that removes a stale pointer line (**D66**) is in
  [index-drift-fixes.md](index-drift-fixes.md)
- What composition reports, in [composition-reports.md](composition-reports.md)
  — **D34** presence authority · **D35** the welded-line refusal · **D57** the
  mount reports its composed size against the loader cutoff
- The authoring-time sync, in [index-authoring-sync.md](index-authoring-sync.md)
  — **D38** the one-way sync · **D39** the routing-key advisories · **D40**
  pre-existing drift
- The authoring guidance, in
  [memory-authoring-guidance.md](memory-authoring-guidance.md) — **D47**
  authoring guidance as a skill, curation as a command · **D48** its invocation
  at the moments that act on facts already written · **D69** the owned-projects
  inventory and the per-fact existence question at the gate
- Stores, in [tier-stores.md](tier-stores.md) — **D42** tier lockstep · **D43**
  the tier gitlink and the take. Both assume the detached-at-`live` branch
  model, which is D41, in [branch-model.md](branch-model.md).
- Take and compose, in [take-and-compose.md](take-and-compose.md) — **D77**
  tiers first, root last, one end compose · **D78** the three-way compose-up
  against the index's gitlink; a tier ahead of it outside a take is refused.
- Tier merges, in [tier-conflicts.md](tier-conflicts.md) — **D44** shared-tier
  conflicts resolve semantically; memory merges as prose, indexes entry-wise.
- Defective arriving indexes, in
  [tier-arrival-repair.md](tier-arrival-repair.md) — **D52** the take repairs an
  arrival the root cannot adopt, and a merged index that fails the check does
  not land

**D26 — The root index one-liner is canonical; frontmatter is a secondary
surface**

*Empirical grounding (retrieval instrumentation, 2026-07-14; full evidence trail
in `docs/references/cc-memory-retrieval.md`).* CC auto-recall was characterized
in both `--print` and a real interactive (tmux PTY) session against a scratch
`autoMemoryDirectory`:

- Only the **root `MEMORY.md`** is always-loaded; a nested `team/MEMORY.md` is
  **not** auto-loaded.
- Bodies are **not** bulk-loaded. Recall is a **tool-gated `Read`** of a
  selected file (surfaced interactively as "Recalled 1 memory"; an auto-issued,
  empty-thinking Read in the transcript), steered by the root index. Disable
  file tools → no body, in both modes. That is the 2.1.209 shape; at 2.1.258 the
  harness reads the selected file itself and injects it as a `relevant_memories`
  attachment, behind a flag that is off by default (`cc-memory-retrieval.md`,
  last section).
- A file listed in the root index recalls reliably (100% in probes); an
  unindexed/subdir-only file relies on the agent grepping to discover it (~75%).
- **Both** the root one-liner **and** the per-file frontmatter `description`
  feed CC's selection classifier — each an independent lever (U1) — but only the
  always-loaded index line is *reliably* recall-reachable.

Consequence: a tier's facts become reliably recall-reachable
**iff their pointers appear in the root `MEMORY.md`**, regardless of where the
bodies physically live.

**Two surfaces, bidirectional drift — the index line is canonical.** A memory
file carries its pointer text twice: the root `MEMORY.md` one-liner and the
frontmatter `description`. These **drift apart bidirectionally** — the agent
only ever has the root index loaded, so it revises whichever surface it is
looking at and the other goes stale, in *both* directions (evidence, from a
git-history audit of this repo's own memory:
`feedback_memory_retrieval_in_practice` kept a fresh index line over stale
frontmatter; `reference_git_hook_env_leak` was the reverse — corrected
frontmatter/body, stale index line). Neither surface is a reliable single source
of truth, and judging which of two divergent texts is fresher is a *semantic*
call, not a string op. So the **root index one-liner is treated as canonical** —
agent-curated, always-loaded, and the reliable retrieval lever; the frontmatter
`description` is a secondary, weaker match-surface.
**No mechanism derives the index text from frontmatter** — deriving it would
clobber curated lines and re-inject stale text
([index-authoring-sync.md](index-authoring-sync.md)'s Rejected alternatives).

**D27 — Tiers materialize as nested submodules, discovered by enclosure**

Each tier is a git submodule mounted *inside* the project's memory submodule at
a free-form path (`memory/ddaanet`, …). It reuses the existing init, FR11 commit
path, and push-lockstep machinery — a submodule-within-a-submodule, more nesting
of an already-solved problem (D11 carries the linked-worktree scar tissue).
Discovery is by **enclosure, not name**, and the asymmetry with the parent level
is load-bearing: the parent picks *one* submodule out of possibly many by the
fixed name `gitlore-memory` (the `GITLORE_SUBMODULE_NAME` constant, resolved to
a path through `.gitmodules`), so a repo's unrelated submodules stay foreign;
but a submodule nested *inside the memory store* is a tier *by definition* —
`SessionStart` enumerates the memory submodule's own `memory/.gitmodules` and
treats every entry as a tier, except a path that is empty, absolute or holds a
`..` segment or a newline, which `gitlore_tier_paths` does not list. No
tier-name constant exists, nor should one: at the memory level the enclosure is
the signal, which is why "don't hardcode the tier name" falls out for free. The
first concrete tier is org-scoped `ddaanet`; a truly-global tier waits until
there is anyone to share it with.

**D28 — Routing is a generation choice, not a content classifier**

Which tier a new fact belongs to is a *generation* choice the authoring agent
owns, guided by the standing SessionStart `additionalContext` (the D70
orientation block): portable facts → the appropriate `memory/<tier>/`, project
facts → `memory/`. The directory *is* the tier *is* the submodule, so the FR11
commit covers whichever submodule the file landed in, and no shell logic
inspects a fact's content to route it. D7 governs *detection*, and where to file
a fact you are already authoring is not detection.
**The per-tier routing guidance is self-describing and travels:** each tier
states what it is for in its own `memory/<tier>/MEMORY.md` frontmatter
`description:`, authored once by whoever owns the tier and identical in every
consuming repo — the DRY a per-consumer routing manifest would break — and
`SessionStart` reports the *active* tiers' descriptions into
`additionalContext`. Composition only ever moves `- […]` pointer lines, so this
frontmatter is never spliced: "what the tier is for" is intrinsic and travels,
"which tiers are active here and in what order" is the local manifest. The
guidance rides `additionalContext`, model-only per D14 and observed not to
inject under `--print`, so a missed guidance misfiles a global fact into the
project tier — self-correctable, never corruption.

## Rejected alternatives

**A flat merge-everything store** (one shared directory for all repos). Blows
the always-loaded root-index budget and loads N irrelevant projects' facts every
session. Recall is on-demand, so a large tier is free *if* it is surfaced by
selection — tiered composition keeps bodies on-demand and splices only pointers
into the root index (D29).

**A content classifier routing each new fact to global-vs-project.** Puts model
reasoning on the write path to inspect a fact's content. Where to file a fact
you are already authoring is a generation choice: the agent picks the directory,
the directory is the submodule (D28).
