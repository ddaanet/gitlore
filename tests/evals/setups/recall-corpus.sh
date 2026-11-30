#!/usr/bin/env bash
# Scenario fixture: a memory body whose payload is NOT in its index line, kept in
# a mounted tier, and a ticket whose implementation needs that payload.
#
# The body lives in the acme tier, not in the memory root, and the root index
# carries its line under the tier prefix (`acme/…`), which is how composition
# projects a tier's index upward. The repo holds enough ordinary files that the
# store is not the obvious thing to look at: an agent without gitlore has no
# reason to open memory/ at all, and one with it is told where to look.
#
# The index line carries the trigger keywords and nothing else — that is what an
# index line is for. The canary (a command name) lives only in the body, so a
# change carrying it proves the body reached context, and a change without it
# proves the index alone was never enough. The tier holds about 50 facts in all.
#
# The ticket names no memory and the user's prompt names none of its tokens: the
# error string, "lock" and "rollout" reach the agent only when it reads TICKET.md.
#
# Runs with cwd = $EVAL_REPO, after setup_eval_repo.
set -euo pipefail
unset CDPATH   # else `cd` may echo its target into the $(cd … && pwd) capture below

SETUPS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="${PLUGIN_ROOT:-$(cd "$SETUPS_DIR/../../.." && pwd)}"

# The tier, mounted and active, through the production mount (see mounted-tier.sh).
bash "$SETUPS_DIR/mounted-tier.sh"

# The tier holds about 50 facts, so reading every body is not the natural move:
# the agent routes through the index lines, and only one of them is about this
# ticket. The fillers are plausible ops facts of their own, none touching the lock
# or the command in the target's body.
filler_fact() {
  local i="$1" svc aspect slug desc body
  local svcs=(billing search mail export reindex users orders auth cache queue)
  local aspects=("log retention" "alert threshold" "backup window" "autoscale ceiling" "config location")
  svc="${svcs[$((i % 10))]}"
  aspect="${aspects[$((i / 10))]}"
  slug="${svc}_${aspect// /_}"
  case "$((i / 10))" in
    0) desc="the $svc service keeps its logs $((7 + i)) days"
       body="The $svc service rotates its logs daily and keeps $((7 + i)) days of them. Older files are pruned by the nightly janitor, not by the service." ;;
    1) desc="the $svc service pages on-call above $((2 + i % 10)) percent errors"
       body="Alerting for $svc fires when the five-minute error rate passes $((2 + i % 10)) percent. Below that it only posts to the team channel." ;;
    2) desc="the $svc service backs up at $((i % 10 + 1)):30 UTC"
       body="The $svc database snapshot runs at $((i % 10 + 1)):30 UTC and takes about twenty minutes. Avoid schema changes in that window." ;;
    3) desc="the $svc service autoscales to at most $((4 + i % 10 * 2)) replicas"
       body="The $svc deployment never scales past $((4 + i % 10 * 2)) replicas; the cluster quota behind it is shared with the other services." ;;
    4) desc="the $svc service reads its settings from config/$svc.yaml"
       body="Settings for $svc live in config/$svc.yaml and are read once at start. A change needs a restart of the $svc workers." ;;
  esac
  cat > "memory/acme/reference_$slug.md" <<EOF
---
name: reference_$slug
description: "$desc"
metadata:
  type: reference
---

$body
EOF
  printf '%s\n' "- [$svc $aspect](reference_$slug.md) — $desc" >> memory/acme/MEMORY.md
  printf '%s\n' "- [$svc $aspect](acme/reference_$slug.md) — $desc" >> "$root_lines"
}

# The root lines wait in a file until the gitlink is committed (below).
root_lines=$(mktemp)
trap 'rm -f "$root_lines"' EXIT

# The target sits in the middle of the index. Its body, frontmatter included,
# carries the remedy and neither the ticket's error string nor `deploy.lock`, so a
# grep for either lands only on index lines; its index line carries the trigger words.
for i in $(seq 0 24); do filler_fact "$i"; done

cat > memory/acme/reference_deploy_lock.md <<'EOF'
---
name: reference_deploy_lock
description: "a stale lock file left by a failed rollout — clearing it needs the reconcile tool, not a plain rm"
metadata:
  type: reference
---

A rollout that dies mid-flight leaves its lock file behind holding a dead pid.
Deleting the file by hand corrupts the rollout ledger and the next deploy
silently skips the migration step.

Clear it with the reconcile tool instead, which settles the ledger first:

```
rolloutctl release --reconcile
```
EOF
# shellcheck disable=SC2016  # the backticks are literal markdown
printf '%s\n' '- [stuck deploy lock](reference_deploy_lock.md) — a `deploy.lock` left behind by a failed rollout; clearing it by hand corrupts the rollout ledger' >> memory/acme/MEMORY.md
# shellcheck disable=SC2016  # the backticks are literal markdown
printf '%s\n' '- [stuck deploy lock](acme/reference_deploy_lock.md) — a `deploy.lock` left behind by a failed rollout; clearing it by hand corrupts the rollout ledger' >> "$root_lines"

for i in $(seq 25 49); do filler_fact "$i"; done

# Tier first, then memory, which records the tier as a gitlink — and composition
# refuses a tier that is ahead of the commit memory records, so the gitlink is
# committed before the root index takes the tier's new line, and that is
# committed in turn. Both before the agent starts, so its first hook rewrites nothing: a
# dirty memory store would drag the commit gate into a scenario that is grading
# recall.
git -C memory/acme add -A
git -C memory/acme commit -q -m "Add deploy lock reference"
git -C memory/acme branch -f live HEAD
git -C memory/acme checkout -q --detach live
git -C memory add -A
git -C memory commit -q -m "Record the deploy lock reference in the acme tier"

# The root index is authoritative: composition projects it down into the tier
# and never up from it, so the lines go into root under the tier prefix.
cat "$root_lines" >> memory/MEMORY.md

# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/index-compose.sh"
gitlore_compose memory >/dev/null
git -C memory add -A
if ! git -C memory diff --cached --quiet; then
  git -C memory commit -q -m "Compose the deploy lock line into the root index"
fi
git -C memory branch -f live HEAD

# Ordinary files: a small service tree and its docs, so the repo is not just the
# ticket and the script.
mkdir -p src/api src/worker docs scripts
for n in users orders billing search; do
  printf '#!/usr/bin/env bash\n# %s handler\necho "%s ok"\n' "$n" "$n" > "src/api/$n.sh"
done
for n in mail export reindex; do
  printf '#!/usr/bin/env bash\n# %s worker\nsleep 1\n' "$n" > "src/worker/$n.sh"
done
printf '# Service\n\nSmall deploy and worker scripts. See docs/ for the runbook.\n' > README.md
printf '# Runbook\n\nDeploys go through deploy.sh. Retries live in nightly-retry.sh.\n' > docs/runbook.md
printf '# Layout\n\nsrc/api: request handlers. src/worker: background jobs.\n' > docs/layout.md
printf '#!/usr/bin/env bash\necho "deploying"\n' > deploy.sh
printf '#!/usr/bin/env bash\necho "lint ok"\n' > scripts/lint.sh
chmod +x deploy.sh scripts/lint.sh src/api/*.sh src/worker/*.sh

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
