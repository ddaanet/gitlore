#!/usr/bin/env bash
# The compose pass parametrized by what it does with a computed index, and the
# read-only form of it. The write (gitlore_compose_write, in index-compose.sh)
# and the check (gitlore_compose_would_write) both take the content from
# gitlore_compose_render and both walk the indexes through gitlore_compose_pass;
# only the last step, writing the file or reporting that it would change, differs.
# Function-only and safe to source twice.

# Print index $1 as it reads once the bullets on stdin replace its bullet region,
# preamble and trailer kept.
gitlore_compose_render() {
  local file="$1" bullets pre
  bullets=$(cat)
  # The `x` keeps the command substitution from stripping the preamble's trailing
  # newlines, which are content.
  pre=$(gitlore_index_part "$file" preamble && printf x) || return 1
  pre=${pre%x}
  printf '%s' "$pre"
  # A bulletless index is ALL preamble, emitted verbatim — so one that arrived
  # unterminated would take the first bullet onto the end of its last line, and a
  # glued line is not a bullet: the pointer would be lost on write. Only ever a
  # separator, never normalisation — with no bullets there is nothing to separate
  # and the file is left exactly as it came.
  if [ -n "$bullets" ] && [ -n "$pre" ] && [ "${pre%$'\n'}" = "$pre" ]; then
    printf '\n'
  fi
  {
    [ -n "$bullets" ] && printf '%s\n' "$bullets"
    gitlore_index_part "$file" trailer
  }
}

# The read-only twin of gitlore_compose_write: same stdin, same report line
# ("composed <file>" when the index would change), and no file is written.
gitlore_compose_would_write() {
  local file="$1" new cur
  new=$(gitlore_compose_render "$file" && printf x) || return 1
  cur=$(cat -- "$file" && printf x) || return 1
  [ "$new" = "$cur" ] && return 0
  printf 'composed %s\n' "$file"
}

# The whole pass: validate, project root's lines DOWN into every active tier's
# carrier, then lay out the root index. $2 names the function that receives each
# computed index on stdin and its path as $1: gitlore_compose_write for the pass
# itself, gitlore_compose_would_write for the check. Return codes are those of
# gitlore_compose.
#
# The pass composes no tier UP: a tier ahead of its pin is refused by rule 7
# below, naming the take, and the take, the memory merge's continuation and the
# recovery are the paths that compose one up (gitlore_compose_up) and record or
# stage the gitlink before the next pass reads it. A tier rule 7 yields
# (gitlore_pin_yield_tiers) is not projected into either: its carrier holds
# rewords and deletions root has not taken, which the down projection would
# overwrite with root's text. So every tier the pass projects into sits on its
# pin, and root already holds what its carrier holds.
gitlore_compose_pass() {
  local mempath="$1" writer="$2"
  local root="$mempath/MEMORY.md"
  local active yielded tier changed="" out bullets
  [ -f "$root" ] || return 0

  # Both checks run before either verdict is read, so one refusal carries the
  # whole list. Rule 7 is here rather than in gitlore_compose_check because the
  # end of a take, the continuation and the recovery compose a tier whatever its
  # pin (see gitlore_compose_check_pins).
  local refused=0
  gitlore_compose_check "$mempath" || refused=1
  gitlore_compose_check_pins "$mempath" || refused=1
  [ "$refused" -eq 0 ] || return 1

  active=$(gitlore_active_tiers "$mempath")
  yielded=$(gitlore_pin_yield_tiers "$mempath")

  # Down first, then the root layout. The layout pass adopts a carrier for any
  # active tier root has no line for, and the down pass skips that tier, so
  # deleting a tier's last root line brings its whole block back: deactivating
  # the tier is what drops it from a repo (D36).
  #
  # ACTIVE tiers only. Root does not represent a dormant tier — it holds no line
  # for one — so it has no authority over that tier's carrier, and projecting an
  # empty opinion down would delete a whole store's index.
  while IFS= read -r tier; do
    [ -n "$tier" ] || continue
    [ -f "$mempath/$tier/MEMORY.md" ] || continue
    grep -Fqx -- "$tier" <<<"$yielded" && continue
    # Root with no line at all for this tier states nothing about it — the same
    # condition the layout pass adopts on, and projecting an absence down here
    # would empty the carrier a moment before the layout reads it. That is what
    # a mount, and a deactivate/reactivate round trip, both look like.
    gitlore_index_has_tier "$root" "$tier" || continue
    # The producer's status is checked before the writer sees anything, so a
    # failed projection leaves the carrier as it was. The `x` keeps trailing
    # newlines in the bullets.
    if ! bullets=$(gitlore_compose_down "$mempath" "$tier" && printf x); then
      [ -n "$changed" ] && printf '%s' "$changed"
      printf 'could not compose %s; it was left untouched\n' "$mempath/$tier/MEMORY.md"
      return 2
    fi
    bullets=${bullets%x}
    if ! out=$(printf '%s' "$bullets" | "$writer" "$mempath/$tier/MEMORY.md"); then
      [ -n "$changed" ] && printf '%s' "$changed"
      printf 'could not write %s\n' "$mempath/$tier/MEMORY.md"
      return 2
    fi
    changed="$changed$out
"
  done <<EOF2
$active
EOF2

  if ! bullets=$(gitlore_compose_root_bullets "$mempath" && printf x); then
    [ -n "$changed" ] && printf '%s' "$changed"
    printf 'could not compose %s; it was left untouched\n' "$root"
    return 2
  fi
  bullets=${bullets%x}
  if ! out=$(printf '%s' "$bullets" | "$writer" "$root"); then
    [ -n "$changed" ] && printf '%s' "$changed"
    printf 'could not write %s\n' "$root"
    return 2
  fi
  changed="$changed$out"

  [ -n "$changed" ] && printf '%s\n' "$changed"
  return 0
}

# Print the path of each index a compose pass would change, one per line. It
# writes no index and no file in a store, and moves no tier. Return 0 with no
# output when the store is composed; 1 when the pass would refuse (the problems
# on stdout, as gitlore_compose prints them); 2 when an index could not be read.
gitlore_compose_pending() {
  local out rc=0
  out=$(gitlore_compose_pass "$1" gitlore_compose_would_write) || rc=$?
  if [ "$rc" -ne 0 ]; then
    printf '%s\n' "$out"
    return "$rc"
  fi
  [ -z "$out" ] || printf '%s\n' "$out" | sed 's/^composed //'
  return 0
}

# Print the abort for the pending indexes in $1 (newline-separated paths). The
# agent arm names the bin entry; a terminal has no bin/ on PATH, so its arm names
# the script by path.
gitlore_say_compose_pending() {
  local pending="$1" bin
  bin=$(CDPATH="" cd -P -- "${BASH_SOURCE[0]%/*}/../.." && pwd)/bin/gitlore-compose
  gitlore_say_for_agent_or_user \
    "gitlore: the commit was aborted because a compose pass would change these indexes:
$pending
Run gitlore-compose, then retry the commit." \
    "gitlore: the commit was aborted because a compose pass would change these indexes:
$pending
Run $(printf %q "$bin") in this repository, then retry the commit."
}
