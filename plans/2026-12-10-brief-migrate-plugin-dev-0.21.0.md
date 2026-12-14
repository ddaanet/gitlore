## Brief: migrate gitlore to claude-plugin-dev 0.21.0

Status, 2026-12-14: steps 1 to 4 done. The `/hooks` check of step 5 is a
`TODO.md` entry.

2026-12-10, from a claude-plugin-dev session.

### Decisions

- Move gitlore to `dist-v0.21.0`. The release is **breaking**: hooks now come
  from the project-scoped `plugin-rig` plugin, and a repo that updates without
  migrating fires each hook twice. `plugin-dev/VERSION` is gone.
- The other consumers are migrated. gitlore was left untouched because a session
  was busy in it.

### State when written

- Branch `dev`, `plugin-dev/VERSION` 0.20.0, no tracked edits.
- `.claude/settings.json` holds the three old hook commands and the
  `./plugin-dev` `denyWrite` entry.
- No file outside `plugin-dev/`, `docs/`, `plans/` and `inbox/` names
  `plugin-dev/VERSION` or `plugin-dev/dist.sh`.

### Steps

1. From the repository root, unsandboxed: `just update-plugin-dev dist-v0.21.0`.
2. Follow `plugin-dev/migrations/v0.21.0.md` (present after step 1). Skip its
   marketplace step: `ddaanet` is already registered on this machine.
3. Run the gate:
   `env -u VIRTUAL_ENV PATH="$PWD/.venv/bin:$PATH" just precommit`.
4. Commit `.claude/settings.json` alone. No push is part of this.
5. Restart any session already open in the repo, and check that `/hooks` lists
   the version guard and the two dogfood hooks once each. No migrated repo has
   had this check yet.

### Constraints

- If tracked files are modified by then, stash them around step 1. If only the
  `memory` submodule shows modified, this prefix lets the pull through without
  touching it:
  `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=submodule.memory.ignore GIT_CONFIG_VALUE_0=all`.
- `$TMPDIR` is empty in an unsandboxed call.
- Quote the `PATH=` assignment in step 3: `PATH` holds an entry with a space.

### Seen in other consumers

- plugin-craft's tests broke: a fixture copied `plugin-dev/dist.sh` alone, and
  `dist.sh` now sources `plugin-dev/plugin-root.sh` from beside it. Its status
  script also still expected `VERSION` and the old hook wiring. The search above
  found no such file name here, but a fixture or script that builds these paths
  from parts would not show in it.
- Removing the `denyWrite` entry is intended: sandboxed calls can write into
  `plugin-dev/` again, and a security review may flag it.
