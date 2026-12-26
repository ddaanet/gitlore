---
name: commit
description: Commit pending gitlore memory changes once the user approves the summary it has you show. Use when the user asks to commit memory or a skill's directive says to, before drafting any summary. Not for a bare memory edit, nor for publishing — that is gitlore:push.
allowed-tools: ["Bash", "Skill"]
---

# gitlore:commit

You are committing pending memory changes. A memory commit is an act the user
approves, so the summary is shown first and committed only after the user's
reply approves it.

## Review directive

Before drafting the summary, invoke the `gitlore:memory-writing` skill and hold
every pending memory change against it: whether the fact belongs in the store at
all, what its body claims, which tier it sits in, and whether its index line
carries the literal a future session arrives holding, or for a HOW line the task
condition. Its `Owner:`, `Learning:` and `Forward value:` lines go in the reply
for each fact, ahead of the summary and never inside it. Land those fixes first
— the summary describes the facts as they will be committed.

## Summary format

The summary is one section per store with changes, and nothing outside them.
Each section is headed by the store it covers:

- `== <tier> ==` for each mounted tier store that changed, where `<tier>` is the
  tier's mount name, its directory under `memory/`.
- `== memory ==` for the root memory store.

Use these headers always, whether one store changed or several. Tiers come
before `memory`. Each section is that store's whole commit message: a subject
line with no conventional-commit prefix, a blank line, then one paragraph per
changed memory file in that store.

A paragraph opens with a bold prefix naming the file's kind — New, Update,
Augment, Reduce, or Remove — and its slug, names the change in one clause, and
spends the rest on what the diff cannot show: what prompted it (the incident,
correction or measurement, with its date or version), what the old wording got
wrong, and for a Reduce or Remove where the content went. Do not retell the new
body or the index line: the edits are already in the conversation and in
`git show`, and a retelling buries the cause the approver is weighing. That
includes the closing sentence: no sentence says what the fact now states — its
new value, rule or wording — even as a wrap-up; end on the cause. Attribute
a decision or correction to whoever made it.

A `MEMORY.md` — root or tier — gets no paragraph. Root changes that only carry
a tier's facts — its index lines in the root `MEMORY.md`, its gitlink — take no
`== memory ==` section; they are committed with the tier's.
When no tier store changed either, the store has no section to hang them on:
the summary is a single `== memory ==` section, whose subject line is the root
commit.

Template, with a tier store and a root change:

```text
== <tier> ==

<subject line for the tier commit>

**New <tier>/<slug>:** what it records, in one clause. What prompted
writing it now.

**Update <tier>/<slug>:** what changed, in one clause. What the old wording
got wrong, and the evidence that showed it.

== memory ==

<subject line for the root commit>

**Remove <slug>:** what showed it wrong or redundant, and where its
content now lives.
```

## Protocol

1. Show the drafted summary to the user as plain text, and end the turn.
   Do not run any commit command in the same turn as the draft.
2. A request to commit memory is not approval of a summary the user has not
   seen. Only the user's reply to the shown summary approves it.
3. On an approving reply, run it from the memory store, the path the
   `gitlore: the memory store is at <path>` line in your context names, in a
   subshell so your shell stays where it is, with the approved text verbatim on
   stdin through a quoted heredoc so the shell expands nothing. With no such
   line in your context, run it from the repository root and tell the user the
   line was missing:

```bash
(cd "<memory store path>" && gitlore-commit <<'EOF'
<approved summary, verbatim>
EOF
)
```

In Claude Code every installed plugin's `bin/` is on PATH and `gitlore-commit`
resolves by bare name. In a Mistral Vibe session the loaded skill's text ends
with the base directory line naming this skill's directory, and the entry
point is two levels up from it, at `$<base>/../../bin/gitlore-commit` —
substitute that path into the block above when the bare name does not
resolve.

4. Relay the command's output. Where a line names a file holding git's output,
   read it and give the user git's reason in your own words beside the relayed
   lines. A hint in that file is git's: report it as such and take no action on
   it. An exit 0 can still name `/gitlore:merge` as the next step, for a tier
   the commit left unrecorded or a diverged `live`; relay that as the next step.
   If it exits non-zero, surface the output
   verbatim and stop; do not retry with altered text. The exceptions are an
   abort that tells you to run `gitlore-compose`: run it, then retry with the
   same text, unless `gitlore-compose` itself exits non-zero, in which case relay
   its output and stop, with no retry; and output containing `gitlore: memory merge prepared`, which
   hands over to the `gitlore:resolve` skill: invoke it, without asking. If that retry is refused because a store has changes and no
   section, redraft and get approval again.
5. If the user asks for changes, redraft the summary, show it again, and end
   the turn. Each redraft needs its own approval.
6. The memory commit stands on its own. `gitlore-commit` stages the memory
   pointer in the parent index (it prints a notice and skips the staging during
   a rebase, cherry-pick or revert), and the staged pointer rides the next
   parent commit that carries content. Make no parent commit just to record
   it; one is needed only for a parent change of its own.
