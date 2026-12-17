# Output channels

Trigger: a harness or channel seen dropping stderr from an agent's report (Vibe
is the likely first). Until then the agent sees both streams of its Bash call,
so nothing is lost.

## Rule

My human partner's rule: all-stdout for a script with no pipeable data stream,
separate streams only when there is one. The brief is
`plugin-craft/inbox/2026-11-07-brief-agent-output-channels.md` in the
plugin-craft repo.

## Scope

The gitlore scripts an agent runs for their report (`resolve.sh`, the
continuation, the takes) put every `gitlore:` line on stderr and nothing on
stdout. The change is a sweep of the scripts and their tests: 119 files under
`tests/` currently use `--separate-stderr`.

It is decided as one design change, not slice by slice.
