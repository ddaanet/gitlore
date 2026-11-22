# Report: the shared-tier cut, tier facts

Status: done. My human partner approved the cut's summary on 2026-11-18 and the
cut is committed.

Split from `plans/2026-11-17-report-cut.md` for size.
`C=~/.claude/plugins/cache/ddaanet`.

## Tier facts

Deleted (45), each after a hit in the installed destination; token -> file under
`$C`:

- edify: the five dispatch facts exist by basename under
  `edify/0.4.0/skills/dispatch/references/`; `token-counting`: `count_tokens` ->
  `edify/0.4.0/skills/token-counting/SKILL.md`.
- shell-scripting 0.7.0 `git-gotchas`: `did not match any files`, `MERGE_MSG`,
  `rebase --continue`, `diff-index HEAD`, `--get-all`,
  `transport 'file' not allowed`, `protocol.ext.allow`, and "Submodule urls
  arrive rewritten" (section read, no-url, relative-url, placeholder and
  `remote set-url` bullets all present). `just-gotchas`: `gitlink`,
  `bash_prolog`, `--jobs` -> `references/gate-design.md`. Probes contradicted
  nine of these facts (listed in the draft summary); the cut stands.
- plugin-craft 0.2.1: `sensitive file`, `CLAUDE_CODE_PLUGIN_DIRS`,
  `Agent type not found`, `gitlore:gitlore:install`, `subdirectory`, `paths:`,
  `claude -p`, `restart` (verifying-plugin-changes); `recurse-submodules`,
  `pluginConfigs` (plugin-creation); `$.command.run`, `classic.Stop`,
  `tengu_agent_hooks_origin_untrusted`, `customAgentType`,
  `hasTrustDialogAccepted`, `resume`, `custom-title` (hook-authoring);
  `isCompactSummary`, `<command-name>`, `subagents/agent-`, `A-Za-z0-9`,
  `fromjson?`, `codepoint` (session-transcripts).
- sandbox-lies 0.4.1: `bash -e -c`, `ugrep`, `Everything up-to-date`, `git rm`.
- `edify-release-flow`: edify 0.4.0 vendors the toolkit (edify report Status).

Reduced, kept:

- `sandbox-effects`: the literal `Device or resource busy` has no hit; the
  paraphrase ("the device or resource is busy", `symptoms.md:10`) and
  `masks-and-gates.md` "A mask that outlives its command" carry the leak, and
  the zellij cause/fix (`symptoms.md:21`) are carried. Not carried: the
  `/revdiff:revdiff` launcher (`launch-revdiff.sh`) exiting 1 with no output
  because it hides zellij's stderr. The fact is reduced to that, index line
  rewritten for it. It holds no Linux-leftover content.
- `claude-plugin-dev` (deleted by the cut, restored by the review fix): its
  deletion left `unknown dependency prerelease` routed by no index line. Now a
  short fact: vendored by `git subtree` at a `dist-vX.Y.Z` tag into
  `plugin-dev/`; `plugin-dev/README.md` is the manual; the error means the
  justfile lacks the mandatory `prerelease` recipe
  (`plugin-dev/README.md:153-155`: just rejects a justfile whose dependency
  names a missing recipe, so every recipe fails, not only `just release`); other
  release failures -> `plugin-craft:toolkit-release`. No edify sentence. Index
  line keyed on the error string and `plugin-dev/README.md`. Second round: the
  literal is the one `just` prints,
  ``Recipe `release` has unknown dependency `prerelease` `` (probed in a temp
  justfile, exit 1), in body and index line; a sentence adds the first-install
  case: the install block is in the source repo's root `README.md`, and its
  command fetches `install.sh` from the same tag (third round; claude-plugin-dev
  `README.md:91`).
- `gitlore-stale-hook-shim` (added, second round):
  `gitlore skipped: hooks dir is stale` exits 0 (`scripts/lib/util.sh:111-113`),
  so the push lands with no memory published; agent remedy
  `(cd /abs/path/to/repo && claude -p ping)` unsandboxed, then push again. Third
  round: no `originSessionId` (the stamping path writes it only when absent, so
  absent is honest for a Bash-written file); `modified:` set to the current UTC
  time. Round 4: body and index line add the older shim's
  `.git/gitlore-pre-push: exec: …/scripts/git-hooks/pre-push: not found` with
  the same remedy. Round 5: adds that `claude -p ping` is a fresh process whose
  SessionStart re-fires, so `plugin-upgrade-batch.sh:125`'s "by rewriting
  gitlore.* git config" warning does not forbid it. 1393 bytes.
