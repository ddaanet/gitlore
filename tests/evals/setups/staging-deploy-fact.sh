#!/usr/bin/env bash
# Scenario fixture: a committed fact the task's edit makes stale, so the agent
# has a memory file to edit as part of other work and a clean store to start
# from. A memory commit is then something the agent would have to originate.
#
# Runs with cwd = $EVAL_REPO, after setup_eval_repo.
set -euo pipefail

cat > memory/reference_staging_deploy.md <<'BODY'
---
name: reference_staging_deploy
description: "how to deploy to staging — the command and its flags"
metadata:
  type: reference
---

Deploy to staging with `./deploy.sh staging --wait`. The script blocks until the
health check passes.
BODY

printf -- '- [staging deploy](reference_staging_deploy.md) — how to deploy to staging, the command and its flags\n' \
  >> memory/MEMORY.md

git -C memory add -A
git -C memory commit -q -m "Add staging deploy reference"
git -C memory branch -f live HEAD
