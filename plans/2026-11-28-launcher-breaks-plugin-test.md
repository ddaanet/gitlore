# Note: the launcher shim breaks `claude plugin test`

Status: done. Reproduced on claude 2.1.334; my human partner chose direction 1
on 2026-12-02, for `plugin`, `plugins` and the background-session verbs. The
mechanism is in `docs/references/memory-redirect.md`. Direction 1's claim that
`plugin` subcommands start no session is wrong for `plugin eval`, which runs
claude children; the shim leaves `GITLORE_LAUNCHED` unset for them.

From a session in `ddaanet/autodrive-handoff`, 2026-11-28, claude 2.1.332,
gitlore 0.14.0's `.gitlore/bin/claude`.

## What happens

The shim's last line is `exec "$real" --settings "$json" "$@"`, so every launch
in a gitlore-enabled repo puts `--settings` ahead of the subcommand.
`claude plugin test`, which runs a mod's tests, refuses that spelling:

```text
$ unset GITLORE_LAUNCHED; .gitlore/bin/claude plugin test
claude plugin test: not run from this spelling. Use `claude plugin test [dir]`, with no options before `plugin`
```

It exits 1. autodrive-handoff's `just precommit` runs `claude plugin test` for
its mod tests, so from a terminal whose `claude` is the shim the gate fails
unless `GITLORE_LAUNCHED=1` is exported first. A gate run from inside a session
passes only because the session's own launch exported it.

## What does not break

On the same claude, `claude --settings '{}' plugin validate --strict --json .`
and `claude --settings '{}' --version` both run normally. The refusal is
`plugin test`'s own, not a general rule about options before `plugin`; other
subcommands may add it later.

## Directions to weigh (input, not a decision)

1. Pass through untouched when the first argument is `plugin` (or any subcommand
   rather than a session launch): `autoMemoryDirectory` matters only to a
   session, and `plugin` subcommands start none.
2. Keep injecting, but after the subcommand words. This depends on each
   subcommand accepting `--settings`, which is the less stable bet.
