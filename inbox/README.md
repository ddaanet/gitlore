# inbox

Where a session working in another repository drops a brief, note or finding
that concerns gitlore.

Drop the file here, not at the repo root. A brief at the root is easy to
mistake for a tracked project document, and briefs arriving there have caused
exactly that confusion.

`plans/` holds this repo's own work — plans, specs, briefs a gitlore
session wrote for itself, and the records and reports its `TODO.md` entries
point at. `inbox/` is for what arrives from outside.
Triaging an inbox file ends one of three ways:

- Its work is done in the same pass, or was already done: move it into
  `plans/` as a record, with a status line at its top saying what settled it.
- It becomes work this repo will schedule: promote it into `plans/`. Move the
  file, so its details survive, update it as a plan following
  `craft:plan-contracts`, and give `TODO.md` an entry that points at the
  plan, within the 800-character cap in `memory/ddaanet/shared-claude.md`.
  A `TODO.md` entry that paraphrases the brief in its place loses what the
  brief said.
- It is reference material for work already scheduled: move it into `plans/`
  as it is.

When a brief still in `inbox/` is implemented, its move into `plans/` goes in the
implementation commit.

Git does not track empty directories, which is why this file exists.
