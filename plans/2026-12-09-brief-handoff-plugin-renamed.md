# The autodrive-handoff plugin is now handoff

Status, 2026-12-13: done; the `.gitignore` comment names handoff.

From a handoff-plugin session, 2026-12-09. The Claude Code plugin
`autodrive-handoff` is renamed back to `handoff` (the GitHub repo is now
`ddaanet/handoff`, and the old URL redirects).

## What to change

`.gitignore`, line 6, a comment only: "Written by autodrive-handoff until it
adopts gitlore:commit (D70)." becomes "Written by handoff until it adopts
gitlore:commit (D70).". The ignored paths themselves do not change. Everything
else in this repo that names the old plugin is history; leave it.

## When

Any time; a comment has no ordering constraint with the plugin's release.
