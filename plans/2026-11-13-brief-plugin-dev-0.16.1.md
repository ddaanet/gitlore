## Brief: upgrade vendored plugin-dev to dist-v0.16.1

Status on 2026-11-22: done and superseded: `plugin-dev/VERSION` is 0.17.0, with
`check-frontmatter` and `check-modes` in `precommit`. Moved from `inbox/` as a
record.

2026-11-13 — from a claude-plugin-dev session, which upgraded the other
consumers and left this repo to its own session because it was busy.

### Decisions

- Target `dist-v0.16.1` (vendored here: 0.13.0). Pin the dist tag:
  `just update-plugin-dev dist-v0.16.1`.
- Crossed migration notes to apply, in order: `plugin-dev/migrations/v0.15.0.md`
  (breaking: `check-frontmatter`) and `v0.16.0.md` (breaking: `check-modes`).
  0.14.0 and 0.16.1 have no note.
- Consumer-side wiring lands as its own commit, separate from the subtree-pull
  merge commit.

### Constraints

- `git subtree` refuses on any modified tracked path, the memory gitlink
  included: the tree must be clean first. It currently is not (staged `memory`,
  several modified files under `scripts/`, `skills/`, `tests/`).
- After the pull run `just --list`; it must compile.
- Each note's step 0: rename any recipe of your own named `check-frontmatter` or
  `check-modes`.
- `check-frontmatter` parses YAML via PyYAML on PATH: `pyyaml` in the dev group
  of `pyproject.toml`, `uv sync`, `.venv/bin` on PATH via `.envrc`. It requires
  a `name` in every skill and agent, a skill's equal to its directory. A skill
  whose `name` differs from its directory is a fork: renaming `name` renames the
  command, renaming the directory keeps it.
- `check-modes`: fix each `mode-lost:` line with the `chmod +x` it prints.
- Wire both into `precommit` beside the existing checks
  (`format-docs check-distribution check-refs check-size`); confirm with
  `just --dry-run precommit`.
- `just precommit` green before committing; no `--no-verify`.

### Additional context

- Manual: `plugin-dev/README.md` "Updating in a plugin"; failure modes:
  `plugin-craft:toolkit-release` skill.
- Releasing the plugin afterwards is a separate call for my human partner.
