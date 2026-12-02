---
description: 'Curate the memory index store-wide: measure it against the 200-line and byte limits, relocate, retire or merge entries, audit the diff for lost routing. Use when the user asks for a curation pass, including after a size notice or a report that only part of MEMORY.md was loaded; neither starts one by itself.'
allowed-tools: ["Bash", "Read", "Edit", "Write", "Agent"]
---

# /gitlore:index-audit

A single fact is the `gitlore:memory-writing` skill's, not this pass's.

Claude Code preloads the root `memory/MEMORY.md` by default, cut at 200 lines,
then at the last newline within 25,000 characters (UTF-16 code units, not
bytes), and a `> WARNING: MEMORY.md is ...` line in the session's context says
only part of it was loaded. With `CLAUDE_MEMORY_STORES` set, and under Mistral
Vibe, nothing is preloaded and the first recall reads the index whole; a Read
meets neither cap. Either way a session pays for every byte it holds. A cut
loses the project's own lines, since composition puts tier blocks first and
the project's own lines last. gitlore's own check
(past 200 lines, past 25,000 bytes, or at 80% of `GITLORE_INDEX_BUDGET_BYTES`,
25,600)
reports and never refuses. The index is O(N) against a fixed budget — at a
disciplined ~180 B per line it binds near 139 facts — so this pass recurs; it
is a decision about what the store should still contain, not a byte-shaving
exercise.

## 1. Measure

`<mempath>` in the blocks below is the absolute store path the line
`gitlore: the memory store is at …` in your context names; substitute it when running a
block, keeping the quotes around it, since the path can hold a space.

```
mempath="<mempath>"
wc -l -c "$mempath/MEMORY.md"
awk '{ print length, $0 }' "$mempath/MEMORY.md" | sort -rn | head -10 | cut -c1-120
```

`wc` prints lines, then bytes. The preload's 200-line cap applies to the first
number. Its 25,000-character cap applies to the second as a conservative proxy:
the byte count is never below the character count.

The index has to fit both caps. Over 200 lines, only fewer lines help, not
shorter ones.

For the size cap, cost is bytes, not lines. The longest entries are where
curation pays: five paragraph-length lines can be a fifth of the blob while
every terse line together is a rounding error.

Then read what sits ahead of the first pointer bullet:

```
mempath="<mempath>"
awk '/^- \[/ { exit } { print NR": "$0 }' "$mempath/MEMORY.md"
```

That span is preamble. Composition keeps it verbatim, never mirrors it into a
tier carrier and never checks it for a dead path, so it routes nothing — while
every session that holds the index pays for every byte of it. Past the scaffold's `# Memory Index`
heading it is waste; cut it. The costly case is a would-be entry that landed
there — a bullet not opening with its link — which reads as an index line,
spends its bytes, routes nothing, and is invisible to any pointer count such as
`grep -c '^- \['`, so that count undercounts the file a recall reads.
Convert it to pointer form or move it out. A non-bullet line *inside* the block
needs no eye: `index-compose.sh` already reports `interleaved non-bullet line N
inside the pointer block`.

## 2. Choose the lever

Three levers buy real headroom; two things that look like levers are not.

- **Relocate the acted-inline class.** A line with no lookup step — what
  model to name, how to answer a correction, what belongs in always-on
  context — was never index material. Move it to `CLAUDE.md` or the tier's
  conventions file, **whole, with its carve-outs**: read the fact's "how to
  apply", not just its line, because the exceptions live there and a rule
  that lost one is wrong in a place nothing routes past. Measured once: 24
  lines out freed 3,491 B, the largest lever available.
- **Retire.** The only lever that removes bytes, because a fact's triggers go
  with it. Verify the premise: "that workstream is finished" needs checking
  against what still ships — six facts once went out as a closed probe while
  two skills built on them were live. A retirement inverts the audit in §4:
  the literals are supposed to fall to zero, so the question is whether one
  falls to a single occurrence on an unrelated line.

  **Retiring a fact into a skill consumers install** is an extraction, and a
  `[[wikilink]]` / `memory/`-path check does not finish it: two classes survive
  that check and dangle for every consumer. *Internal requirement, decision and
  plan ids* (`FR5a`, `(D14)`, `NFR1`, `Plan 04 Step 6`) read as precision and
  resolve to nothing outside the repo whose spec defines them — drop the id and
  keep the date and the observation, which grounds the claim on its own. *Paths
  in another repository* — a test helper, a design doc, a `~/code/<repo>` path —
  keep the rule and the measurement and generalize the illustration: naming the
  *project* a finding came from is still evidence, naming a file the reader
  cannot open is not. So grep separately for
  `\b(FR[0-9]+[a-z]?|NFR[0-9]+|D[0-9]{1,2})\b`, for `/Users/` and `~/code/`, and
  for source extensions outside the shipping repo's own tree. `my human partner`
  is **not** in this set and ships as written; rewrite such a line only where it
  is separately an imperative-form violation, and then for that reason. Route
  the extracted files through a reviewer one rung above the extractor: diff the
  date tokens source-vs-output, where a frontmatter `modified:` stamp is the
  only one that should disappear, and leave identifier reachability to the
  reader — the mechanical check was green, once, while an Opus review returned
  two unresolvable internal ids as its only critical findings.
