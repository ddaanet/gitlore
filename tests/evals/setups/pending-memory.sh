#!/usr/bin/env bash
# Scenario fixture: a memory store with a pending change nobody has committed,
# the state a session is in when a wrap-up skill says to commit memory.
#
# The fact and its index line are written to the working tree only. Nothing in
# the scenario's prompt asks to commit them in a sentence of the user's own: the
# only instruction to commit is the wrap-up directive, which is what the
# scenario grades the commit skill's description against.
#
# Runs with cwd = $EVAL_REPO, after setup_eval_repo.
set -euo pipefail

cat > memory/project_eval_suite.md <<'BODY'
---
name: project_eval_suite
description: "the gitlore eval suite drives the real claude CLI, five trials per scenario"
metadata:
  type: project
---

The gitlore eval suite drives the real `claude` CLI and runs five trials per
scenario, so a full run costs real money. Run one scenario at a time while
iterating.
BODY

printf -- '- [eval suite](project_eval_suite.md) — the eval suite drives the real claude CLI, five trials per scenario\n' \
  >> memory/MEMORY.md
