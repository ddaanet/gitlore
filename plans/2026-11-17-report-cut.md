# Report: the shared-tier cut

Status: done. My human partner approved the cut's summary on 2026-11-18 and the
cut is committed.

2026-11-17. Working tree only, nothing committed or staged. Pre-cut copies:
`/tmp/claude/gitlore-shared-claude/{shared-claude.before.md,cutwork/}`.
`C=~/.claude/plugins/cache/ddaanet` below; every grep ran against the installed
copy (craft 0.3.1, plugin-craft 0.2.1, sandbox-lies 0.4.1, shell-scripting
0.7.0, edify 0.4.0) or this repo's `skills/`.

## Sizes

- `memory/ddaanet/shared-claude.md`: 32805 -> 16986 bytes (15333 after the cut,
  before four review rounds restored text); `## Dispatch`, `## Tests` and the
  brief section's heading dropped.
- Root `memory/MEMORY.md`: 24095 -> 9195 bytes (42 lines removed net: one added,
  the stale-shim fact's; three re-texted).
- Tier: 70 facts -> 26 (plus `MEMORY.md` and `shared-claude.md`).

## shared-claude.md, rule by rule

Cut, destination confirmed (grep, hit file):

- Dispatch seam -> stub "Dispatch through `edify:dispatch`", placed under
  Standing defaults where "Directives emitted…" stood. Greps in
  `$C/edify/0.4.0/skills/dispatch/SKILL.md`: `absolute paths|self-contained`,
  `output file|transcript`, `rung above`, the model table rows (`| Fable |`,
  `| Opus |`), `mutation loops`, `150k`, `batching`, `orchestrat`, `full suite`,
  `name.*unset` — all hit. Round 5: the transcript sentence is dropped after
  three rounds on it; `edify:dispatch` carries the qualified form.
- Review seam -> stub "Each content commit is reviewed as it lands", in the
  place of "Three review levels". Its "fixed in a commit of their own" now
  agrees with `feedback-atomic-commits` rule 2 (review fix there). Second round:
  high and medium findings fixed in a commit of their own, lows declined, doc
  drift fixed without a re-review; the VERSION clause reads "in
  claude-plugin-dev and in a plugin whose `plugin-dev/VERSION` is 0.16.0 or
  later". `code-review medium`, `SendMessage`, `list is closed` hit
  `edify/0.4.0/skills/review/SKILL.md` ("Each commit is reviewed as it lands",
  "Never ask whether to move `main`" there too); `0.16.0` hits
  `skills/release/SKILL.md:85`, which also holds the pre-0.16 checkout/ff steps.
- Tests seam: the six rules hit
  `craft/0.3.1/skills/test-discipline/references/suite-contents.md`
  (`Automate by default`, `small markup`, `Grep the suite`,
  `skipped test is a dead test`, `Dogfood the day it ships`,
  `failure reporting`); "Never bundle" hits `test-discipline/SKILL.md`
  (`bundle`). Whitespace rule moved whole; the cut's "Severity claims from
  reading are guesses…" removal is undone in round 4, since no installed skill
  carries it (`defect on sight` also hits shell-gotchas `robustness.md:162`)
  (`NUL-delimited|-print0` hits
  `shell-scripting/0.7.0/skills/shell-gotchas/references/robustness.md`), moved
  to the end of `## Code`.
- Skill-design seam: `harness`, `Skill or command`, `denial could stop` hit
  `plugin-craft/0.2.1/skills/skill-authoring/SKILL.md`. "Always-on context…"
  keeps its first two sentences and, from round 4, the "A gate that emits its
  own instructions is invoked, not pre-satisfied" sentences through "not a
  licence to fire a destructive command and read the error": a prohibition on
  hand-reconstructing a gate's output stays always-on. Only the ceremony
  sentence is cut (`ceremony` hits
  `craft/0.3.1/skills/directive-writing/references/always-on-context.md`).
- "20000 bytes caps…": seam-map short form; round 5 merges its two `size.exempt`
  sentences into one: never the alternative to the split, only a split already
  planned, its end named in the reason. `when-needed|size.exempt|oversized-file`
  hits `craft/0.3.1/skills/plan-contracts/references/contracts-and-size.md`.
- "Phantom dotfiles": seam-map short form; round 5 replaces the name list with
  the rule (zero-byte or char-device dotfiles and `.claude/*` entries in a repo
  root or a sandboxed call's directory), so no list reads as closed.
  `never delete, commit or report` hits
  `sandbox-lies/0.4.1/skills/sandbox-lies/references/masks-and-gates.md`.
- Brief section: short form as the last bullet of "Working with my human
  partner", heading dropped.
- "After a compaction…": cut outright (decided 2026-11-17).
- "Recall reads two routing tables": kept whole in its original place (review
  fix; see "Deferred to gitlore's release"). Its "maintained copy" clause is
  therefore still carried. Second round: "now ship as `craft` skills" reads "now
  ship as installed plugin skills", since five plugins carry them.
- "No volatile git state": kept whole (review fix; see "Deferred to gitlore's
  release").
- "Never `--no-verify`": first two sentences kept, stale-shim remedy cut.
  Evidence, `scripts/lib/util.sh` (`gitlore_emit_hook_wrapper`), lines 111-112:
  `gitlore skipped: hooks dir is stale (plugin upgraded; cache GC'd).` and
  `Relaunch Claude Code in this repo with 'claude -c' to refresh the hooks dir, then retry.`
  Second round: the shim exits 0 (line 113), so the push goes through and
  publishes no memory; the agent-runnable remedy moved to a new tier fact,
  `gitlore-stale-hook-shim`, keyed on `gitlore skipped: hooks dir is stale`
  (`scripts/cc-hooks/session-start.sh:114` repoints `gitlore.hooksDir`).
- "A commit carries everything…": first three sentences kept. The bookkeeping
  half and the behaviour-change sentence that qualifies it went into
  `feedback-atomic-commits.md` rule 3, which gains the unpushed condition.

Kept (destination does not carry it):

- "Never hand-edit a vendored subtree": checked in this repo's vendored toolkit,
  0.13.0. `plugin-dev/version-guard.sh` guards only `plugin.json`'s `.version`
  (its header: "Refuses any edit that changes plugin.json's .version"); no
  script in `plugin-dev/` refuses an edit under `plugin-dev/`, so there is no
  refusal line naming the dist-tag remedy.
- "Micro is a deliberate choice": destination (another repo's `CLAUDE.md`) not
  yet written.

Round 4: "My human partner owns branching" gains "A plan my human partner
approved that names a separate branch is the prompt to create it", the exception
the cut review rule carried.

Dangling fix: "My human partner owns branching" said "the release sequence below
is standing consent"; "below" now pointed at nothing, so it reads "the release
sequence in `edify:release`". No other rule was reworded or re-wrapped.

## Tier facts, links fixed

Both sections are in `plans/2026-11-17-report-cut-facts.md`, for size.

## Deferred to gitlore's release

The installed gitlore is 0.12.1; `skills/recall`'s installed-skill matching
step, `skills/memory-writing`'s `references/frontmatter-fields.md` and currency
clauses, and `skills/push`'s placeholder-url paragraph exist only on gitlore's
unreleased `dev`. Until gitlore ships `dev`'s skills, these four stay as they
were before the cut, and are cut once it does:

1. shared-claude rule "Recall reads two routing tables" (whole).
2. shared-claude rule "No volatile git state in memory files" (whole).
3. `ddaanet/cc-memory-frontmatter-stamping.md` and its root index line.
4. `ddaanet/gitlore-placeholder-remote-is-by-design.md` and its root index line.

## Checks

After the review fixes:

- `check-memory-hygiene.py --warnings` (after the fifth round): every blocking
  check 0 (29 facts, 147 files); warnings deictic 8, all on lines neither pass
  wrote; dangling-wikilink 1, pre-existing
  (`probe-state-normal-path-before-fixing.md:27`).
- `just check-size`: pass (cap 20000: 397 files; hub cap 10000: 6 SKILL.md;
  size.exempt 0 entries).
- Every `ddaanet/<file>.md` named in `memory/MEMORY.md` exists. Per-slug grep of
  every deleted slug across `memory/`: no hit; the three restored or re-added
  files hold no `[[link]]` and no `edify` mention.
- `wc -c memory/ddaanet/shared-claude.md`: 16986.
- The 4KB recall-limit warning did not fire: every write went through Bash.

## Review rounds

Findings as sent to this agent after the coordinator's triage:

1. 7 accepted (restored deferred items, mask qualifier, commit-rule
   contradiction, lost routing, stale header, duplicate pointer, stamps); 1
   declined: by design (a routing stub is how a procedure defers).
2. 9 accepted (routing literals, contradictions with other facts, stale wording,
   new stale-shim fact); 1 declined: trade the seam map accepted (jq description
   trigger).
3. 2 accepted (wrong claim about the install fetch, copied `originSessionId`).
4. 7 sent, 6 accepted (restored always-on sentences, routing moments, second
   shim literal, transcript wording); 1 not applied: claim not borne out by the
   source (empty edify directories).
5. 4 accepted (open-list rules stated as rules, sentence dropped after three
   rounds, shim fresh-process sentence); 0 declined.

## Open points for my human partner

Points 1 and 2 are settled; moved to `plans/2026-11-17-report-cut-facts.md`.

3. The "maintained copy" clause of the recall rule is back with the whole rule,
   and goes again with the deferred cut, since gitlore's recall skill does not
   carry it. Default: let it go then.
4. `sandbox-effects` was kept for its revdiff residue under the brief's general
   no-hit-means-keep rule, though the brief named only Linux-leftover content as
   a reason to keep it. Default: keep it; deleting it loses only the revdiff
   symptom.
5. Round 4 item 7 not applied: `/Users/david/code/edify` holds
   `skills/requirements/` and `agents/guides/` only as empty, untracked
   directories (`git ls-files` lists neither; installed 0.4.0 has neither), so
   the `owned-projects` edify row was left as is. Default: add them once edify
   commits content there.

## Left undone

The commit (by design). The root-store link is fixed (coordinator's go).

## Draft summary

```text
== ddaanet ==

Retire the rules and facts the released skills now carry

**Update ddaanet/shared-claude:** cut to the rules with no narrower trigger than any session, 32.8KB to 17.0KB, in the cut my human partner approved on 2026-11-17, which also covers every removal below, each made once its destination was released and installed. The dispatch, review, test and skill-design rules left once edify 0.4.0, craft 0.3.1 and plugin-craft 0.2.1 shipped them; the compaction rule went by my human partner's decision; the recall rule and the volatile-state rule stay whole until gitlore releases the skills that carry them; the stale-shim remedy moved to a tier fact keyed on the line the shim now prints; the dispatch and review stubs keep the qualifiers a reader acts on (the severity triage and doc-drift exception, claude-plugin-dev beside the 0.16.0 plugins), the branching rule keeps the approved-plan exception, and the gate-invocation and spaced-input sentences stay, since no installed skill carries them as always-on; the phantom-dotfiles rule states the mask rule instead of a list of names; the size-cap rule carries my human partner's 2026-11-17 `size.exempt` decision.

**Update ddaanet/feedback-atomic-commits:** rule 3 takes the bookkeeping half of shared-claude's commit rule. The old wording amended unconditionally, which rewrites a commit others may have pulled; the shared rule always had the unpushed condition. Rule 2 now makes a fix for a review finding a commit of its own, never an amend, because the per-commit review loop reviews the fix commit; the review rule and this fact prescribed opposite actions. Rule 3 no longer folds bookkeeping into an unrelated pending topic: it amends into the previous commit when it belongs there by topic and that commit is unpushed, and otherwise rides the next commit it belongs to, as `~/.claude/CLAUDE.md` states.

**Update ddaanet/owned-projects:** the edify row described the retired Python CLI and pipeline, which edify 0.4.0 removed; the plugin-craft and shell-scripting rows missed skills added in plugin-craft 0.2.0 and shell-scripting 0.7.0.

**Reduce ddaanet/sandbox-effects:** sandbox-lies 0.4.1 carries the mask leak and the zellij cause and fix; only the revdiff launcher's silent exit, which nothing installed names, stays, with its index line routing on zellij's `There is no active session!` as well.

**Update ddaanet/transcripts-are-ground-truth:** its link pointed at a fact retired to `plugin-craft:verifying-plugin-changes`.

**Update ddaanet/cc-worktree-memory-freeze:** its link pointed at a fact retired to `plugin-craft:session-transcripts`; the closing line now names the node there, `references/locating.md`, that carries the project-directory encoding, and drops a pointer the bullet above it already gives; D10 is named as gitlore's, since the tier is read from other repositories.

**Update ddaanet/claude-plugin-dev:** reduced to the vendoring and its install and update moments, the manual's path, the first-install README and the ``Recipe `release` has unknown dependency `prerelease` `` error as `just` prints it, which no other index line routes; its edify sentence described a release flow edify no longer has.

**Add ddaanet/gitlore-stale-hook-shim:** a push printing `gitlore skipped: hooks dir is stale` exits 0 and publishes no memory; the fact routes on it and on the older shim's `exec: … not found` failure, and gives the remedy an agent can run, which the mid-session upgrade hook's repair warning does not forbid, which shared-claude's no-verify rule carried until the cut.

**Update ddaanet/markdown-reflow-gate:** its link cited a shared-claude sentence the cut moved to `craft:plan-contracts`.

**Remove ddaanet/cc-subagent-approval:** now in `edify:dispatch` `references/`, same basename, since edify 0.4.0.

**Remove ddaanet/cc-named-delegate-handback-lost:** now in `edify:dispatch` `references/`, same basename, since edify 0.4.0.

**Remove ddaanet/cc-nested-subagent-spawning:** now in `edify:dispatch` `references/`, same basename, since edify 0.4.0.

**Remove ddaanet/cc-async-task-notification-quirks:** now in `edify:dispatch` `references/`, same basename, since edify 0.4.0.

**Remove ddaanet/cc-bash-background-no-duration-cap:** now in `edify:dispatch` `references/`, same basename, since edify 0.4.0.

**Remove ddaanet/token-counting:** now in the `edify:token-counting` skill (edify 0.4.0), around `bin/edify-count-tokens`.

**Remove ddaanet/git-add-untracked-deletion:** now in `shell-scripting:git-gotchas` (0.7.0).

**Remove ddaanet/git-checkout-clears-merge-state:** now in `shell-scripting:git-gotchas` (0.7.0). Probes on git 2.47.3 showed it wrong: cherry-pick and revert pointers draw a warning and `BISECT_LOG` survives.

**Remove ddaanet/git-replay-hooks:** now in `shell-scripting:git-gotchas` (0.7.0). Probes on git 2.47.3 showed it wrong: a failing `pre-commit` stops the replay rather than aborting it.

**Remove ddaanet/git-subtree-ensure-clean-unscoped:** now in `shell-scripting:git-gotchas` (0.7.0). Probes on git 2.47.3 showed it wrong: the check covers add, merge, pull and `split --rejoin` only, and refuses a staged change.

**Remove ddaanet/git-config-multivalued-read:** now in `shell-scripting:git-gotchas` (0.7.0). Probes on git 2.47.3 showed it wrong: an unbalanced `(` fails with status 6 and `-z --get-all` keeps a newline value whole.

**Remove ddaanet/git-protocol-file-allow:** now in `shell-scripting:git-gotchas` (0.7.0). Probes on git 2.47.3 showed it wrong: the env form does not survive the hook env unset.

**Remove ddaanet/git-ext-transport:** now in `shell-scripting:git-gotchas` (0.7.0). Probes on git 2.47.3 showed it wrong: `protocol.allow=always` enables `ext` too.

**Remove ddaanet/submodule-url-arrives-rewritten:** now in `shell-scripting:git-gotchas` (0.7.0). Probes on git 2.47.3 showed it wrong: a relative url resolves against the default remote when there is one.

**Remove ddaanet/gate-cache-must-cover-every-check:** now in `shell-scripting:just-gotchas` `references/gate-design.md` (0.7.0). Probes showed it wrong: the toolkit hashes a gitlink by name only.

**Remove ddaanet/bash-prolog-common-foundations:** now in `shell-scripting:just-gotchas` `references/gate-design.md` (0.7.0). Probes showed it wrong: the toolkit helper is `check-sentinel` with sentinels under the git dir.

**Remove ddaanet/perf-fix-check-parallelism-assumption:** now in `shell-scripting:just-gotchas` `references/gate-design.md` (0.7.0).

**Remove ddaanet/cc-plugin-dir-edits-sensitive:** now in `plugin-craft:verifying-plugin-changes` `references/plugin-dir-edits.md` (0.2.1).

**Remove ddaanet/cc-plugin-dirs-env-var:** now in `plugin-craft:verifying-plugin-changes` `references/plugin-dir-edits.md` (0.2.1).

**Remove ddaanet/cc-agent-discovery:** now in `plugin-craft:verifying-plugin-changes` `references/loading-symptoms.md` (0.2.1).

**Remove ddaanet/cc-command-namespacing:** now in `plugin-craft:verifying-plugin-changes` `references/loading-symptoms.md` (0.2.1).

**Remove ddaanet/project-hooks-launch-dir:** now in `plugin-craft:verifying-plugin-changes` `references/loading-symptoms.md` (0.2.1).

**Remove ddaanet/cc-rules-paths-loading:** now in `plugin-craft:verifying-plugin-changes` `references/loading-symptoms.md` (0.2.1).

**Remove ddaanet/subagent-skips-at-import-expansion:** now in `plugin-craft:verifying-plugin-changes` `references/loading-symptoms.md` (0.2.1).

**Remove ddaanet/verify-restart-before-structural-diagnosis:** now in `plugin-craft:verifying-plugin-changes` `references/loading-symptoms.md` (0.2.1).

**Remove ddaanet/plugin-recurse-clone:** now in `plugin-craft:plugin-creation` `references/install-and-config.md` (0.2.1).

**Remove ddaanet/settings-json-unknown-field-validator:** now in `plugin-craft:plugin-creation` `references/install-and-config.md` (0.2.1).

**Remove ddaanet/cc-mods-api:** now in `plugin-craft:hook-authoring` `references/mods.md` (0.2.1).

**Remove ddaanet/cc-mods-driving-commands:** now in `plugin-craft:hook-authoring` `references/mods.md` (0.2.1).

**Remove ddaanet/frontmatter-hooks-trust-key-exact:** now in `plugin-craft:hook-authoring` `references/plugin-agent-containment.md` (0.2.1).

**Remove ddaanet/frontmatter-hooks-dispatch-name-demotes:** now in `plugin-craft:hook-authoring` `references/plugin-agent-containment.md` (0.2.1).

**Remove ddaanet/frontmatter-hooks-two-silent-gates:** now in `plugin-craft:hook-authoring` `references/plugin-agent-containment.md` (0.2.1).

**Remove ddaanet/sessionstart-resume-cwd:** now in `plugin-craft:hook-authoring` (0.2.1), `input-and-harness.md` and `output-channels.md`.

**Remove ddaanet/session-title-customtitle:** now in `plugin-craft:hook-authoring` (0.2.1), `input-and-harness.md` and `output-channels.md`.

**Remove ddaanet/session-jsonl-schema:** now in the `plugin-craft:session-transcripts` skill (0.2.1).

**Remove ddaanet/jsonl-slash-command-shape:** now in the `plugin-craft:session-transcripts` skill (0.2.1).

**Remove ddaanet/jsonl-sidechain-segregation:** now in the `plugin-craft:session-transcripts` skill (0.2.1).

**Remove ddaanet/cc-project-dir-encoding:** now in the `plugin-craft:session-transcripts` skill (0.2.1).

**Remove ddaanet/jsonl-reader-type-guard:** now in the `plugin-craft:session-transcripts` skill (0.2.1).

**Remove ddaanet/jq-index-bytes-vs-slice-codepoints:** now in the `plugin-craft:session-transcripts` skill (0.2.1).

**Remove ddaanet/bash-tool-set-e-inert:** now in `sandbox-lies:sandbox-lies` `references/` (0.4.1).

**Remove ddaanet/cc-grep-shell-function:** now in `sandbox-lies:sandbox-lies` `references/` (0.4.1).

**Remove ddaanet/bang-shell-shared-cwd:** now in `sandbox-lies:sandbox-lies` `references/` (0.4.1).

**Remove ddaanet/classifier-denied-self-config:** now in `sandbox-lies:sandbox-lies` `references/` (0.4.1).

**Remove ddaanet/edify-release-flow:** edify 0.4.0 vendors the claude-plugin-dev toolkit, so the fact described a release flow that no longer exists.

== memory ==

Point a link at the skill that carries a retired tier fact

**Update skill-eval-exercises-the-trigger:** its link pointed at a retired tier fact, `jsonl-slash-command-shape`, now in `plugin-craft:session-transcripts`.
```
