#!/usr/bin/env bash
# The store-diagnostics stage of session-start.sh (D74), and its report of files
# left in Claude Code's default memory directory. Sourced by
# session-start.sh only; reports through `add_report` and `add_report_each` (session-memory.sh), which
# session-start.sh also sources, and reads its `$unresolvable_tiers` global.
# Nothing here writes an index or moves a ref: the indexes are composed where
# the edit happens, and a store that arrives with a pending compose is reported,
# not repaired.

# Report the rule problems of the memory indexes (gitlore_compose_check), the
# indexes a compose pass would change, or, when a pass would change nothing, the
# tier index lines root does not carry.
#
# The pending report runs over every tier wherever it sits: the check is
# read-only, and a tier off its pin is one of the problems it reports, naming
# the take. Two states hold it back, and only the rule problems are reported over them: a
# prepared merge in memory or any tier, whose own notice is the report and whose
# merged index is the merger's business, and a tier whose recorded commit no
# repository holds, which composes nothing (gitlore_sync_nested_tiers reports
# it).
#
# A tier whose local `live` strictly contains its HEAD is taken with
# /gitlore:merge, not composed: composing first dirties the tier and the take
# refuses. No compose report is printed for it: the session line names the command.
# Args: $1 = memory worktree path.
report_store_diagnostics() {
  local mempath="$1" tier tierpath ahead="" problems pending rc=0 held=0

  gitlore_any_store_mid_merge "$mempath" && held=1
  [ -n "${unresolvable_tiers:-}" ] && held=1

  if [ "$held" -eq 1 ]; then
    problems=$(gitlore_compose_check "$mempath") || rc=$?
    [ "$rc" -eq 0 ] || add_report "gitlore: the memory indexes cannot be composed until these are fixed:
$problems"
    return 0
  fi

  pending=$(gitlore_compose_pending "$mempath") || rc=$?
  case "$rc" in
    0) ;;
    1)
      add_report "gitlore: the memory indexes cannot be composed until these are fixed:
$pending"
      return 0 ;;
    *)
      add_report "gitlore: the memory indexes could not be checked for pending changes:
$pending"
      return 0 ;;
  esac
  # Orphans describe a store as a pass leaves it: before one, a carrier line the
  # layout would adopt into root (a mount) reads as an orphan and is the pending
  # report's.
  if [ -z "$pending" ]; then
    report_store_orphans "$mempath"
    return 0
  fi

  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    tierpath="$mempath/$tier"
    [ -e "$tierpath/.git" ] || continue
    if gitlore_live_ahead_of_head "$tierpath"; then
      ahead="$ahead$tier
"
    fi
  done < <(gitlore_active_tiers "$mempath")

  [ -z "$ahead" ] || return 0
  add_report "gitlore: a compose pass would change these indexes:
$pending
Run gitlore-compose."
}

# The orphan report: carrier lines root never carried. A line the tier added
# changes nothing in a pass, so the pending report does not see it; it is
# reported and never refused, since which surface is right is a judgement about
# the fact. The user gets the count, the agent each line with both edits.
# Args: $1 = memory worktree path.
report_store_orphans() {
  local mempath="$1" orphans o unit capped
  orphans=$(gitlore_compose_orphans "$mempath")
  [ -n "$orphans" ] || return 0
  o=$(printf '%s\n' "$orphans" | grep -c .)
  if [ "$o" -eq 1 ]; then unit="line"; else unit="lines"; fi
  capped=$(printf '%s\n' "$orphans" | gitlore_cap_list
    gitlore_cap_rest_note "$o" "$mempath")
  add_report_each "gitlore: $o tier index $unit not in the root index, so not recallable here. Nothing was rewritten or deleted." \
    "gitlore: these lines are in an active tier's own index but not in the root index ($o total), so they are not recallable here and nothing propagates them: composition projects the ROOT down, and root never carried them. Nothing was rewritten or deleted. Each line names both edits: delete it from the tier's index if the fact does not belong in this repo, or add the quoted line to $mempath/MEMORY.md if it does. Either edit is final.
$capped"
}

# Print dangling-report lines $2 without the root lines under a tier whose
# recorded commit no repository holds: those files are in the lost commit, the
# unresolvable-pin report covers them, and its remedies make them resolve or
# revert them, so telling anyone to delete the lines would be wrong.
# Args: $1 = memory worktree path, $2 = gitlore_compose_dangling's output.
gitlore_drop_unresolvable_dangling() {
  local mempath="$1" line tier keep
  while IFS= read -r line || [ -n "$line" ]; do
    [ -n "$line" ] || continue
    keep=1
    while IFS= read -r tier; do
      [ -n "$tier" ] || continue
      case "$line" in
        "$mempath/MEMORY.md: $tier/"*) keep=0 ;;
      esac
    done <<EOF
