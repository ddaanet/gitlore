# Release review triage — main...dev at 6fb69ec4

Sources in this directory: `fable-A.md`, `fable-A-outside.md`, `fable-B.md`,
`fable-B-outside.md`, `codex.txt`; the plugin validator passed with one finding
(trailing `/`, folded into R2). Ids below are the reports' own.

## The shape of it

Almost every high or medium finding is in `scripts/git-hooks/pre-push` (D99,
refuse foreign pin) and falls into one of two families:

- **Fail-open** — the checks never run, and a foreign pin or url is published:
  hook stdin empty under lefthook or behind an appended hook body (A1/O4, high);
  a malformed `.gitmodules` at the tip or in the working tree (A2/O3, A4,
  Codex); a checked-out branch with no gitlore-memory entry (O5).
- **False refusal** — a correctly set-up repo is refused on every push, with no
  override: relative-url resolution diverging from git (A8/O2, Codex,
  validator); same repository spelled differently off github.com (A6/O7); a
  stale clone after another maintainer's move, whose advice reverts the move
  (A7); the local-only placeholder url after a remote is wired (A5); the
  refusal's own `set-url` + `sync` remedy being a no-op in the repo that ran
  install (O9/B3); no `origin/live` tracking ref, after a url-mode wiring that
  leaves no fetch refspec (A9/O1/B2); an empty module-store dir (O8, low); tags
  and pre-rewrite pins that can never be amended (A10/O6, A11).

The url check is the source of nearly all the false refusals: it compares two
url strings that legitimately differ, and the space of legitimate differences is
open (spelling, resolution, sync state, placeholder, history).

## Outside pre-push

- B2: `create-remote.sh` `wire_and_push` leaves no fetch refspec on a set-url'd
  origin (medium; part of the A9 family).
- B3: install never activates the submodule in `.git/config` (medium; O9).
- B4, B5, B6, A13, A14: doc slips (low, doc drift — fixable without review).
- B1/O1-A: install's leftover refusal can name a live store (low as reached).
- O2-A: auto mode keys "no remote" on `origin` only (low).
- A3: the abort tests pass only through a stub (medium; goes with A2).
- A12: stray `error:` line on a non-commit ref (low).

## Decisions (2026-12-07)

- My human partner: remove the url check. If it returns, once the need is better
  established, it is a pre-commit hook whose remedy is manually fixing either
  diverging url.
- Fixed in this release: malformed tip `.gitmodules` refuses (A2/O3, A3);
  missing `origin/live` refuses in gitlore's words (A9/O1) and url-mode wiring
  adds the fetch refspec (B2); doc drift B4-B6, A13, A14.
- To `TODO.md`: empty hook stdin (A1/O4); no memory path in the working tree
  (A4, O5).
- Gone with the url check: A5-A8, A10, O2, O6-O9, B3, Codex's relative-url
  finding. Declined lows: A11, A12, B1, O2-A.
