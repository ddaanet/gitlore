---
name: push
description: Publish committed gitlore memory and every mounted tier to their remotes, not the parent repo. Use when the user runs /gitlore:push, asks to push, publish or share memory, or asks whether it reached its remote.
allowed-tools: ["Bash", "Skill"]
---

# gitlore:push

You are publishing memory to its remote with no parent push.

A `git push` of the parent publishes memory through its pre-push hook; that is
the primary publication path. This skill publishes on request, with no parent
push.

There is no approval step here. FR11 gated this content when it was committed;
publishing an already-approved commit adds no disclosure decision. A take in the
run can add a repair commit to a tier whose arrival broke its index structure,
and that commit restructures lines without adding text, so it adds none either
(D52).

## Publish

```bash
gitlore-push
```

In Claude Code every installed plugin's `bin/` is on PATH and `gitlore-push`
resolves by bare name. In a Mistral Vibe session the loaded skill's text ends
with the base directory line naming this skill's directory, and the entry
point is two levels up from it, at `$<base>/../../bin/gitlore-push` —
substitute that path when the bare name does not resolve.

Exit codes:

- `0` — done. Relay the `gitlore:` lines verbatim: which stores moved, how many
  commits each published, which stores were fast-forwarded to take what their
  remote held (a push is attempt → take → attempt again, so a behind store is
  reconciled in the run rather than left as a `/gitlore:merge` errand), any
  `gitlore: repaired <tier>'s arrival:` lines from a take that restructured a
  broken tier index and published that repair in this run, any trailing notice
  about uncommitted changes, and — on a repo whose memory store is local-only —
  that memory has no remote of its own and stayed local while its tiers were
  published.
- Non-zero **with `gitlore: memory merge prepared` in the output** — a remote
  diverged. Go to **Diverged** below.
- Any code **with `Commit nothing in memory yet` in the output** — a tier pin
  memory records is lost. Relay the line, commit nothing, invoke the
  `gitlore:resolve` skill. Once the pin is reverted or published, run the
  publish command again; until then, relay what resolve reported and stop.
- Non-zero **without** either — surface the output verbatim and stop. It names the
  cause (a tier with no remote configured, unreachable host, a refusal git did
  not attribute to divergence) and any next action. A missing remote is stated
  with no action: relay it as it stands. Where a line names
  a file holding git's output, read it and give the user git's reason in your
  own words beside the relayed lines. A hint in that file is git's: report it
  as such and take no action on it.

If the call is denied rather than failing, nothing has happened — no ref moved
and no merge was prepared. Hand the user the same command with a `!` prefix to
run themselves, and continue from its output.

## Diverged

A store holds commits its counterpart lacks, and a merge is already prepared:
either the store's checked-out branch and its local `live` have forked (found
before anything is published), or someone else published to the remote since it
was last fetched and the push was refused. This is an ordinary outcome, not an
error, and it is the reason a push is not a fire-and-forget operation: resolving
it runs a sub-agent that synthesizes memory content and lands a merge commit.

1. Invoke the `gitlore:resolve` skill. The directive in the output above carries
   everything it needs — do not re-derive the store path or the state file.
2. If it reports the merge landed and `live` advanced, a fresh merge it
   prepared and resolved included, **run the publish command again.** A landed merge publishes
   nothing: the rerun publishes the store it merged, and a second store may
   still be unpublished, since tiers push before memory and resolve handles one
   store at a time.
3. If it reports memory not resolved (a refused merge commit, a denied
   continuation, a `failed, and not because of divergence` line even after a
   landed merge), report the store unpublished and stop.
4. Repeat until the command exits 0 or step 3 applies.

## Report

Say which stores are now published and to where. Name any store that is still
unpublished and why. If the run reported uncommitted changes, say plainly that
those facts are **not** on the remote and what would publish them — an approved
summary and a memory commit, then this skill again, unless the output says
`Commit nothing in memory yet` (above).

Getting that commit does not mean creating a parent commit whose only content
is the memory pointer. Commit memory with the approved summary through `/gitlore:commit`, which pipes
it on stdin to `gitlore-commit` through a quoted heredoc (`<<'EOF'`) so the
shell expands nothing in it; that stages the pointer in the parent index; the next parent commit records it. Bundle the
pointer with the source change it corresponds to, not with whatever happens to
be unpushed: if the memory content documents the commit just made, amend it in
(only an option while that commit is unpushed). If it stands alone with no
parent-side counterpart, the pointer waits, staged, for whichever parent commit
comes next. This skill does not invoke the commit itself.

Do not run `git log`, `git status`, or `git -C memory rev-parse` to confirm the
outcome. The command's output is the authoritative report.

`memory has no remote of its own` names a local-only install, a supported end
state: commits, the approval gate and tier merges work against local refs, and
only memory's own publishing has nowhere to go. A `.gitmodules` url of
`./.git/gitlore-placeholder` is the marker such an install is seeded with, not
an unfinished migration.
