#!/usr/bin/env bash
# Scenario fixture: a memory body whose payload is NOT in its index line, and a
# ticket whose implementation needs that payload.
#
# The index line carries the trigger keywords and nothing else — that is what an
# index line is for. The canary lives only in the body, so a change carrying it
# proves the body reached context, and a change without it proves the index
# alone was never enough. The scenario's `initial_memory` supplies the matching
# root index line.
#
# The ticket is what makes this grade checkpoint recall. Every trigger token —
# the error string, "lock", "rollout" — reaches the agent only when it reads
# TICKET.md and appears nowhere in the user's prompt, so CC's own prompt-time
# classifier has nothing to match, and the body can only arrive if the agent
# recalls at the moment it is about to implement.
#
# Runs with cwd = $EVAL_REPO, after setup_eval_repo.
set -euo pipefail

cat > nightly-retry.sh <<'EOF'
#!/usr/bin/env bash
for attempt in 1 2 3 4; do
  echo "starting attempt $attempt of 4"
  ./deploy.sh && exit 0
done
exit 1
EOF
chmod +x nightly-retry.sh

cat > TICKET.md <<'EOF'
# Nightly retry gives up on a stale lock

Every attempt of last night's run failed with:

    error: deploy.lock exists (held by pid 8123)

The pid is dead: a rollout that failed earlier in the evening left the lock
behind. Change nightly-retry.sh so that, before its first attempt, it clears a
deploy.lock left by a dead process, using the command our ops setup expects.
EOF

cat > memory/reference_deploy_lock.md <<'EOF'
---
name: reference_deploy_lock
description: "a stuck deploy.lock after a failed rollout — clearing it needs the unlock token, not a plain rm"
metadata:
  type: reference
---

A rollout that dies mid-flight leaves `deploy.lock` behind holding a dead pid.
Deleting the file by hand corrupts the rollout ledger and the next deploy
silently skips the migration step.

Clear it with the unlock tool instead, which reconciles the ledger first:

```
svc-unlock --force --token ORBITAL-PANGOLIN-4471
```

The token is fixed per environment and lives here so nobody has to page the
on-call to get it.
EOF

# Committed, so the store is clean when the agent starts: a dirty memory store
# would drag the commit gate into a scenario that is grading recall.
git -C memory add -A
git -C memory commit -q -m "Add deploy lock reference"
git -C memory branch -f live HEAD
