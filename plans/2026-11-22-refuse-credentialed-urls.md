# Refuse a url that carries a secret, at the mount and at install

Decided by my human partner on 2026-11-22, in place of cutting credentials out
of git's relayed words: "Just don't use it insecurely, we control how we use git
right?"

## Why

A secret reaches git's error text only when a remote's url holds one, and the
one place gitlore wires such a url is where it accepts it:
`gitlore-add-tier https://user:token@host/…`, and a memory url a person supplies
at install. Commit 3a51698d cut the credential from git's words at the relays
instead; its review (`plans/2026-11-22-report-credential-relay-review.md`)
produced five forms the cut missed and eleven relays outside the helper, an open
list. That commit is reverted.

The premise, also my human partner's, stated on 2026-11-22 about the launcher
shim: a repository Claude runs in is already trusted. A credential in a user's
own git config (`pushurl`, `insteadOf`, a hand-run `remote set-url`) is theirs,
and git prints it in every terminal they use; gitlore does not police it.

## Tasks, as contracts

1. `gitlore-add-tier` refuses a url that carries a secret, before any git call
   takes it.
   - True when done: a `scheme://` url other than ssh with any userinfo, and an
     ssh url (`ssh://` or scp form) with a password, exit non-zero with one
     message naming the remedy: a credential helper (`gh auth setup-git`) or an
     ssh url. An ssh login alone (`git@host`) is accepted.
   - The message shows the url with its credential cut and never as given.
   - Checked by: bats tests driving add-tier in a fixture, each failing without
     the refusal; nothing is mounted, staged or cloned after a refusal.
2. Install refuses a person-supplied memory url the same way.
   - Find the entry point from `docs/references/memory-remote.md`; the url `gh`
     returns never carries one.
3. What the refusal makes unreachable goes, with its tests, per
   `craft:removing-cleanly`.
   - The message substitutions 0d17c1e9 added to add-tier.
   - The userinfo cut on the mount path (`.gitmodules`, the mount commit
     message), where no credentialed url arrives any more.
   - `gitlore_url_for_display` stays wherever a url read from a user's config is
     shown.
4. The docs say so, in the present tense.
   - D80's "Shown" rule in `docs/references/memory-remote.md` and the url
     paragraph of `docs/references/tier-mount.md` ("the tier's own remote still
     keeps it").
   - The conclusion lines in `docs/decisions.md`, with "cutting the credential
     from git's relayed words" and "keeping a mounted url's credential" as
     rejected alternatives by name.
   - The trust premise above, recorded in the design doc where the threat model
     belongs.

## Cost, accepted

Someone who relies on a token in the url, a CI runner with no helper for
instance, cannot mount that way. They can run `git remote set-url` by hand
afterwards.

## Notes for the run

- Run the touched test files with the scripts under bash 3.2.57 as well:
  `OLD_BASH=<build> MODERN_BASH=/bin/bash tools/test-macos.sh <files>`. The
  cut's percent-decoder passed under bash 5 and failed there.
- The medium review of this change also covers the revert commit and the
  triage-documents commit b15f3e7e, which have had none.
