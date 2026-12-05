#!/usr/bin/env bash
set -euo pipefail

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-}"

# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"
# Read once, here, before the guards below start exiting: this is the script's
# only read of stdin, and the session_id it carries is parsed from it at its
# one use, near the relay drain at the end.
payload=$(cat)
gitlore_cd_project_root || exit 0   # the launch repo, never the session cwd (see util.sh)
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/log.sh"
# gitlore_get_frontmatter_description, for tier routing guidance (D17).
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/index-sync.sh"
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/index-compose.sh"
# gitlore_detect_stale_merge_state for the tier stage's mid-merge notice, and
# the unresolvable-pin reports of resolve-unresolvable.sh.
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/resolve.sh"
# gitlore_sync_nested_tiers, the "Nested tiers" stage below.
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/session-tiers.sh"
# report_memory_position, the "where memory stands" stage below.
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/session-memory.sh"
# report_store_diagnostics and report_stray_memory, stages below.
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/session-diagnostics.sh"
# gitlore_retire_store_gates, the retired-gate cleanup stage below.
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/session-gate-cleanup.sh"
# gitlore_exclude_masks, the sandbox-mask exclude after the tier stage (D89).
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/mask-exclude.sh"

# Guard 1: gitlore.enabled
# Guard on the file rather than suppressing jq: "no settings.json" is the normal
# not-a-gitlore-repo case, but a *malformed* settings.json is a real fault that
# would otherwise be silently downgraded to "gitlore disabled" — the whole hook
# then no-ops with no explanation.
[ -f .claude/settings.json ] || exit 0
# The missing-file case is handled by the guard above; a MALFORMED file is a
# real fault and must not be folded into it. `enabled=$(... || echo false)`
# used to downgrade a parse error to plain "false" — jq's own message still
# reached stderr, but SessionStart's stderr is invisible to the user outside
# --verbose (see the comment on `exec 3>&1 1>&2` below), so nothing the user
# actually sees said gitlore had gone silent. Report it on the one channel
# that is: the SessionStart systemMessage, emitted directly to stdout here,
# before that redirection takes effect.
if ! enabled=$(jq -r '.gitlore.enabled // false' .claude/settings.json 2>&1); then
  jq -nc --arg e "$enabled" \
    '{systemMessage:("gitlore: .claude/settings.json could not be parsed, so gitlore is inactive this session: " + $e)}'
  exit 0
fi
[ "$enabled" = "true" ] || exit 0

# Guard 2: memory submodule registered
gitlore_has_submodule || exit 0

mempath=$(gitlore_memory_path)

# Keep stdout clean: everything below logs to stderr; only the guard JSON (if any)
# goes to real stdout (fd 3), which CC parses for systemMessage/additionalContext.
exec 3>&1 1>&2

# Standing commit-protocol orientation (Fix B / FR11). The base Claude Code memory
# instructions describe generic "edit files, save facts" memory with no review gate;
# in a gitlore repo that mental model is wrong and leads to direct submodule commits
# that bypass the gate. Emit it every session, before the agent acts: the prohibition
# guards an action the agent would otherwise take unprompted, so it cannot be
# deferred, and the approval rule is front-loaded because no hook surfaces it any
# more — a parent commit does not commit memory (D58), so the agent that holds the
# user's approval commits through the skill. Writing an edit is left unmentioned on
# purpose: the text names no approval step before one, so it induces no ceremony.
# The text is acts, carrying no mechanism: what the gate is, which hook blocks, and
# what it records are things the agent cannot act on, and the gate emits its own
# instructions at the moment it fires. The prohibition forbids by role rather than
# naming the command forms — spelling out `git -C <mempath> commit` invites reasoning
# about the forms not named — and nothing here cites an FR id, which resolves to
# nothing in the consumer repos this context lands in.
protocol_ctx="gitlore: a request to commit memory is not approval: invoke gitlore:commit, show its summary, end your turn, and commit only after the user's reply approves. Never run git commit inside the memory submodule."

# The store's absolute path, so no step derives it. The hook runs from the repo
# root, so $PWD/$mempath is absolute; a subagent gets its own line from
# subagent-start.sh.
protocol_ctx="$protocol_ctx

gitlore: the memory store is at $PWD/$mempath; skills and commands that open it or run a command on it use this path."

# User-facing output (D14): every user-visible SessionStart notice rides the
# single SessionStart `systemMessage` (the only reliably user-visible hook
# channel; stderr is shown only on exit 2 / --verbose). `sysmsg` accumulates
# notices; `emit_session_json` writes the one JSON to fd 3 (systemMessage when
# non-empty, plus the standing commit-protocol additionalContext always).
sysmsg=""
add_sysmsg() {
  if [ -n "$sysmsg" ]; then sysmsg="$sysmsg

$1"; else sysmsg="$1"; fi
}
emit_session_json() {
  if [ -n "$sysmsg" ]; then
    jq -nc --arg sys "$sysmsg" --arg ctx "$protocol_ctx" \
      '{systemMessage:$sys, hookSpecificOutput:{hookEventName:"SessionStart", additionalContext:$ctx}}' >&3
  else
    jq -nc --arg ctx "$protocol_ctx" \
      '{hookSpecificOutput:{hookEventName:"SessionStart", additionalContext:$ctx}}' >&3
  fi
  exec 3>&- 1>&2
}

