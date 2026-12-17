#!/usr/bin/env bash
set -euo pipefail

# Standalone push entry point (D20): publish the memory store and every mounted
# tier to their own remotes WITHOUT pushing the parent repo. The sibling of
# commit-memory.sh (D16) — that one takes the approved summary at an interactive
# moment, this one satisfies FR8 at one, so a session that commits memory and
# then ends can still leave every fact durable on its remote.
#
# Takes no arguments. There is nothing to approve: FR11 gated this content when
# it was committed, and publishing an already-approved commit adds no disclosure
# decision. Callers run it as `gitlore-push`, the plugin `bin/` name.
#
# Guards exit 0 (FR12 coexistence, NFR8): not a gitlore repo, no memory
# submodule, or a session-less worktree where memory was never checked out.
# Exit 1 carries a message on stderr naming any next action — including a
# prepared merge routed to /gitlore:resolve when a remote has diverged.

# Defensive: a caller's env may carry leaked repo-local GIT_* vars (see
# `.claude/rules/shell.md` "Git hook env leak"). Clear the full local-env-var set, not a hand-picked
# subset — GIT_COMMON_DIR/GIT_OBJECT_DIRECTORY can redirect submodule git ops.
# shellcheck disable=SC2046  # intentional word-splitting of the var-name list
unset $(git rev-parse --local-env-vars)

# The libraries shipped beside this script, never the ones `gitlore.hooksDir` or
# CLAUDE_PLUGIN_ROOT name: both can pin an older cache, and a newer script run
# by path would then call functions its libraries lack.
PLUGIN_ROOT=$(CDPATH="" cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/log.sh"
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/resolve.sh"

if [ $# -gt 0 ]; then
  echo "usage: gitlore-push   (no arguments; FR11 approval happened at commit time)" >&2
  exit 2
fi

# The launch repo, whatever directory the shell is in: a run from a
# subdirectory or from inside the store behaves like one from the root.
launch_rc=0
gitlore_cd_launch_repo || launch_rc=$?
case "$launch_rc" in
  0 | 2) ;;
  1)
    echo "gitlore: push: the project directory '$CLAUDE_PROJECT_DIR' cannot be entered." >&2
    exit 1 ;;
  *) exit 1 ;;
esac

mempath=$(gitlore_memory_path) || mempath=""

# Activation: no memory submodule → nothing to publish.
if [ -z "$mempath" ]; then
  printf 'gitlore: this repository has no memory submodule; nothing to publish.\n'
  exit 0
fi
# Session-less worktree: memory worktree not materialized → nothing to publish.
if [ ! -e "$mempath/.git" ]; then
  # shellcheck disable=SC2016  # backticks are markdown for the reader, not a command sub
  printf 'gitlore: memory is not checked out in this worktree, so there is nothing to publish here. Run `git submodule update --init %s` first.\n' "$mempath"
  exit 0
fi

# Record where each store's remote-tracking ref AND its local `live` sit BEFORE
# the push. The local sha is what separates publishing from taking: a store that
# was behind is fast-forwarded by this run, which advances `live` onto the
# remote's tip, so reading `live` afterwards cannot tell the two apart.
# Tab-separated with the path LAST: a tier path may contain spaces, and only the
# final field can absorb them.
store_state() {
  local p="$1" sha live
  sha=$(git -C "$p" rev-parse -q --verify refs/remotes/origin/live) || sha="-"
  # A store with no `live` gets one from HEAD before its push, so HEAD is
  # what it held.
  live=$(git -C "$p" rev-parse -q --verify live) ||
    live=$(git -C "$p" rev-parse -q --verify HEAD) || live="-"
  printf '%s\t%s\t%s\n' "$sha" "$live" "$p"
}

store_paths=()
store_shas=()
store_lives=()
while IFS=$'\t' read -r sha live path; do
  [ -n "$path" ] || continue
  store_shas+=("$sha")
  store_lives+=("$live")
  store_paths+=("$path")
