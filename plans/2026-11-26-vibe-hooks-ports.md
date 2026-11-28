# Vibe port, iteration 3: the PostToolBatch guards and the fork answer

2026-11-26. My human partner called the next fork: port the worktree-drift
guard, the PostToolBatch relay/compose pair and the plugin upgrade notice "if
relevant to a vibe port", and resolve the load-bearing open question D93 left:
which tool a headless dispatch travels through, given that a child session
spawned while the `match = "task"` `pre_tool` hook never fired.

## Platform facts (probed live, Vibe 3.0.1, 2026-11-26)

Probes in `/tmp/vibe-probe5` (catch-all hooks), `…10` (edit-tool input shapes),
`…6+7` (spawn rewrite), `…8` (spawn deny), `…9` (sandbox writes); each is a
sandboxed `VIBE_HOME`, headless `vibe -p`, hooks in `$VIBE_HOME/hooks.toml`.

- **The dispatch tool is `agents.spawn`.** A headless dispatch travels as a
  programmatic execution of `tools.agents.spawn` inside a `run_typescript`
  program; no tool call named `task` occurs in a Vibe session, so
  `match = "task"` can never fire there. Authoritative matcher names for the
  call: `agents.spawn`, `agents_spawn`, `spawn`
  (`mistralai_vibe_local_harness/vibe/_hook_matcher.py`, `_BUILTIN_MODEL_NAMES`,
  backed by the probe).
- **Hooks observe spawns.** `pre_tool` and `post_tool` fire for `agents.spawn`
  with `tool_name = "agents.spawn"` and `tool_input = {name, message}` —
  `message` is the child's admitted first message. A denied call fires no
  `post_tool`.
- **The rewrite channel is inert for spawns.** A `pre_tool` hook returning
  `hook_specific_output.tool_input` with a rewritten `message` left the child's
  admitted first message unchanged (probe 6 re-ran with the rewrite logged
  firing — probe 7 logged the hook's own input and rewrite output and the child
  still received the original text). The D87 store line therefore cannot be
  hook-injected into a Unified Harness dispatch.
- **The deny channel works on spawns.** `{"decision":"deny","reason":…}` blocked
  the spawn: no child session existed after the run, the tool result carried
  `tool_skipped: Tool execution was skipped by Runtime policy`, and the hook's
  reason text reached the model in the result. The session continued.
- **The authorable foreign hook points are exactly `pre_tool`, `post_tool`,
  `post_agent`** (`_hook_config.py` `_AUTHORABLE_POINTS`). There is no
  session-start or `pre_agent_turn` foreign point; `post_agent` reaches the
  Runtime as accept-or-retry once at session turn end. So nothing fires before
  the session's first tool call.
- **Payload shapes** (probe stdin dumps): `pre_tool` carries `session_id`,
  `transcript_path`, `cwd`, `parent_session_id`, `hook_event_name`, `tool_name`
  (qualified: `file_system.read_file`/`search_replace`/`bash`), `tool_call_id`,
  `tool_input`; author-facing names are `file_path` on all three edit tools
  (`search_replace` also `old_string`/`new_string`/`replace_all` — probed),
  `command` on bash. No `agent_id` anywhere; hooks run in the session cwd
  (equals the launch cwd: Vibe sessions do not drift in-session).
- **Matcher dialect**: `match` is one glob (fnmatch, case-insensitive, anchored)
  or `re:<regex>` fullmatch — one hook entry can select
  `re:^(edit|write_file|bash)$`.
- **Delivery channels (probed live 2026-11-26, probe 11; harness source verified
  against `_foreign_hooks.py`):** `post_tool`'s
  `hook_specific_output.additional_context` is appended to the tool result and
  reaches the model — the one working text channel, on read, write and bash
  alike, from user- and project-scope hooks. `systemMessage` is dropped on both
  tool points (never journaled, never delivered); a `pre_tool` hook's
  `additional_context` is dropped (with and without a `"decision":"allow"`
  envelope) — pre_tool delivers only the `tool_input` rewrite and `deny`. The
  parser's user channel is the snake `system_message` (shown as a hook notice
  the model never reads; no camelCase fallback anywhere in `_foreign_hooks.py`),
  so the shim aliases CC's camel `systemMessage` onto it, dropping the inert
  camel keys — the guards' sysmsg-only reports (the cp-failure and sync-failure
  JSON) reach the user alone. Consequence: D95's notice moved from pre_tool to
  post_tool and emits `additional_context` directly.
- **Resumed sessions reload hook wiring.** `vibe -c` resumes with the same
  session id (markers keyed on it survive) and re-reads `.vibe/hooks.toml` at
  resume — a hook command edit firing in a resumed session settled it — so
  re-install mid-arc is picked up by the next resume, not only a new session.
