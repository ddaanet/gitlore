# Hook-manager stdin probe — 2026-12-08

Probe of what lefthook and overcommit hand a `pre-push` command, for the
empty-stdin pin-check skip (A1, O4 in `plans/2026-12-07-release-review/`).

## Setup

lefthook 2.3.2 and overcommit 0.76.0 (Ruby 3.3) on Linux. Each fixture is a
fresh repo under `$TMPDIR` with a bare remote, git global config isolated
through `GIT_CONFIG_GLOBAL`. The wired command is a stub that writes its argv
and its stdin to a file; the push is a plain `git push origin main`.

## lefthook

Config as `wire-lefthook.sh` writes it: `pre-push.commands.gitlore.run`.

| Config | Commit pushed | stdin | argv |
| --- | --- | --- | --- |
| `run` only | file change | empty | empty |
| `run` only | empty commit | empty | empty |
| `run` + `use_stdin: true` | file change | git's ref line | empty |
| `run` + `use_stdin: true` | empty commit | git's ref line | empty |

Without `use_stdin: true`, the gitlore hook gets no stdin, so its pin and url
checks never run on any lefthook install. With it, the ref line arrives intact.
lefthook passes no argv either way; `scripts/git-hooks/pre-push` reads none.

## overcommit

Config as `wire-overcommit.sh` writes it: `PrePush.gitlore` with
`command: [sh, -c, 'exec "…/gitlore-pre-push" "$@"', gitlore]`.

- **The wiring breaks every push.** overcommit turns the hook name into a Ruby
  constant (`plugin_hook_loader.rb`, `create_ad_hoc_hook` → `const_set`), and
  `gitlore` is not a valid constant name. After `overcommit --install` and
  `--sign`, every `git push` fails with
  `Unable to load hook 'gitlore': wrong constant name gitlore` and
  `error: failed to push some refs`.
- **With the hook named `Gitlore`**, the push passes. The command receives git's
  ref line on stdin (overcommit's `Subprocess` writes the context's input lines
  to the child's stdin) and the remote name and url as argv.

`tests/hook_manager_wire.bats` checks the YAML that `wire-overcommit.sh` writes
and never runs overcommit, so it does not catch the constant-name failure.

## Direct and husky wiring

Not re-probed; A1 (test T1) already shows that a hook body which reads stdin
before the appended gitlore line drains it.
