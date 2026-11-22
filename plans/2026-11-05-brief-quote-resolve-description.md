## Brief: quote `skills/resolve`'s description when wiring check-frontmatter

Status on 2026-11-22: done: the resolve skill's description is single-quoted and
`check-frontmatter` runs in `precommit`. Moved from `inbox/` as a record.

2026-11-05. From a claude-plugin-dev session, after releasing toolkit 0.15.0
(`dist-v0.15.0`). Nothing in this repo was edited, and wiring the check here is
this repo's call.

### Decisions

- Toolkit 0.15.0 ships `check-frontmatter.sh` and a `check-frontmatter` recipe.
  It is opt-in: `release`, `precommit` and `prerelease` keep their contract, so
  a repo that does not wire it is unaffected.
- A block that is not YAML stays refused, as toolkit policy: it depends on one
  tool's leniency, and other readers of the file fail on it. The fix belongs in
  the skill's frontmatter, not in the check.

### Constraints

- `skills/resolve/SKILL.md` fails today. The shipped script, run read-only on
  this repo's tree from a claude-plugin-dev checkout, reports one problem:
  `check-frontmatter: skills/resolve/SKILL.md: block is not YAML: mapping values are not allowed here`.
  The cause is the `: ` inside the unquoted description, in the quoted output
  `"gitlore: memory merge prepared"`.
- The description contains `"` and no `'`, so a single-quoted value needs no
  escaping.
- The check stops at the first kind of problem in a file, so a block refusal
  hides field refusals: re-run until it passes.
- This repo vendors toolkit 0.13.0 and has to pull `dist-v0.15.0` before the
  recipe exists. The justfile defines no `check-frontmatter` of its own, so the
  pull causes no recipe clash.

### Rejected approaches

- Relying on `claude plugin validate`: it passes `description: a: b` with exit 0
  (verified against CC 2.1.316), which is why the check exists.

### Additional context

Steps, if this repo adopts the check:

1. `just update-plugin-dev dist-v0.15.0`, which prints the migration notes for
   the range crossed.
2. Single-quote the description in `skills/resolve/SKILL.md`. Its wording is
   what Claude Code matches on, so leave the text as it is.
3. Add `check-frontmatter` to the `precommit` dependencies in `justfile`.
   `pyyaml` is already in the dev group of `pyproject.toml`, and the check finds
   it through `python3` on PATH.
4. Run `just check-frontmatter`; a pass prints
   `check-frontmatter ok (<n> skills, <n> agents, <n> commands)`.

The rules are in `plugin-dev/manual/frontmatter-check.md` after the pull, and
the steps in `plugin-dev/migrations/v0.15.0.md`. Not checked from here: whether
a test in this repo pins the description's exact frontmatter line.