- **Sandbox, reconciled.** Hook commands wrote to `/tmp` (append and `mktemp`)
  in the 2026-11-26 probes; the 2026-11-25 probe's failing write targeted the
  session-log scratchpad area, and in-workdir writes succeeded in both. So:
  workdir and `/tmp` are writable from a hook, the Vibe session-log area is not;
  one observation each per target, no measured rule.
- **`vibe -c`/`--resume` exist** — the D21 remedy line ports as "exit and
  relaunch with `vibe -c`".

## Design

**The index-sync and compose pair ports as foreign hooks — decision D94.** Three
new `scripts/vibe-hooks/` wrappers, each a thin shim around the shared CC
scripts (which stay the mechanism; the shim is the platform adapter):

- `index-sync-pre.sh` — `pre_tool`, `match = "re:^(edit|write_file|bash)$"`;
  maps `file_system.write_file`→`Write`, `file_system.search_replace`→`Edit`,
  `file_system.bash`→`Bash` inside the payload and execs
  `scripts/cc-hooks/index-sync-pre.sh`. `agent_id` is absent from the payload
  and the CC read falls back to the main-thread key, which is correct: Vibe
  sessions carry no subagent ids ever (a dispatched child fires no hooks).
- `index-sync-post.sh` and `index-compose.sh` — `post_tool`, same matcher; exec
  the CC scripts unchanged and translate their emitted
  `hookSpecificOutput.additionalContext` into Vibe's
  `hook_specific_output.additional_context` on the way out (`systemMessage`
  reads unchanged).

The CC hooks ran once per PostToolBatch; Vibe has no batch event, so the pair
runs per watched tool call. That is the timing and cost change the iteration-2
plan deferred ("waits for a need") — the need is this iteration's ask — and it
is faithful to D74: composition still happens only where the edit happens, just
observed per call instead of per batch. The stamp/preimage consume-keys absorb
the extra firings (a no-change call drops its consumed baseline silently). The
relay staging inside index-sync-post keys on `agent_id`, which never arrives
under Vibe, so staging never fills.

**The relay drain does not port.** Its subject — subagent reports staged for the
parent's next PostToolBatch — has a native replacement: a Vibe child is its own
session and the parent reads its result through the `agents` namespace directly.

**The upgrade notice ports as a session-keyed marker — decision D95.** Vibe
offers no session-start hook to freeze a version record, so
`scripts/vibe-hooks/plugin-upgrade.sh` records the installed snapshot's version
into a session-keyed gitdir marker on its first watched call (no notice), and on
a later call whose on-disk version differs reports the mid-session upgrade once
and rewrites the marker; the remedy names `vibe -c`. It is a post_tool hook
(`re:^(read_file|edit|write_file|bash)$`) reporting through
`hook_specific_output.additional_context`: the channel probe (2026-11-26) found
`systemMessage` dropped on both tool points and a pre_tool `additional_context`
dropped, so post_tool's context line is the only text a Vibe hook can get read —
the model reads it and can relay it. Gates: `gitlore_cd_launch_repo` from stdin
cwd, `git config gitlore.hooksDir`, `gitlore_has_submodule`. Same-session 7-day
sweep of stale markers.

**The worktree-drift guard does not port.** Vibe has no in-process worktree
switch: the D15 drift (cwd moved, launch environment frozen) cannot occur inside
a Vibe session — hooks fire in the session cwd throughout. The adjacent Vibe
facts are grim and unhookable: a forked session lands in a worktree with no
materialized submodules, and a session started in a worktree would need a
session-start hook to be warned — the point that does not exist. Rejected: a
per-call drift check (the predicate is constant per session, so per-call cost
buys nothing), and a `post_agent` check (fires at session end, too late to
matter).

**D93's spawn story — probed, left unsettled on purpose.** The Unified Harness
dispatch is `agents.spawn`; hooks observe it but cannot inject (rewrite inert),
so the wired `match = "task"` hook never fires usefully on Vibe 3.0.1 and the
only hook-expressible act is a deny-gate forcing briefs to carry the store line
— the placement D87 rejects under Claude Code, now the only hook channel Vibe
offers. Whether to switch the shipped hook from rewrite to deny (fail-closed on
unrelated dispatches in wired repos) is a design fork that changes shipped
surface; proposed to my human partner, not decided here. Until then the shipped
hook stays as it is (fails open, fires nothing on Vibe) and the interim
brief-carries-line policy in TODO.md stands.

## Steps (contracts)

