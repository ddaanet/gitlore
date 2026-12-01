Design questions held for a design pass are in `plans/2026-11-23-design-questions.md`.




- Shrink-the-tier leftover: `owned-projects.md`'s edify row gains `skills/requirements/` and `agents/guides/` once edify commits content there (both still empty on 2026-11-24). Detail and record: plans/2026-11-23-tier-shrink.md.

- Memory-worthiness (asked for by my human partner on 2026-11-17): the three-line reply (`Owner:`, `Learning:`, `Forward value:`) was applied on 2026-11-19. Left: on or after 2026-12-01 (about 40 more reviews at October–November's 3.5 to 3.7 a day), recount on the report's filters (labels present before the summary, challenges per review); if the rate has not moved, add a gate on `gitlore-commit`, not more text. Study: plans/2026-11-19-report-memory-worthiness.md; applied text, evals and left-to-do: plans/2026-11-23-memory-worthiness-followup.md.

- Run tests/session_fetch_timeout.bats on a Mac: the bounded fetch watchdog (`gitlore_fetch_bounded`, scripts/lib/util-merge-state.sh) passes 13 of 13 under a Linux-built bash 3.2.57 through `tools/test-macos.sh` (2026-11-22), which leaves Darwin's process groups and signals and the BSD userland unrun. `GITLORE_FETCH_TIMEOUT` is documented in the reference nodes only; no user-facing list of env variables exists.

- The index size notices still claim a preload D92 rules out: `gitlore_index_mount_size_line` (scripts/lib/index-sync.sh:228,234, with `GITLORE_INDEX_LOADER_CUTOFF_BYTES`) says the index tail "is dropped from every session", scripts/cc-hooks/index-sync-post.sh:191,250,254 and commands/install.md:29 name an always-loaded budget or loader cap; nodes tiered-memory.md:85, index-authoring-sync.md:209 and cc-memory-retrieval.md:77 carry the same premise. Decide whether the cutoff arm goes, then reword the notices and nodes to D92 (docs/references/active-recall.md:147). Found by the 2026-12-01 release review.