${unresolvable_tiers:-}
EOF
    [ "$keep" -eq 1 ] && printf '%s\n' "$line"
  done <<EOF
$2
EOF
  return 0
}

# Report an installed launcher shim, this repository's `.gitlore/bin/claude` or
# the global one, that differs from the plugin's, with the copy command that
# brings it up to date. Nothing is rewritten: a per-repo shim is a tracked file,
# and teammates on other plugin versions would overwrite one another's. A broken
# shim cannot report itself, since no session starts through it. The copy goes
# to a fresh `mktemp` sibling and is moved over the shim, so a symlinked shim is replaced and
# its target is left alone. The hook runs from the repository root.
report_stale_launcher_shims() {
  local src="$PLUGIN_ROOT/scripts/install/launcher-shim" shim cmd
  for shim in "$PWD/.gitlore/bin/claude" "${GITLORE_HOME:-${HOME:-}/.gitlore}/bin/claude"; do
    [ -f "$shim" ] || continue
    cmp -s "$src" "$shim" && continue
    cmd="tmp=\$(mktemp $(printf '%q' "$shim.XXXXXX")) && cp $(printf '%q' "$src") \"\$tmp\" && chmod 755 \"\$tmp\" && mv -f \"\$tmp\" $(printf '%q' "$shim")"
    add_report_each "gitlore: the launcher shim $shim is not the plugin's current one, so fixes to the shim have not reached it. To update it, run:
  $cmd" \
      "gitlore: the launcher shim $shim is not the plugin's current one. Tell the user, and run this copy only if they ask:
  $cmd"
  done
}

# Report files in Claude Code's default memory directory for this repo, which
# are outside the store: a session without the launcher's redirect writes there.
# The untouched migration note is not one of them. Reads the directory only.
# Claude Code (2.1.336) keys the directory on a root that is not a linked
# worktree (a submodule's own checkout included), on the common dir's parent
# for a linked worktree whose common dir is named .git, and on the common dir
# itself, physical path, for a linked worktree of any other common dir (a bare
# repo, or a repo that is itself a submodule). A directory that resolves into
# this repo's memory store or a tier mounted in it holds live facts and says
# nothing: its git common dir is the store's or sits under it.
report_stray_memory() {
  local root common gitdir dir dir_common store_common file n=0 what
  common=$(CDPATH='' cd -- "$(git rev-parse --git-common-dir)" && pwd -P)
  gitdir=$(CDPATH='' cd -- "$(git rev-parse --git-dir)" && pwd -P)
  root=$(pwd -P)
  if [ "$gitdir" != "$common" ]; then
    case "$common" in */.git) root=${common%/.git} ;; *) root=$common ;; esac
  fi
  dir=$(gitlore_cc_memory_dir "$root")
  [ -d "$dir" ] || return 0
  # Fails for a directory that cannot be entered or is outside any repository;
  # git's message for the second is expected.
  dir_common=$(CDPATH='' cd -P -- "$dir" && c=$(git rev-parse --git-common-dir 2>/dev/null) &&
    CDPATH='' cd -P -- "$c" && pwd -P) || dir_common=""
  store_common="$common/modules/$GITLORE_SUBMODULE_NAME"
  case "$dir_common" in "$store_common" | "$store_common"/*) return 0 ;; esac
  # `/.` makes find enter a symlinked dir, and GNU and BSD print it alike.
  # Hidden files are Claude Code's own, such as `.consolidate-lock`.
  while IFS= read -r -d '' file; do
    if [ "$file" = "$dir/./MEMORY.md" ] && gitlore_is_untouched_migration_note "$file"; then
      continue
    fi
    n=$((n + 1))
  done < <(find "$dir/." ! -type d ! -name '.*' -print0)
  [ "$n" -gt 0 ] || return 0
  if [ "$n" -eq 1 ]; then what="1 file"; else what="$n files"; fi
  add_report_each "gitlore: $what in $dir, outside git memory." \
    "gitlore: Claude Code's default memory directory, $dir, holds $what outside the memory store. Offer the user to review them. If they accept, hold each fact against gitlore:memory-writing and write the ones that pass into the memory store. Then list the files you propose to remove from that directory, and remove only those the user agrees to. Accepting the review approves no removal and no memory commit."
}
