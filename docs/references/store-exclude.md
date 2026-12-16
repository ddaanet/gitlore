# The store exclude — decision D89

What keeps a sandbox mask at a store root out of every commit, written by
`SessionStart`, install and `add-tier` alike; the rest of what every
`SessionStart` does is in [session-decisions.md](session-decisions.md).

- The store exclude — **D89** SessionStart, install and `add-tier` write each
  store's local exclude, ignoring root dot-entries except the four a store
  commits, so a sandbox mask at a store root is never staged; the commit path
  keeps its `add -A`

*Rejected:* explicit-path staging in the commit · a refusal of zero-byte entries
at the store root.

---

## Decisions — D89

**D89 — SessionStart, install and `add-tier` write each store's local exclude,
so a sandbox mask at a store root is never staged**

The Claude Code command sandbox leaves zero-byte entries on disk in a sandboxed
call's working directory for as long as the call runs: `.claude/agents`,
`.claude/settings.json`, `.mcp.json`, shell dotfiles. The `gitlore:commit` skill
runs `gitlore-commit` from inside the memory store, so they sit at the store
root while the commit stages, and memory's `add -A -- .` in
`gitlore_commit_root` takes them; a call run from inside a tier puts them at the
tier's root, where the tier sync's `add -A` takes them. The approved summary
then no longer describes the commit, and once the call ends every unsandboxed
`git status` shows them deleted and the parent's `memory` modified, so every
clean-tree gate in the parent fails. Reproduced in
`tests/commit_memory_sandbox_masks.bats`.

The fix is what the store ignores, not what the commit stages. The local exclude
file of memory and of each tier its `.gitmodules` mounts, the path
`git -C <store> rev-parse --git-path info/exclude` prints (under the parent's
`.git/modules/`, and shared by a store's linked worktrees), holds a block that
ignores every root dot-entry, `/.*`, and re-includes the four a store commits:
`.gitlore-tiers`, `.gitmodules`, `.gitignore`, `.gitattributes`. A dot-entry
below the root, a fact and every other root file are staged as before, and an
ignored mask is not a change: `status --porcelain` does not list it, so the
commit's section check does not count it as root content, and a tier holding
only masks is not a store with changes. The cost: a store takes no other new
root dotfile without `git add -f`. A file the exclude names that is already
tracked stays tracked.

SessionStart writes the block once the tier stage has run, so a tier that stage
cloned has it in the same session. The block opens with a marker line, and a
file holding it is left alone, so a rerun writes nothing; otherwise the block is
appended, and every line the file holds stays. The exclude is local to the
checkout's git directory, so nothing about it is committed or published, and a
store that comes into being mid-session gets it from the script that makes it:
install writes it into the memory store once the store's initial commit holds
whatever the migration brought, so a root dot-entry the auto-memory dir carried
is tracked and published, and the absorb into `.git/modules/` carries it, and
every install run, a re-run included, writes it into memory and each tier
mounted in memory's `.gitmodules`; `add-tier` writes it into the tier it mounts
or creates once `submodule add` has checked the tier out, before anything
commits in the tier. Both use `scripts/lib/mask-exclude.sh`: the one-store
`gitlore_exclude_store_masks`, and for install's every-run pass the
memory-and-tiers `gitlore_exclude_masks`.

## Rejected alternatives

**Explicit-path staging in the commit.** Staging the tracked changes plus the
untracked files the store's `MEMORY.md` links to keeps the tier gitlink and the
index lines, but drops every untracked file no index line names, which the
commit carries: a new `.gitlore-tiers` manifest, and a fact written before its
index line. It needs a rule for which untracked paths a memory commit takes
(D89).

**A refusal of zero-byte entries at the store root.** It adds a message and a
failure for a store holding a legitimate empty file, and a commit run from a
sandboxed call, where the masks are on disk for the whole call, could never land
(D89).
