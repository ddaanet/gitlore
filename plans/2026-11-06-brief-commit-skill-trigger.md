## Brief: the `commit` skill's description triggers on the wrong condition

Status on 2026-11-22: done: the commit skill's description triggers on a request
to commit (commit d3361aaa). Moved from `inbox/` as a record.

2026-11-06. From a handoff session. Nothing in this repo was edited; the fix is
this repo's call.

### The problem

My human partner asked for one edit to `memory/ddaanet/shared-claude.md`: drop a
sentence. The agent made the edit, then, unprompted, invoked `gitlore:commit`
and began the approval protocol. My human partner interrupted and asked what had
made it decide to commit. The answer was the skill's own description, in
`skills/commit/SKILL.md`:

> Invoke it first, before any summary is drafted, whenever memory files were
> written or edited and are not yet committed, or when the user asks to commit
> memory

The first clause names a *state* — memory edited, not committed — and every
memory edit produces it. Read as a trigger, it says: any memory edit is followed
by a commit attempt. That is not what a commit skill is for. A commit is an act
the user initiates; the skill's own body says so ("A memory commit is an act the
user approves"), and the `memory-writing` skill treats writing a fact and
committing it as separate acts. My human partner's words: "'whenever memory
files were written or edited and are not yet committed' is a poor trigger for a
commit skill".

### What the clause was for

The clause has a real purpose: once the user *has* asked to commit memory, or a
wrap-up skill (`autodrive-handoff:handoff`, `precompact`) emits a memory
directive, the agent must load the skill *before* drafting a summary, since the
skill carries the format and the show-then-stop protocol. "Invoke it first,
before any summary is drafted" is that ordering rule. The fault is that the
ordering rule was fused with a state condition, so the state alone reads as the
trigger.

### Decisions

- Decided by my human partner: the description should not trigger on the
  edited-uncommitted state. The trigger is a request to commit memory, from the
  user or from a skill's directive, and the "before any summary is drafted"
  ordering stays as a rule about *how* to answer that request, not *when* to
  act.

### Constraints

- The `SessionStart` hook text in `scripts/cc-hooks/session-start.sh`
  (`protocol_ctx`, line 82) is correctly scoped: "To commit memory, invoke the
  gitlore:commit skill before drafting anything" is a how, not a when. It needs
  no change, but check that the reworded description and it say the same thing.
- Descriptions are matched against the moment the agent is in; a negative ("not
  on a bare memory edit") in the description is cheaper than relying on the
  body, which loads only after the trigger fired. One short "Not for" clause is
  the existing house pattern (the description already ends with one for
  `gitlore:push`).
- `skills/resolve`'s description failed `check-frontmatter` on an unquoted `: `
  (brief of 2026-11-05 in this inbox); a reworded `commit` description that
  quotes anything should be single-quoted the same way.

### Rejected approaches

- Leaving the description and relying on the body's "an act the user approves":
  the body loads after the decision to invoke has been made, and the invocation
  itself costs a turn, since the protocol ends the turn at the shown summary.
- Adding a prohibition to the always-on `shared-claude.md` tier: the fault is in
  this skill's wording, and the shared tier pays for every line in every repo.

### Additional context

- The autodrive-handoff checkpoint emits a memory directive when the
  `gitlore-memory` submodule is dirty at a wrap-up; that directive, not the
  dirty state, is what should pull the skill in. The handoff repo's `CLAUDE.md`
  names the skill for that path.