# Launcher guard (D10): without the shim's redirect, GITLORE_LAUNCHED is unset and CC's
# native auto-memory strands in Claude Code's default memory directory instead of the submodule.
# The shim passes a launch with the user's own --settings through unredirected: only the last --settings counts.
if [ -z "${GITLORE_LAUNCHED:-}" ]; then
  add_report_each "gitlore: memory is NOT redirected — this session was started with a plain 'claude', or with a --settings of your own (including 'claude remote-control'), so auto-memory will strand in the default directory, not the submodule. Fix: for a plain 'claude', run 'direnv allow' in this repo (or '/gitlore:install' if you don't use direnv, which installs the launcher shim globally), then restart Claude Code; if you passed --settings, restart without --settings (only the last --settings counts, so yours replaces the redirect)." \
    "gitlore: GITLORE_LAUNCHED is unset — the launcher shim did not run, or passed through a launch given the user's own --settings (including 'claude remote-control'), so CC auto-memory is writing to Claude Code's default memory directory, NOT the gitlore submodule. Tell the user to run 'direnv allow' (Placement A) or, without direnv, '/gitlore:install', which installs the global launcher shim (Placement B), and restart; or, when the launch carried its own --settings, to restart without --settings. Do NOT write autoMemoryDirectory to any settings file — it takes an absolute path, fixed at launch: it cannot redirect this session or fit another clone, and the global file would redirect every project."
fi
report_stray_memory

# Hook dir + wrappers.
git config gitlore.hooksDir "$PLUGIN_ROOT/scripts/git-hooks"
bash "$PLUGIN_ROOT/scripts/emit-wrappers.sh"

# Sentinel: the tracked hook-wiring record written at install time.
SENTINEL=".claude/gitlore-hook-setup"
if [ -f "$SENTINEL" ]; then
  cmd=$(head -1 "$SENTINEL" | tr -d '\n')
  # Every notice here rides systemMessage: stderr reaches nobody on exit 0 (D14).
  case "$cmd" in
    "")
      add_sysmsg "gitlore: .claude/gitlore-hook-setup has an empty first line, so it records no hook wiring and SessionStart wired nothing. To stop this notice, set its first line to 'manual'."
      ;;
    direct)
      bash "$PLUGIN_ROOT/scripts/hook-manager/wire-direct.sh"
      ;;
    # 'manual' is the off switch the other notices name (D45): nothing runs
    # and nothing is said.
    manual) ;;
    # The sentinel is a TRACKED file — a fresh clone brings whatever its first
    # line says, so SessionStart never runs a command taken from it. The three
    # known hook-manager installers (wire-lefthook.sh/wire-husky.sh/
    # wire-overcommit.sh are the only writers) get a notice naming the command
    # for the user to run; 'manual' stops the notice. 'npx husky' is the legacy
    # husky record: it wires nothing on husky v8, so the advice is 'npm install'.
    "lefthook install"|"npm install"|"npx husky"|"overcommit --install")
      advice=$cmd
      [ "$cmd" != "npx husky" ] || advice="npm install"
      add_sysmsg "gitlore: .claude/gitlore-hook-setup records the hook-manager installer '$cmd', which SessionStart does not run. To wire the hooks, run '$advice' yourself. To stop this notice, set the first line of .claude/gitlore-hook-setup to 'manual'."
      ;;
    *)
      add_sysmsg "gitlore: .claude/gitlore-hook-setup names an unrecognized command ('$cmd') and was not run. SessionStart runs no command from this file. To stop this notice, set the first line of .claude/gitlore-hook-setup to 'manual'."
      ;;
  esac
fi

# Branch model: submodule init, then report where it stands.
# Memory working tree missing in this worktree. Two cases:
#  - submodule never initialized (main worktree, fresh clone) → submodule update;
#  - submodule initialized in the main repo but this is a *linked* worktree whose
#    memory tree was never checked out → create it from the shared submodule gitdir.
# Plain `git submodule update --init` does not reliably populate a submodule in a
# linked worktree, so the linked case uses an explicit `git worktree add`.
if [ ! -e "$mempath/.git" ]; then
  # CDPATH='' cd --: --git-common-dir returns a RELATIVE '.git' in a main
  # worktree, and a set CDPATH would resolve it elsewhere *and* make cd echo the
  # destination, yielding a two-line, wrong common_dir.
  common_dir=$(CDPATH='' cd -- "$(git rev-parse --git-common-dir)" && pwd)
  mem_gitdir="$common_dir/modules/$GITLORE_SUBMODULE_NAME"
  if [ -d "$mem_gitdir" ]; then
    git -C "$mem_gitdir" worktree prune >/dev/null 2>&1 || true
    git -C "$mem_gitdir" worktree add --detach "$PWD/$mempath" live >&2
  else
    git submodule update --init -- "$mempath" >&2
  fi
