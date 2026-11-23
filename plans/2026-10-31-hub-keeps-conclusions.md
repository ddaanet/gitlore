Provenance: dropped for gitlore by a session in the craft repository on
2026-10-31; promoted from `inbox/` to `plans/` on 2026-11-22. The brief below is
kept as written; the sections after it are added.

## Brief: craft no longer recommends a `docs/decisions.md` split

2026-10-31. From a craft session. A change to the guidance this repo's design
doc follows; nothing here was edited and nothing is asked beyond a triage.

### Decisions

- craft's `design-doc-writing` skill, node
  `references/splitting-an-oversized-doc.md`, section "The hub has a floor, and
  it arrives early", no longer prescribes moving the conclusions out of the
  design hub into `docs/decisions.md` with pointer stubs left behind (craft
  commit "design-doc-writing: the hub keeps every conclusion at the floor").
- The rule now: the conclusions — one line per standing decision — are the
  system overview and stay in the hub. What moves out at the floor is the
  argument embedded in a conclusion bullet (the mechanism, the motivating bug,
  the "because" clause, the measurement), into the node that owns the decision.
  Each bullet keeps its conclusion, its invariant and its pointer.
- Why, in my human partner's words: "splitting decisions.md and reading it every
  time (it's the core of the design, right?) works around the intent of the
  cap", and "The logic was to keep the conclusions in the design doc, because
  that's all that has to be true." A decisions index read whole on the way to
  any decision is the hub under another name: the cut meets the cap without
  reducing what is read.
- A hub still over its cap at that floor has a decision group that has become a
  subsystem: one hub entry for the cluster, its sub-decisions concluding in its
  node.
- craft ruled that the guidance stops recommending the shape. It did not rule
  that existing adopters must migrate: whether and when this repo folds
  `docs/decisions.md` back is this repo's call.

### Constraints

- Folding back as-is overshoots: `docs/design.md` (326 lines, 19435 bytes) plus
  `docs/decisions.md` (281 lines, 16269 bytes) is about 607 lines. A fold only
  lands under the cap if the bullet audit above moves enough argument out first,
  so measure after the audit rather than estimating.
- `tools/check-docs-links.py` and `tools/check_docs_decisions.py` read the
  conclusions from `docs/decisions.md`; a fold retargets them to the hub.

### Rejected approaches

- Demoting each conclusion into its node's opening summary — rejected in craft
  before this change and still: a reader weighing a new decision needs every
  conclusion in front of them.

### Additional context

- The measurement behind the rule: claude-plugin-dev moved the argument out of
  all 67 of its hub bullets into its `docs/references/` nodes and landed its hub
  under its cap without a decisions file.
- claude-plugin-dev's toolkit is moving the size cap from lines to bytes
  (`check-size.sh`, not yet in a dist release), so any measured fold should be
  re-checked against whichever cap this repo gates on.

### Status of the brief's claims (2026-11-22)

- Stale sizes: the brief measured `docs/design.md` at 326 lines and 19435 bytes
  and `docs/decisions.md` at 281 lines and 16269 bytes. Today they are 273 lines
  and 15807 bytes, and 316 lines and 18419 bytes. The brief's "about 607 lines"
  is 589 lines now.
- The brief's note that the toolkit was moving the size cap from lines to bytes
  is settled: the repo gates on bytes through `plugin-dev/check-size.sh`
  (plugin-dev `VERSION` 0.17.0), 20000 for a design doc.

### Verified on 2026-11-22

- `wc -c docs/design.md docs/decisions.md` gives 15807 + 18419 = 34226 bytes,
  against the 20000 cap. A fold lands under it only after at least 14226 bytes
  of argument has moved out into `docs/references/` nodes, measured after the
  audit and not estimated.
- `tools/check-docs-links.py` (line 4, 49, 109) and
  `tools/check_docs_decisions.py` (line 23, `DECISIONS`) read the conclusions
  from `docs/decisions.md`; a fold retargets both.
- `CLAUDE.md` lines 8-12 still describe `docs/decisions.md` as the decisions
  index read whole before a new decision.
- `plans/2026-11-23-design-questions.md` covers this in its "Fold
  `docs/decisions.md` into the hub?" entry, which points at this plan.

### Design fork (awaiting my human partner)

Whether to fold `docs/decisions.md` into the hub at all. What they do: read the
decisions index whole before weighing a new decision, as `CLAUDE.md` instructs.
What happens: that read is `design.md` plus `decisions.md`, 34226 bytes, so the
split meets the 20000 cap without reducing what is read. Why that is wrong, per
craft's current guidance: the conclusions are the system overview and belong in
the hub, with the argument moved to the nodes. Why it may not be worth doing
here: the split works, the gates pass, and the fold costs a bullet audit of
every decision plus a retarget of two tools. craft did not require adopters to
migrate. This plan decides whether; it does not start the how. Default: defer,
and drop this plan if the split stays for good.

### Tasks

Only after a yes to the fork, in this order.

1. Audit the bullets.
   - Done when: each of the standing decisions in `docs/decisions.md` has its
     argument (mechanism, motivating bug, "because" clause, measurement) in the
     node that owns it, with the bullet keeping its conclusion, invariant and
     pointer. A decision group that has become a subsystem has one hub entry and
     its sub-decisions conclude in its node.
   - Checked by: `wc -c` of the hub plus the conclusions stays under 20000, and
     `tools/check-docs-links.py` (run by `just precommit`) passes with the
     argument at its new home.
2. Fold and retarget.
   - Done when: the conclusions live in `docs/design.md`, `docs/decisions.md` is
     gone with every inbound reference, `check-docs-links.py` and
     `check_docs_decisions.py` read the hub, and `CLAUDE.md` describes the hub.
   - Checked by: `just precommit`, and `grep -rn 'decisions.md'` outside frozen
     plans finds nothing.
