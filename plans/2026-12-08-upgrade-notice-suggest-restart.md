# Upgrade notice: suggest `/restart`, not "exit and `claude -c`"

Status, 2026-12-13: done; the notice names `/restart`, probed as recorded in
`docs/references/plugin-upgrade-notice.md`.

From a devddaanet session, 2026-12-08.

## Problem

The mid-session upgrade notice tells the user to exit Claude and relaunch with
`claude -c`. My human partner says that remedy is outdated: Claude Code now has
a `/restart` command, and that is what the notice should suggest.

Seen as PostToolBatch `additionalContext` in a devddaanet session after gitlore
went from 0.17.0 to 0.18.0:

> gitlore: the plugin was upgraded to 0.18.0 since this session started; this
> session still runs 0.17.0 and its gitlore.hooksDir git-config key points into
> 0.17.0. Nothing in this session can adopt it. Do not attempt a repair with
> /plugin, /reload-plugins, or by rewriting gitlore.* git config — none of them
> re-fire SessionStart. Tell the user to exit and relaunch with `claude -c`.

## Where the old remedy lives (grep `claude -c` in gitlore)

- `scripts/cc-hooks/plugin-upgrade-batch.sh` — the comment near line 18 and the
  `sysmsg` near line 121. The `additionalContext` quoted above is probably
  emitted nearby too.
- `docs/references/plugin-upgrade-notice.md` — near line 29.
- `plans/2026-07-31-14-stale-plugin-root-notice.md` is a frozen record. Leave it
  as it is.
- The shared memory `ddaanet/reference_stale_plugin_code` (named in that plan)
  may say `claude -c` as well.

## To verify before changing

- That `/restart` re-fires SessionStart. This is the premise the notice depends
  on: it rewrites the shim and repoints `gitlore.hooksDir`.
- That `/restart` also reloads hook registration and skill bodies.
- That `/restart` keeps the conversation, as `claude -c` does.

The notice says `/reload-plugins` does not re-fire SessionStart. Check
`/restart` the same way, with a probe, not from its description.