done < <(
  store_state "$mempath"
  # Same guard the push loop applies: `git -C` into an unchecked-out submodule
  # walks up to the enclosing repo, which would report MEMORY's ref as the tier's.
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    [ -e "$mempath/$tier/.git" ] || continue
    store_state "$mempath/$tier"
  done < <(gitlore_tier_paths "$mempath")
)

# Every tier's reconcile and take, then memory's reconcile, before anything is
# published. A store that has forked from its own `live` (a commit made since the
# last take) prepares its merge here, and nothing goes out until it is resolved;
# a root merge prepared here records tiers that have already moved. This runs
# ahead of the publish, which would otherwise send HEAD to the remote while the
# merge that reconciles it is still owed.
gitlore_guard_every_store "$mempath"
# An exit here (a tier whose local `live` is ahead of HEAD and whose remote is
# left untaken, rc 2) can leave a tier taken earlier unrecorded until the next
# /gitlore:merge records it. Recording on every exit was rejected: on a clean
# root behind `origin/live` it manufactures a divergence.
GITLORE_TAKE_IN_PUSH=1 gitlore_take_tiers "$mempath"
gitlore_reconcile_one "$mempath" memory

# The publish itself — shared verbatim with pre-push, so the tier-before-memory
# ordering and the divergence policy cannot drift between the two entry points.
gitlore_start_push_record
gitlore_push_stores "$mempath"

# Reached only on success: gitlore_push_stores returns non-zero on every failure
# and `set -e` stops us above, so nothing below can report a push that did not
# happen. What was published comes from the pushes' own results, never from
# `origin/live`, which a read-only gitdir leaves where it was.
published=0
held=0
i=0
while [ "$i" -lt "${#store_paths[@]}" ]; do
  p="${store_paths[$i]}"
  before="${store_shas[$i]}"
  live_before="${store_lives[$i]}"
  i=$((i + 1))
  range=$(gitlore_pushed_range "$p")
  if [ -z "$range" ]; then
    # Not pushed: `origin/live` stands for the remote's tip, and one that has
    # not moved since before the run has nothing to tell.
    new=$(git -C "$p" rev-parse -q --verify refs/remotes/origin/live) || new="-"
    [ "$before" != "$new" ] || continue
    old=$new
  else
    old=${range% *}
    new=${range#* }
  fi
  if [ "$old" = "$new" ]; then
    # Nothing sent. A remote tip the store's `live` did not hold before the run
    # is someone else's: the run's fetch or take brought it in.
    if [ "$new" != "-" ] && \
       { [ "$live_before" = "-" ] || ! git -C "$p" merge-base --is-ancestor "$new" "$live_before"; }; then
      held=1
    fi
    continue
  fi
  published=1
  if [ "$old" = "-" ]; then
    printf 'gitlore: %s — first publish, remote live now %s\n' \
      "$p" "$(git -C "$p" rev-parse --short "$new")"
  else
    n=$(git -C "$p" rev-list --count "$old..$new") || n="?"
    printf 'gitlore: %s — published %s commit(s), remote live now %s\n' \
      "$p" "$n" "$(git -C "$p" rev-parse --short "$new")"
  fi
done
# Only when nothing was published AND nothing was held back: a store whose
# remote is ahead is not "already up to date", and gitlore_push_stores has
# already said what it is and which skill takes those facts.
if [ "$published" = "0" ] && [ "$held" = "0" ]; then
  printf 'gitlore: every store was already up to date; nothing needed publishing.\n'
fi

# A push publishes commits, so uncommitted work is not a failure here — but it is
# the one thing a user who just asked to publish would be wrong to assume landed.
dirty=""
for p in "${store_paths[@]}"; do
  [ "$(gitlore_memory_dirty "$p")" = "1" ] && dirty="$dirty $p"
done
if [ -n "$dirty" ]; then
  printf 'gitlore: NOT published — uncommitted changes remain in:%s. Commit them (approved summary + memory commit) and push again.\n' "$dirty"
fi

exit 0