1. `scripts/vibe-hooks/` — one shared shim lib (`_shim.sh`: tool-name map in,
   output translate in) and four wrappers; bash 3.2-safe, shellcheck clean,
   silent bail on gate-off. Postcondition: bats covers each wrapper's payload
   gating, the name map, the output translation, the upgrade marker's
   record-then-notice-rewrite shape, and gate-off.
2. `scripts/vibe/install.sh` — the managed hook block grows to five entries
   (store line, sync pre, sync post, compose, upgrade); rerun replaces the block
   whole. Postcondition: vibe_install.bats asserts the five.
3. Docs — D94/D95 in decisions.md; the vibe-platform node: D94/D95 bodies,
   ledger rows (per-call composition, per-call upgrade check, dispatch facts),
   rejected alternatives (per-call drift check, deny-gate-on-spawn listed as
   open), and the D93 sandbox sentence corrected with the reconciled probe.
   design.md port paragraph and README Vibe rows follow.
4. Live end-to-end in a fixture repo: a `search_replace` edit to MEMORY.md
   propagates the description to the tier frontmatter and composes; then a
   re-tagged `--plugin` re-point mid-run fires the upgrade notice once.

## Verification record (2026-11-26)

- bats: `tests/vibe_hook_adapters.bats` (11) and `tests/vibe_install.bats` (15)
  green through run-bats; shellcheck clean on all five hook scripts and the
  installer.
- Two real defects found and fixed on first run: `_vibe_install_root` dirnamed
  an already-directory argument and resolved the install root one parent too
  high; the wrappers unset `CLAUDE_PLUGIN_ROOT` without re-pointing it, so the
  unchanged CC scripts sourced `$CLAUDE_PLUGIN_ROOT` empty. The exec path now
  exports the resolved root as both variables.
- Two test-side fixes: the compose test seeded the tier bullet twice — a
  duplicate pointer path a compose rightly refuses — and revised in place
  instead; its observable is stamp consumed and the carrier re-texted back
  (composition's text is root-down only, the root index's lines are never
  re-texted). The upgrade tests captured the version-change call bare instead of
  through `run`, and the quiet-rerun calls lacked the env override the assertion
  wants.
- Live e2e (fixture repo with a real `gitlore-memory` submodule, wired by the
  actual `install.sh --plugin`, headless `vibe -p`/`vibe -c`): the watched edit
  propagated the line into the frontmatter (`description: "after"`) and consumed
  the stamp; the resume+re-tag run delivered the notice verbatim to the model
  through post_tool `additional_context` and rewrote the session marker (v7→v8).
  Two in-flight readings retired by evidence: resumed sessions reload
  `.vibe/hooks.toml` (a changed command fired after resume), and the notice
  "drops" in a resumed session traced to the fixture still carrying the
  pre-design `type = "pre_tool"`.

### Delegated review record (2026-11-26)

Three read-only reviewers, one per landing commit (findings summarized; the
fixes carry their own commits):

- `9e19529d` (allow-list): LANDING-OK. Medium fixed in the follow-up: the strip
  was case-sensitive, leaving `I/o` a false positive of the same class — now
  `re.I`, with case-spelling and deictic-masking tests closing the flagged lows
  too.
- `7078aa95` (adapters): FIX-FIRST, both fixed. High: the shim left CC's camel
  `systemMessage` untranslated and Vibe's post_tool parser reads only
  `system_message` — sysmsg-only guard reports rendered into nothing;
  `_vibe_translate_output` now aliases it and drops the inert camel keys.
  Medium: the upgrade notice hung off the marker write's success, so a
  persistently unwritable gitdir withheld it every time — the write is now
  best-effort and the notice keys on the standing record. Low closed: the
  install test pins both emitted regex lines. Reviewer's wider surface (the
  harness matcher, payload keys, exit codes, bash 3.2/BSD, whitespace probes)
  verified clean.
- `9c6760ee` (docs): FIX-FIRST, all fixed: the README named the shipped
  store-line hook as the subagent's store channel, contradicting the probes —
  rewritten to the AGENTS.md line plus the brief-carries-line policy, hook
  marked inert with the open decision named; "a dispatched child … fires no
  hooks" downgraded to unprobed with the assumption it rests on stated; the
  stale duplicate TODO entry removed and the landed entry back under the
  800-character cap; the wrapper wording and the backwards sandbox sentence
  corrected.
## Open decision probed for my human partner

The D87 store line under the Unified Harness: keep the hook as shipped (fires
nothing on Vibe), switch it to a spawn deny-gate, or remove it from the Vibe
wiring until a Vibe-native injection channel lands. Default while undecided:
keep as shipped + the brief-carries-line policy.

Decided 2026-11-28 by my human partner: option 3, remove.
