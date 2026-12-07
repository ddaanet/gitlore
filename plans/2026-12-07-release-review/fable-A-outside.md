# Release review 6fb69ec4, slice A — out-of-slice findings

From the delegated `/code-review high main...dev`, kept verbatim (HTML entities
decoded). The review read the code for both; neither was probed, by it or by
this agent, since another agent covers these files.

## O1. `scripts/install/init-submodule.sh:47` — low (review: nit)

- Summary: "The new install refusal states as fact that
  `.git/modules/gitlore-memory` is "the git directory of a memory submodule
  removed earlier" and prints an `rm -rf` for it. The same state arises when the
  checked-out branch simply lacks the `.gitmodules` entry while another branch's
  live store sits there, or when a previous install died midway through step 4.
  Fix: word the message for both causes and tell the user to check for unpushed
  memory on other branches before deleting."
- Failure scenario: "gitlore is installed on `dev`; the user checks out `main`
  (no entry), cleans the leftover `memory/` directory and runs install with a
  new path. The refusal calls dev's live store a removed leftover; following the
  printed `rm -rf` destroys unpushed memory commits and breaks dev's checkout."
- Probed: no.

## O2. `scripts/install/create-remote.sh:94` — low (review: nit)

- Summary: "Auto mode now installs local-only whenever the parent has no remote
  named `origin`, even if it has a remote under another name. The guard reads
  only `remote.origin.url`, while `docs/references/installation.md` describes
  the case as "Parent has no remote"; before this change such a parent got a
  gh-created memory remote. Fix: either test for any remote (`git remote`
  non-empty) or say "no `origin`" in the docs and in the notice."
- Failure scenario: "Parent cloned with `git clone -o github ...`, or holding
  only an `upstream` remote, with gh authenticated: `/gitlore:install` in auto
  mode prints "installed local-only" and creates no memory remote, with nothing
  saying the remote's name was the reason."
- Probed: no.

## Out-of-slice files that in-slice findings touch

Not separate findings; the finding and its evidence are in
`review-6fb69ec4-A.md`.

- `scripts/hook-manager/wire-lefthook.sh:30,45`,
  `scripts/hook-manager/wire-overcommit.sh:29`,
  `scripts/hook-manager/wire-direct.sh:73-76`,
  `scripts/hook-manager/wire-husky.sh:21` — the wirings through which the hook's
  stdin can arrive empty (A1, high). Not in the diff; the hook's new dependence
  on stdin is.
- `docs/references/memory-remote.md:105` — low, read only: "No script compares
  `.gitmodules`'s url with the remote's, so the two may differ in protocol" is
  no longer true once `pre-push` compares them (A6, part of the review's finding
  on `pre-push:127`).
- `scripts/lib/util.sh:139-147` (`gitlore_memory_path`) — its 128 on a malformed
  working-tree `.gitmodules` is what `pre-push:88` folds into "no submodule"
  (A4).