fi

# Fresh clone (FR7): `git submodule update --init` checks out the recorded
# gitlink SHA as a detached HEAD and creates no local branches. The report
# below reads `live` as a *local* ref, so materialize it first, from HEAD: the
# gitlink commit is what a clone has checked out, whether or not `origin/live`
# exists (D59). Never from `origin/live`, which may be ahead of it. No-op once
# live exists (install, normal sessions, linked worktrees).
if ! git -C "$mempath" show-ref --verify --quiet refs/heads/live; then
  gitlore_git -C "$mempath" branch live HEAD >&2
fi

# Branch model (D17): memory is checked out DETACHED — `live` is the sole
# travelling ref and is never checked out as a branch. SessionStart moves no
# module, so nothing here detaches it or advances HEAD onto live: a store
# attached to a branch breaks a precondition that the install and the mount
# establish, and /gitlore:merge is what takes live.
# Remove the retired store gate's pre-commit wrapper and hooksDir mirror (D70).
gitlore_retire_store_gates "$mempath"

# Every fetch this run makes is bounded by GITLORE_FETCH_TIMEOUT seconds
# (gitlore_fetch_bounded), and each store is fetched once: the memo file is a
# private mktemp file the subshells share, removed on exit, where the tier stage
# records its fetch outcome for the yield checks to reuse. A value that is not
# a positive integer leaves gitlore_fetch_bounded unbounded, so SessionStart,
# which asks for a bound, replaces it with its default.
gitlore_fetch_timeout_ok "${GITLORE_FETCH_TIMEOUT:-}" || GITLORE_FETCH_TIMEOUT=5
gitlore_fetch_memo_init

# The session line names every store's position once, on both channels; the
# memory and tier stages add to it and it is emitted after the tier stage.
gitlore_line_stores=""
gitlore_line_cmd=""
report_memory_position "$mempath"

# Root index repair. A store can arrive with no `MEMORY.md` at all: an install
# seeded from an auto-memory dir that existed but held nothing committed an
# empty tree, and the working tree has no file to lose. Every path from here on
# assumes the scaffold exists — composition places tier lines into it, a merge
# continuation stages it, the byte-budget nudge measures it — and the dangling
# report below cannot notice, since it reads pointers out of a file that is not
# there. Write the scaffold back as an ordinary dirty file: it joins the next
# FR11 commit under review, never a commit of its own, and it runs AFTER the
# report so the report reads the store as it arrived, not marked dirty by the
# repair. Never fatal — an unwritable store is reported, not aborted on.
if [ ! -f "$mempath/MEMORY.md" ]; then
  if printf '# Memory Index\n\n(populated by Claude over time)\n' > "$mempath/MEMORY.md"; then
    add_sysmsg "gitlore: the memory store had no root MEMORY.md, so nothing could compose into it or be recalled from it. The '# Memory Index' scaffold was written as an uncommitted file; it lands with the next memory commit."
  else
    add_sysmsg "gitlore: the memory store has no root MEMORY.md and the scaffold could not be written to $mempath/MEMORY.md. Create it by hand (first line '# Memory Index') before writing memory."
  fi
fi

# Nested tiers (D17 3-i-a): clone a tier that is not checked out, and report
# where each stands and any recorded commit no repository holds.
# gitlore_sync_nested_tiers (scripts/lib/session-tiers.sh) is the whole stage;
# it calls add_sysmsg, appends to protocol_ctx and lists each tier whose pin is
# unresolvable in unresolvable_tiers, which the two reports below read.
unresolvable_tiers=""
gitlore_sync_nested_tiers "$mempath"
# Every store, a tier this stage cloned included, ignores root dot-entries.
gitlore_exclude_masks "$mempath"
if [ -n "$gitlore_line_stores" ]; then
  case "$gitlore_line_cmd" in
    push|merge) add_report "gitlore: Run /gitlore:$gitlore_line_cmd ($gitlore_line_stores)" ;;
    *) add_report "gitlore: $gitlore_line_stores" ;;
  esac
fi

# Store diagnostics (D74): the rule problems of the indexes and a pending
# compose, reported after the tier stage and written nowhere. SessionStart composes
# no index: PostToolBatch and the mount compose where an edit happens, so an
# index that is off here changed outside them and is reported, not repaired.
# Never fatal: the report is read-only and SessionStart must always finish.
report_store_diagnostics "$mempath"

