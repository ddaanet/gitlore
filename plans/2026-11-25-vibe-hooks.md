# Vibe port, iteration 2: the hooks

2026-11-25. Left over from iteration 1 as "pre_tool/post_tool guards in a later
pass"; my human partner called the fork the probe opened: hooks ship as
**foreign** `hooks.toml` wired by the install, with `install.sh --user` opting
into user-wide wiring and the default wiring the project.

## Platform facts (probed live, Vibe 3.0.1, 2026-11-25)

Full procedure and artifacts in this session's scratchpad
`findings/vibe-hooks-probe.md`; the durable memory note is
`ddaanet/vibe-native-plugins.md`.

- A plugin's `ai.mistral.vibe/hooks.toml` is parsed into the session snapshot
  but **never executed**: `core_plugins` (installed
  `vibe/app_server/_plugins.py`) withholds tool groups and hook bindings from
  Core, "neither has an execution adapter yet". The loaded gitlore plugin
  contributed all six skills and zero hook bindings. Iteration 1's premise —
  plugin hooks carrying the guards — is dead at that version; when an execution
  adapter lands, revisiting is a new decision, not this one.
- Foreign hooks fire: project `.vibe/hooks.toml` (trusted folder) and
  `~/.vibe/hooks.toml`. Run in the session cwd, under the command sandbox — a
  hook writing outside the workdir failed silently (fail-open); in-workdir
  writes succeeded. One failed and one successful observation each, so the
  sandbox is a stated bound, not a measured rule.
- `pre_tool` rewrites verified end-to-end: the hook's
  `hook_specific_output.tool_input` fully replaces the arguments (Vibe
  re-validates after each rewriting hook) and the tool and model saw the
  rewritten target. `post_tool` may append `additional_context`.
- The `task` tool's input (`vibe/core/tools/builtins/task.py`) is
  `{task, agent}` with `extra="forbid"`; subagents route through `task`, so
  `match = "task"` is the D87 port's subject.

## Design

**D93 — the hooks are foreign hooks the install wires, not plugin components.**
One hook this iteration: `scripts/vibe-hooks/subagent-store-line.sh`, the D87
port. `pre_tool`, `match = "task"`; reads cwd from stdin, climbs to the repo
with `gitlore_cd_launch_repo` (Vibe exposes no launch-repo variable, and the
climb path in util.sh already covers subdirectories and the nested-repo case),
gates on `gitlore.hooksDir` being set (the install's mark — which is what makes
`--user` fire safe in every repo: unwired repos bail) and on the submodule, then
prepends the D85 store line to the task prompt. The rewrite preserves every
`tool_input` field it received (splices `task` into the object) and bails when
the prompt already opens with the store line — the double-wiring and
nested-dispatch guard.

**No subject under Vibe, left out:** the edit-weld pair (Vibe's Edit is not CC's
line-deleting Edit), the worktree-drift guard (no in-process worktree switch),
the PostToolBatch relay and its drain (no batch event; a subagent's composition
report reaches the subagent, which is the actor), the plugin upgrade notice.
Index composition stays at D74's writers with the commit-refuses-stale
containment; per-tool composition without a batch event is a timing and cost
change, not a repair, and waits for a need.

**Wiring.** `install.sh` grows `--user`. Default: the managed hook block goes
into `<repo>/.vibe/hooks.toml`; `--user`: into `$VIBE_HOME/hooks.toml`. Each run
removes the managed block from the other scope (last run wins — the install owns
*the* wiring, and a stale second block would prepend twice; the hook's
already-carries-the-line bail absorbs it, the removal keeps the state honest).
Hook commands bake the installed snapshot's absolute path — no `$PLUGIN_ROOT`
exists for foreign hooks, and the fixed-directory install (D91) is what makes a
baked path stable. `.vibe/hooks.toml` in a consumer repo is machine-local (it
names the install path), like `.envrc`: document gitignore-or-not as the
consumer's call, not solved here. Hooks wiring sits inside the existing
has-submodule gate: an unwired repo gets the plugin and a note, unchanged.

**Idempotence shape:** the TOML block is delimited by `gitlore: managed` marker
comments, replaced on re-run by the same awk pattern the AGENTS.md block already
uses (drop the block, reinscribe). Duplicate hook names across project/user
files are reported by Vibe, not us; a same-named user hook wins — a consumer can
disable per repo by shadowing the name.

## Steps (contracts)

1. `scripts/vibe-hooks/subagent-store-line.sh` — stdin JSON in, rewritten
   `tool_input` out; the gates and idempotence above; valid JSON out for every
   input shape a `task` pre_tool can carry; silent bail otherwise.
   Postcondition: bats covers rewrite, preserve-fields, gate-off, non-task bail,
   already-carries bail, missing task_input bail.
2. `install.sh` — `--user`, the managed hook block, cross-scope removal, usage
   text; nothing else about the install changes. Postcondition: bats covers
   project write, user write, migration both ways, rerun replace, and the
   no-submodule exit leaving hooks unwired.
3. Wiring fixture detail: hooks.toml in tests is exercised through temp
   `VIBE_HOME`/`--plugin` like vibe_install.bats already does.
4. Docs — D93 in decisions.md and the vibe-platform node (platform-facts section
   replaced by the executed/foreign reality, ledger rows updated), one design.md
   Architecture sentence, README Vibe table row, and a memory note is already
   corrected (rides the first commit).
5. Remove the probe's `ai.mistral.vibe/hooks.toml` from the working tree — the
   port ships no plugin hooks file; the loader parses it, nothing runs it, and
   carrying a dead hook definition invites the next reader to trust it.

## Verification record (2026-11-25)

- `tests/vibe_hooks.bats` — 8 passed. `tests/vibe_install.bats` extensions — 22
  passed whole, after two fixture fixes: the wiring functions' `local body`
  needed an empty default under `set -u` for a hooks.toml that does not exist
  yet, and the two plugin-arm fixtures still treated `plugin.json` as untracked
  in the checkout — it became tracked in 1bae97b7, leaving their `git commit` a
  no-op rc 1 whose skipped `&&` never tagged the snapshot.
- Live end-to-end, headless `vibe -p` in a sandboxed `VIBE_HOME` with `--plugin`
  and `--user`: the install wired the user block, the session's context carried
  the AGENTS.md store line, and two platform facts moved the ledger: (1)
  subtraction — this environment's Unified Harness dispatches subagents through
  `agents.spawn` (`{name, message, …}`) rather than `task`, and the spawned
  child is a real session that loads the repository's `AGENTS.md` itself, so the
  D85 line reaches it without the hook; the matcher stays on `task` (the legacy
  harness's dispatch, where a subagent is not a session and reads no AGENTS.md)
  until a dispatch that needs the line does not load AGENTS.md; (2) the sandbox
  leak note below.
- Probe leak, self-inflicted and cleaned: the first `--user` probe ran without
  `VIBE_HOME` set, so the install's user form wrote its managed block into the
  real `~/.vibe/hooks.toml`. The file held only the block and was removed; the
  requested real install below rewrote the same file, so the end state equals
  the ask.
- `just precommit` — see the record below.

## Contradictions resolved

- TODO.md's "hooks iteration (`pre_tool`/`post_tool` guards, forced by the
  plugin-root cwd fact)" is re-scoped: the plugin-root cwd fact turned out to be
  unreachable code — plugin hooks do not run. The iteration is foreign hooks at
  install, session-cwd from stdin.
- TASK.md still frames this session as the release resume; my human partner
  redirected it to the Vibe port (2026-11-25). The Fable dispatch stays undone,
  held by that redirect, not by this plan.
