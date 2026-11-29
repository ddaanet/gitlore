# The index line

Open this when writing or editing a fact's index line.

## 7. The index line

An index line lets an agent decide read-or-skip at a recall checkpoint (before a
task, a plan, implementing, tests, a review, a dispatch), against the task at
hand and what the session has shown. Edit the line, never the file's
`description:` frontmatter, which is synced from it.

Every line is one of three kinds:

- **WHEN** — the situation the fact serves, matching before the symptom
  shows, plus the literal symptom string if any, matching once it has. Both
  are the trigger; the prescription is payload.
- **HOW** — fires on a task or decision being started. The condition is the
  trigger, and it often hides inside what reads like prescription.
- **Acted-inline** — no lookup step: what model to name, how to answer a
  correction. Put these in CLAUDE.md or the tier's conventions file, not the
  index, carried across **whole, with their carve-outs**.

Carry the situation and the symptom, not the diagnosis: the situation is the
task or moment the fact serves; the symptom is the observable a session arrives
holding — the error substring, the flag, the misbehaviour. Keep quoted error
strings, config keys, env vars, flag and event names, file paths, and any
contrast whose value was the disambiguation (`fetch -q` vs `push -q`). Cut
rationale, dates, provenance, cross-references, a hook that restates its own
title, and a hook naming a count rather than a thing.

Write the triggers the fact needs even when the index is over the byte cap;
take the overage to `/gitlore:index-audit` separately.
