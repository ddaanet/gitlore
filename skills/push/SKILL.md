---
name: push
description: Publish committed gitlore memory and every mounted tier to their own remotes, without pushing the parent repo. Use when the user runs /gitlore:push, asks to push, publish, or share memory, or asks whether memory has reached its remote. Also use at the end of a session that committed memory but will make no parent push, so the facts do not stay local. Not for committing memory — that is the approved-summary path — and not a substitute for `git push` of project code.
allowed-tools: ["Bash", "Skill"]
---

# gitlore:push

You are publishing memory to its remote with no parent push.

Memory `live` advances locally on every memory commit, but nothing reaches the
memory remote until a `git push` of the parent runs its pre-push hook. A session
that commits memory and ends leaves every fact in the local clone only. This
skill closes that gap on its own.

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
- Non-zero **without** it — surface the output verbatim and stop. It names the
  cause (a tier with no remote configured, unreachable host, a refusal git did
  not attribute to divergence) and any next action. A missing remote is stated
  with no action: relay it as it stands.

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
2. When it finishes, **run the publish command again.** A landed merge publishes
   nothing: the rerun publishes the store it merged, and a second store may
   still be unpublished, since tiers push before memory and resolve handles one
   store at a time.
3. Repeat until the command exits 0.

## Report

Say which stores are now published and to where. Name any store that is still
unpublished and why. If the run reported uncommitted changes, say plainly that
those facts are **not** on the remote and what would publish them — an approved
summary and a memory commit, then this skill again.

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
