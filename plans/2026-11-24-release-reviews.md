# Release reviews of dev, 2026-11-24

Release step 3 of `edify:release`, over `main...dev` at `b336709d`. The Fable
code review is held until 2026-11-25; triage (step 4) waits for it. Severities
are the reviewers', not yet triaged.

## Codex (adversarial)

# Codex Adversarial Review

Target: branch diff against main Verdict: needs-attention

Block on the bookkeeping commit's snapshot race. Shell syntax checks passed; the
read-only sandbox prevented temporary fixtures and Bats execution.

Findings:
- [high] Bookkeeping commits can overwrite a concurrent memory commit
  (scripts/lib/resolve-commit-takes.sh:99-110) The scratch MEMORY.md is composed
  from an earlier HEAD (lines 52–83), but this block reads HEAD again and
  installs that older composed blob over it. If another session commits a
  memory-index change between those steps, this commit silently removes its
  lines instead of detecting the changed base. It then advances live; a
  subsequent failure leaves that rollback publishable. The tier snapshot is also
  mutable: lines 72–73 point scratch tiers at their real gitdirs, and
  gitlore_compose_merge_tiers rereads their HEAD, potentially composing a
  different commit from the gitlink captured in records. These are statically
  traced interleavings; the existing tests do not exercise concurrent movement.
  Recommendation: Capture one root commit and each selected tier SHA, use those
  immutable IDs throughout composition and tree construction, and install the
  resulting commit with a compare-and-swap against the captured root HEAD. Abort
  or rebuild if it changed.

Next steps:
- Add deterministic regression tests that advance root HEAD and tier HEAD during
  bookkeeping composition.
exit 0
## Plugin validator and skill reviewer

Plugin validator, 2026-11-24, on dev b336709d. Findings: (1) medium
scripts/cc-hooks/subagent-start.sh:13,21 malformed/empty payload -> jq exit 5
under set -e, hook exits non-zero with jq error; fix `|| exit 0` like
edit-weld-post.sh:20. (2) low subagent-start.sh:25-28 memory registered but not
checked out -> points subagents at missing MEMORY.md; add [ -f
"$store/MEMORY.md" ] || exit 0. (3) low cc-hooks source "/scripts/lib/..." when CLAUDE_PLUGIN_ROOT unset. (4) low plugin.json license MIT but no root LICENSE. (5) low agents/memory-merger.md no model/color/examples. (6) low skills/resolve SKILL.md:18,85 and commands/install.md:19-21 rely on ${CLAUDE_PLUGIN_ROOT}
substitution in skill text, unrecorded. (7) low commands add-tier/index-audit no
argument-hint. (8) low long skill descriptions (push 469, recall 457, merge
390).

Skill reviewer, 2026-11-24, dev b336709d (no shell; reviewed all skills/ +
commands). Part 1: (1) medium skills/memory-writing/SKILL.md:26-29 Q1 "Is there
an incident? No incident, no entry" vs line 10 / Q7 (line 71) "incident out of
the body": at a gate a well-stripped fact fails Q1 read literally; should ask
whether something happened that prompted it. (2) medium
skills/memory-writing/references/tier-routing.md:26 "keep the prose that names
the incident" contradicts SKILL.md §2/Q7. (3) medium
skills/commit/SKILL.md:102-103 redraft-on-"changes and no section" applies only
to the retry after gitlore-compose, but scripts/commit-memory.sh:215,:218 give
it on first run; also :218 root wording differs from the quoted phrase. (4) low
skills/commit/SKILL.md:4 allowed-tools lacks Read/Edit for review fixes. (5) low
skills/commit/SKILL.md:82-87 "it" before naming gitlore-commit;
fallback-from-root conflicts with template cd. Part 2: (6) low
commands/index-audit.md:66 "inverts the audit in §4" should be §3. (7) medium
commands/index-audit.md:107-117 pre-edit capture reads git show HEAD:MEMORY.md,
not the working file; uncommitted index edits counted as this pass's; require a
clean store or copy the working file. (8) low commands/install.md step 4 "FR11
approval gate" internal id. (9) low
skills/memory-writing/references/file-shape.md:39-41 cites §7 for a rule §7 does
not state (it is in index-audit §2). (10) low memory-writing SKILL.md §3/§4 and
§5/§6 pairs share targets. (11) low memory-writing SKILL.md 9544 bytes near
10000 cap. (12) low skills/recall/SKILL.md:15-19 reports missing store line as
fault when gitlore disabled. (13) low descriptions lack user phrasing.

## Settled before triage

Skill reviewer (1) and (2), the incident wording in memory-writing: my human
partner's rule (2026-11-24) is that a fact that is nothing but its incident is
dropped and an incident may stay as supporting evidence; applied in 91e4ce40,
§2's form for a kept incident in 74432923, both reviewed to lows only.
