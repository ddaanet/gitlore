# Session-start line for an unreachable store

The session-start line (D84) names no command for an `unreachable` store
whatever it holds locally, which leaves a local-only take unannounced: a store
whose local `live` is ahead of its HEAD while its remote does not answer.

Status: decided by my human partner on 2026-11-14: the line stays `unreachable`
with no command for it, since the merge it would name ends in an error. On
2026-11-24 my human partner accepted the lost compose report below as a gap: it
only matters offline and clears at the next session that reaches the remote.
## Probe findings

Probed in fixtures (scratch /tmp/claude/gitlore-fanout/probe-offline.md, which
holds the full runs A to D and the two session-start channels):
`scripts/merge-memory.sh` does the local work and then exits 1 on the failed
fetch (memory: HEAD fast-forwards to local `live`; a tier: its `live` is adopted
and recorded in a memory commit); `scripts/push-memory.sh` adopts such a tier
but leaves the gitlink unrecorded (exit 2), and refuses for memory since HEAD is
not at `live`.

Before D84 the session start said merge here.

The same state with a compose pass pending also loses the compose report, which
is suppressed for such a tier.