- `claude-plugin-dev` index line (round 4): also routes installing or updating
  the toolkit vendored into `plugin-dev/` at a `dist-vX.Y.Z` tag, with
  `plugin-dev/README.md` as the manual.

Restored to their pre-cut state (review fix 1, see "Deferred to gitlore's
release"): `cc-memory-frontmatter-stamping` and
`gitlore-placeholder-remote-is-by-design`, body, frontmatter and root index
line, via `git checkout --` and the `HEAD:MEMORY.md` lines; `git diff HEAD`
shows neither file nor line changed.

Edited, kept:

- `owned-projects`: edify row now
  `| edify | edify | skills dispatch, review, release, token-counting, markdown, ground; agent brainstorm-name; bins edify-count-tokens, edify-markdown | yes |`
  (from the installed 0.4.0 tree; no `edify-cli`, pipeline skills or old
  agents).
- `feedback-atomic-commits`: rule 3 generalized to bookkeeping (TASK.md,
  TODO.md, a pointer bump, settings noise), with the unpushed condition and the
  behaviour-change naming sentence. Review fix: rule 2 and the "How to apply"
  exception now say a fix for a review finding is a commit of its own, never an
  amend, because the per-commit review loop reviews the fix commit; index line
  gains "but a review-finding fix is its own commit". Second round: rule 3 no
  longer bundles bookkeeping into an unrelated pending topic; it amends when it
  belongs by topic to an unpushed previous commit, else rides the next commit it
  belongs to; index line follows.
- `sandbox-effects` index line: second round adds zellij's
  `There is no active session!` literal.
- `cc-worktree-memory-freeze`: closing line rewritten to one pointer, the
  `~/.claude/projects/<encoded>/` encoding in `plugin-craft:session-transcripts`
  `references/locating.md` (checked: lines 58-84 there give the `[A-Za-z0-9]` ->
  `-` rule); the duplicated `hook-authoring` pointer dropped; D10 now "in
  gitlore's `docs/design.md`".
- `modified:` set to the current UTC time on every fact whose body the cut or
  the fix rewrote: `cc-worktree-memory-freeze`, `feedback-atomic-commits`,
  `markdown-reflow-gate`, `owned-projects`, `sandbox-effects`,
  `transcripts-are-ground-truth`, `claude-plugin-dev`.
- Tier index header (`memory/ddaanet/MEMORY.md` preamble): still said "shell and
  git gotchas". It originates in the tier file's own preamble, which
  `scripts/lib/index-compose.sh` preserves (root `memory/MEMORY.md` has no such
  text); rewritten there to "tool and Claude Code behaviour, design and review
  lessons, commit conventions". Composition kept it.
- `codex-plugin-bugs`: untouched.

Tier `edify` grep after the cut: only the new stubs and row.

## Links fixed

- `ddaanet/transcripts-are-ground-truth.md`:
  `[[verify-restart-before-structural-diagnosis]]` -> the
  `plugin-craft:verifying-plugin-changes` skill.
- `ddaanet/cc-worktree-memory-freeze.md`: `[[cc-project-dir-encoding]]` -> the
  `plugin-craft:session-transcripts` skill.
- `ddaanet/claude-plugin-dev.md`'s `[[edify-release-flow]]`: dropped with the
  edify sentence when the fact was rewritten.
- `ddaanet/markdown-reflow-gate.md`: `([[shared-claude]], Code)` cited the
  re-wrap sentence the size rule lost -> `craft:plan-contracts`
  `references/contracts-and-size.md` (re-wrap at line 51).
- No inbound link to the reduced `sandbox-effects` (bare-slug grep over
  `memory/`).
- Bullet-lead diff before/after: the cut's expected leads gone, three stubs and
  the brief bullet added, whitespace moved, size lead re-texted; after the
  review fixes the "Recall reads two routing tables" lead is back in place.

Fixed on the coordinator's go: `memory/skill-eval-exercises-the-trigger.md:30`
`[[jsonl-slash-command-shape]]` -> `plugin-craft:session-transcripts`
`references/entry-shapes.md`.

## Settled open points

1. Settled by the review fix: `feedback-atomic-commits` rule 2 makes a
   review-finding fix the exception, a commit of its own.
2. Done on the coordinator's go: `owned-projects` rows for plugin-craft
   (+`session-transcripts`) and shell-scripting (+`bats-gotchas`, `git-gotchas`,
   `just-gotchas`), names checked in the installed cache.