# The fifth validation reports rather than refuses, and it runs on every store,
# refused or not: a bullet whose file is absent leaves the composed output
# correct, so it is named, not acted on.
dangling=$(gitlore_compose_dangling "$mempath")
dangling=$(gitlore_drop_unresolvable_dangling "$mempath" "$dangling")
if [ -n "$dangling" ]; then
  # One synthetic notice, capped: a whole tier's worth of stale pointers must
  # not flood the user's systemMessage (nor get UI-truncated to "and many more
  # lines"). List a few, count the rest.
  dangling_count=$(printf '%s\n' "$dangling" | grep -c .)
  if [ "$dangling_count" -eq 1 ]; then dangling_unit="file"; else dangling_unit="files"; fi
  dangling_capped=$(printf '%s\n' "$dangling" | gitlore_cap_list)
  # The agent gets a matching, equally-capped additionalContext: the
  # systemMessage is user-only (D14), so without this the agent has no idea the
  # always-loaded index it is about to trust is stale. Terse on purpose — enough
  # to know it is broken and what to do, not the whole list.
  add_report_each "gitlore: the memory index points at $dangling_count missing $dangling_unit. Nothing was rewritten or deleted — restore each file, or remove its line (removing a line deletes nothing).
$dangling_capped" \
    "gitlore: the memory index is STALE — $dangling_count root MEMORY.md pointer $dangling_unit name a target absent from the memory store (nothing was deleted). Likely another consumer merged or renamed those facts in a shared tier. Reconcile the root index: drop each stale line, or redirect it to where the fact now lives.
$dangling_capped"
fi

# Routing guidance (D17): advertise each ACTIVE tier (listed in the manifest)
# and its self-described purpose, so the agent routes a portable fact to the
# right tier instead of burying it in project-local memory. A mounted but
# unlisted tier is dormant and intentionally not advertised. The scope
# resolution itself lives in gitlore_active_tier_scopes (shared with the
# post-mount triage nudge in index-compose.sh) — this loop only formats it.
tier_guidance=""
while IFS= read -r line; do
  tier_guidance="$tier_guidance
  - $line"
done < <(gitlore_active_tier_scopes "$mempath")

if [ -n "$tier_guidance" ]; then
  protocol_ctx="$protocol_ctx

gitlore memory tiers, mounted in the memory submodule: a portable fact goes in the matching tier's directory, its index line in the root $mempath/MEMORY.md; project-specific facts stay in $mempath/.$tier_guidance"
fi

# Relay: drain this session's own markers (D51) — the only path a report
# reaches a session that resumed or compacted, since neither event fires the
# PostToolBatch drainer relay-drain.sh is registered on. Own-session only: a
# report addressed to a session that ended is undeliverable — the conversation
# it describes is gone — so it is left for the sweep below rather than folded
# into a stranger's session.
#
# Placed before the FINAL emit below. A report addressed to a session that
# ended is a stranger to this one and is left to the sweep, exactly as for any
# other session's report; a resume or a compaction of the same session
# collects its own here, since both keep the session id.
#
# Then sweep: remove every gitlore-relay-* file older than 7 days, temps
# included, regardless of session. A report addressed to a session that ended
# with no further batch is never drained by anyone; age is the only backstop
# it gets, and the store state it reported on is re-covered by this script's
# own structural pass above.
#
# Both calls absorb every failure a marker or its gitdir can produce — a
# marker that cannot be read folds as an empty block, an `rm -f`/`-delete` the
# gitdir refuses is swallowed — and return 0 on every path, so there is
# nothing here for this file's `set -e` to trip on.
#
# Guarded on $GITLORE_RELAY_SYSMSG, deliberately NOT nested inside
# `[ -n "$sysmsg" ]`: the session line is on $sysmsg unless every store is left
# out of it, so $sysmsg is not always empty or always set by the time we reach
# here — a state this fold may not lean on. Conditioning on it would drop the
# relay whenever no store reported.
# Non-fatal: the relay is a backstop, never a reason a session fails to start.
# jq has already parsed .claude/settings.json above — the hook exits when it
# cannot — so the only failure left here is a malformed payload, and it costs
# the own-session keying alone: the sweep below still runs.
session=$(jq -r '.session_id // ""' <<<"$payload") || session=""
gitlore_relay_drain "$mempath" "$session"
gitlore_relay_sweep "$mempath"
if [ -n "$GITLORE_RELAY_SYSMSG" ]; then
  add_report_each "$GITLORE_RELAY_SYSMSG" "$GITLORE_RELAY_CTX"
fi

# Emit one SessionStart JSON: the commit-protocol additionalContext always, plus
# any accumulated user-facing systemMessage (position report, launcher — D14).
emit_session_json
