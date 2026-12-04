---
description: Install gitlore in this repository
argument-hint: "[memory-path]"
allowed-tools: ["Bash", "Read", "Edit", "Write", "Skill(gitlore:memory-writing)"]
---

# /gitlore:install

1. **Gather inputs.** Run `git config --file .gitmodules submodule.gitlore-memory.path` at the repo root. If it prints a path, that is the memory path: use it without asking, whatever `$1` says. Otherwise use `$1` if supplied, or ask the user (default: `memory`).

2. **Choose the memory remote (D8 — explicit confirmation required).** Determine the proposed remote and confirm before any external action:
   - Run `git config --get remote.origin.url` in the repo. If it returns a URL and `gh auth status` succeeds, the default is **auto-create on GitHub**. Compute the proposed name as `<parent-repo-base>-memory` (the parent origin's repo name with `-memory` appended) and the visibility to match the parent (public parent → public, else private). The owner is always the account `gh api user -q .login` prints, whoever owns the parent: run it and show what it prints. For a memory repository owned by an organisation, the user creates an empty one there and gives its URL: use **url mode**. Show the user the full proposal — owner, repository name, visibility — plus this notice:
     > Memory pushed to this remote may contain any context Claude has recorded — project details, decisions, or incidental session content. Each memory commit is reviewed and confirmed before it's pushed, so you control what goes up.
     Ask for explicit confirmation. Treat only a clear affirmative as approval.
   - If `git config --get remote.origin.url` prints no URL, the parent has no remote: use **local-only mode**, unless the user gives a memory URL (**url mode**).
   - If the user prefers a different host or already has an empty remote, ask for the clone URL and use **url mode**.
   - If `gh` is unavailable/unauthed and the user has no URL, or the user declines remote creation, use **local-only mode** (memory works in-repo).

3. **Run the installer** with the confirmed mode. This step writes `.gitmodules`, absorbs the memory submodule gitdir under `.git/`, and pushes a remote — all of which the Claude Code command sandbox blocks. Run it with the sandbox **disabled**.
   - Auto-create (default): `"${CLAUDE_PLUGIN_ROOT}/scripts/install/run.sh" "<memory-path>"`
   - Existing URL: `"${CLAUDE_PLUGIN_ROOT}/scripts/install/run.sh" "<memory-path>" url "<remote-url>"`
   - Local-only: `"${CLAUDE_PLUGIN_ROOT}/scripts/install/run.sh" "<memory-path>" local`

   If it exits non-zero with a "command sandbox is blocking install" message, re-run the exact command it prints (the same invocation, mode and url included, sandbox disabled). Surface stderr verbatim on non-zero exit and stop. Relay stdout and stderr to the user on success.

4. **Review the migrated facts.** Only when the installer reported `gitlore: migrated auto-memory from <src> into <path>`. That store came from Claude Code's own auto-memory, written under generic memory instructions with no review gate and no index cap; a scaffolded store has nothing to review, so skip this step when the line is absent.

   Invoke the `gitlore:memory-writing` skill and hold every migrated fact against it — whether it should exist at all, whether another artifact owns it, whether the body survives the strip, and whether its index line carries the literal a future session arrives holding, or for a HOW line the task condition — then apply what it finds. The edits sit uncommitted on top of the installer's `Initial memory` commit and reach the user through the FR11 approval gate when memory is next committed, which is the intended path.

   Report what changed. Run `wc -l -c "<memory-path>/MEMORY.md"`, which prints lines, then bytes. Past 200 lines, Claude Code's preload cuts the index; past 25,000 bytes it may (the cap is 25,000 characters, and a byte count is a conservative proxy). In either case say so and name `/gitlore:index-audit`, which owns the store-wide pass.
