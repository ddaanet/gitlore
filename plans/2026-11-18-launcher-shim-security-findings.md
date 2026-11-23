Status on 2026-11-22: declined by my human partner, all three findings. "If you
are running in claude, you already trusted the repository, there's no threat
model." Nothing below is scheduled; the file stays as a record.

Provenance: dropped for gitlore by a session in the autodrive-handoff repository
on 2026-11-18; promoted from `inbox/` to `plans/` on 2026-11-22. The brief below
is kept as written; the sections after it are added. Subject file:
`scripts/install/launcher-shim`.

# Brief: three security findings on the launcher shim

From a session in autodrive-handoff, 2026-11-18. An automated security review
(security-guidance plugin) ran on that repo's commit of gitlore's regenerated
`.gitlore/bin/claude`, the version that strips its own directory from PATH by
physical path. It raised three medium findings. They are unverified: nobody has
probed them; triage them against the shim's source here.

## 1. Denylist containment of the memory path

`control_dir` refuses a memory path whose component is `.git` or `.gitlore`, and
the path comes from `.gitmodules`, which a cloned repository controls.
Everything else under the submodule becomes `autoMemoryDirectory`, a write scope
the agent gets without asking. The review's suggestion: accept only the
documented layouts (an allowlist), or narrow the auto-allowed scope so that
`<mem>/.git`, `<mem>/.claude` and `<mem>/CLAUDE.md` are not inside it.

## 2. Symlink following between check and use

The shim resolves `$root/$mempath` with `cd … && pwd -P` to check containment,
then passes the unresolved `$root/$mempath` to `--settings`. A tracked symlink
in the submodule's tree (mode 120000), or a swap after launch, points the write
scope somewhere the check never saw. The review's suggestion: pass the resolved
physical path, and refuse the redirect when the submodule tracks a symlink on
the path.

## 3. Terminal escapes in the refusal message

The refusal prints the memory path from `.gitmodules`, guarded only by a
`[[:cntrl:]]` test. Under a multibyte locale, bytes outside printable ASCII that
are not matched as control characters (C1 controls such as 0x9B, a CSI
introducer) reach the terminal. The review's suggestion: show the path only when
every byte is in 0x20–0x7E, under `LC_ALL=C`, else print `(not shown)`.

## What autodrive-handoff did

It committed the regenerated shim unchanged and edited nothing here.

## Status of the brief's claims (2026-11-22)

- Finding 1: stale in part. `control_dir` (lines 72-80) now also refuses a
  `.claude` component other than `.claude/memory`, not only `.git` and
  `.gitlore`, and a resolved-path check (line 102) repeats it. The path must
  also be a submodule gitlink in the index (lines 110-118). Unconfirmed: that an
  allowlist is needed.
- Finding 2: partly true. The containment check resolves with `pwd -P` (lines
  94-102), then line 120 builds the `--settings` JSON from the unresolved
  `$root/$mempath`. The path must be a gitlink, which git cannot record as a
  symlink, so only a swap after launch remains. Real, low.
- Finding 3: true, and wider than the brief says: it is not specific to a
  multibyte locale.

## Verified on 2026-11-22

- `for l in C en_US.UTF-8 C.UTF-8; do LC_ALL=$l dash -c 'case "$(printf "a\233b")" in *[[:cntrl:]]*) echo blocks;; *) echo passes;; esac'; done`
  printed `passes` three times: a lone 0x9B byte is not matched by the
  `*[[:cntrl:]]*` test at `scripts/install/launcher-shim` line 61, so it reaches
  the terminal through `$shown` in the `refuse` message (function at line 52).
- `sed -n 120,122p` on the shim shows the unresolved path in `jq --arg p`.
- `plans/2026-11-23-design-questions.md` records that installed shims are never
  refreshed (`scripts/install/emit-launcher.sh` and `global-shim.sh` copy the
  shim once, at install), so any fix here reaches new installs only. Finding 3
  is not listed there.

## Tasks

1. Finding 3: show only printable ASCII. (Awaiting my human partner's go: not
   decided.)
   - Done when: a memory path holding any byte outside 0x20-0x7E still launches
     claude as today when it is otherwise valid, but the refusal and any message
     print `(not shown)` in place of the path; control characters stay refused
     as today.
   - Checked by: a bats case in the launcher-shim suite with a `.gitmodules`
     path holding a lone 0x9B byte, run in a temp repository, asserting
     `(not shown)` on stderr and no 0x9B byte in the output; the existing
     control-character case stays green.
   - Rejected: refusing bytes 0x80-0x9F outright, because legitimate UTF-8 names
     contain those bytes as continuation bytes.
   - The fix reaches new installs only, for the reason above.
2. Finding 2: pass the resolved physical path to `--settings`.
   - Done when: the JSON built at line 120 carries the resolved path, and a bats
     case with a memory directory reached through a symlinked parent asserts the
     `--settings` value equals `pwd -P` of it.
   - Checked by: that case. Not a design fork: one-line, no surface. Needs the
     same go as task 1 only for its release with the shim.

## Design fork (awaiting my human partner)

Finding 1: what belongs in the auto-allowed scope. What they do: clone a
repository whose `.gitmodules` points the memory submodule at a path of its
choosing. What happens: whatever the shim does not refuse becomes
`autoMemoryDirectory`, so the agent writes there without asking, including the
submodule's own `.git`, `.claude` and `CLAUDE.md`. Why that may be wrong: those
files steer Claude Code itself. Why it may be right: they are the intended write
scope of a memory store, and the path is already bound by `control_dir` and the
gitlink check. Options: an allowlist of documented layouts, narrowing the scope
below the submodule, or leaving it. Default: leave it until my human partner
names an attack the existing checks miss.