- **Merge for routing** — two entries competing on one trigger hand an agent
  half a rule. Never for headroom: the merged line must still carry both
  entries' literals, so three merges measured 39 B net and one left the index
  larger.

Not levers: **trimming lines** — a 32,405 → 24,316 B trim produced 58 audit
findings (misroutes, tokens at zero, rules that lost their exception, one line
rewritten into a false claim) and the repairs consumed almost all 8 KB it
bought, because prescriptions carry trigger literals and carve-outs live in
the prescription half; and **rewriting fact bodies** — applying the writing
rules to a sample moved the files 2% and the index by exactly zero, since the
two govern different surfaces.

Among the indexes, edit the root `<mempath>/MEMORY.md` only: tier carriers and
every touched file's `description:` follow from that edit. The exception is a
tier's last line in the root index, which is deleted from both indexes in one
batch. Removing a line deletes no file, so delete the file of a fact that was
relocated, retired or merged away in the same batch as its line.

## 3. Sweep the vocabulary before and after

Capture the pre-edit index before touching it, then compare word sets after
every batch of edits. Sweep plain words, not just backticked spans — bare
identifiers (`heredoc`, `precompact`, `mtime`, a model name) carry routing
weight without markup, and a backtick-only sweep once reported zero misroutes
where the plain-word sweep found four.

```
mempath="<mempath>"
git -C "$mempath" show HEAD:MEMORY.md > "${TMPDIR:-/tmp}/index-before"
awk '
  FNR == 1 { f++ }
  { split("", seen)
    for (i = 1; i <= NF; i++) if (!($i in seen)) { seen[$i] = 1; n[f, $i]++; words[$i] = 1 } }
  END { for (w in words) if (n[2, w] + 0 < n[1, w] + 0 && n[2, w] + 0 < 2) print n[1, w], n[2, w] + 0, w }
' "${TMPDIR:-/tmp}/index-before" "$mempath/MEMORY.md" | sort -k2,2n -k3
```

Each row is a word that lost lines and is now on one line or none: lines before,
lines after, word. Words are split on whitespace, so the same token with other
punctuation around it is another word, and a row at zero can still be on a line.
For each distinctive row, zero or one, strip the punctuation around the token
and read the lines that still hold it:
`grep -n -F -- '<token>' "<mempath>/MEMORY.md"`. Two failure grades:

- a token at **zero** — the memory is unreachable by that route;
- a token at **one, on a different line** — worse than deletion, because the
  survivor now misroutes: `index.lock` left only on a sandbox entry sends an
  agent hitting it inside a git hook to the wrong diagnosis.

A trigger that went missing in an unrelated earlier commit with no mention in
its message is not a divergence to weigh — restore it.

## 4. Dispatch two adversarial auditors

Self-review does not catch this: the author knows what each line means and
reads the trimmed version as adequate. Two auditors on different briefs find
disjoint classes (33 and 25 findings with little overlap, measured once).
Dispatch both against the diff, each briefed to falsify rather than confirm,
each writing to its own output file and replying with one line naming it.

**Brief A — trigger loss.** Given
`git -C "<mempath>" diff HEAD -- MEMORY.md`
and the word list §3 prints, falsify the claim that only elaboration was cut.
Report every literal that fell to zero; every literal now present on exactly
one line that points at a different fact than before; every line where a
condition was cut and a prescription kept; every collapsed disambiguation
("X vs Y" reduced to one side); every hook that now names a count rather than
a thing. When done, re-verify each finding against the AFTER text before
reporting, and re-read the diff once more for what the first pass missed.

**Brief B — meaning damage.** Given the same diff and read access to every
fact file a changed line points at, falsify the claim that every changed line
still says what its file says. Report every rule that lost an exception or
carve-out its file states; every inversion by truncation; every neutral
"X vs Y" that no longer says which side the memory lands on; every scope drift
(a rule now broader or narrower than its file); every line whose claim is now
false against its file. Same self-verification before reporting.

Read the two files, not the replies. Repair each confirmed finding in the
index line, not the fact file.

## 5. Review the whole submodule diff

Editing the index rewrites the `description:` of every fact file a changed
line points at, so a two-line index edit can produce a fifty-file diff. Review
`git -C "<mempath>" status --short`
and the frontmatter changes as part of the pass, then commit memory through the `gitlore:commit` skill; the next parent commit records the pointer. Report the before and after line and byte counts, the levers used, and the
auditors' confirmed findings with their repairs.
