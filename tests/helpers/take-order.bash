#!/usr/bin/env bash
# Fixtures for the take-order suites: a published memory store with mounted
# tiers, and the upstream and local moves a /gitlore:merge run has to meet.
# Needs helpers/setup, fixtures, tier-fixtures, merge-memory and stub-synth.

# shellcheck source=tests/helpers/template-store.bash
source "${BATS_TEST_DIRNAME}/helpers/template-store.bash"

# A memory store published on MEMORY_REMOTE with one tier per argument, each
# carrying one fact, composed into root and committed — the state every take
# starts from. Each tier is detached at its local `live`, which equals its
# remote's `live`, and the memory store's `live` equals HEAD. The parent's
# gitlink stays at memory's first commit.
# Built once per tier list and `bats` run (template-store.bash), then copied.
# Args: tier names (default "ddaanet").
take_base_store() {
  [ "$#" -gt 0 ] || set -- ddaanet
  cd "$TMP_REPO" || return 1
  # The copy knows one spelling of the root and the memory remote directly under
  # it. A root reached through a symlink (macOS's /var under BATS_TEST_TMPDIR)
  # leaves both spellings in a store, and another remote path is not in the
  # template at all.
  if [ "$MEMORY_REMOTE" != "$(pwd -P)/.memory-remote.git" ]; then
    build_take_base_store "$@"
    return
  fi
  local template
  # `+` keeps the names apart in the key; no fixture tier has one in its name.
  template="$(_gitlore_ensure_template "take-base-store$(printf '+%s' "$@")" \
    build_take_base_template "$@")" || return 1
  copy_store_template "$template"
}

# The template of take_base_store, at $1. Args: $2… = tier names. Leaves the
# caller inside the template: _gitlore_ensure_template's own caller runs it in a
# command substitution.
build_take_base_template() {
  local template="$1" store live TMP_REPO MEMORY_REMOTE
  shift
  rm -rf "$template"
  mkdir -p "$template" || return 1
  TMP_REPO="$(cd "$template" && pwd -P)" || return 1
  MEMORY_REMOTE="$TMP_REPO/.memory-remote.git"
  build_take_base_store "$@" || return 1
  # The fixture helpers rely on errexit, which is off here: without this, a
  # step that failed inside one would be copied into every test of the run.
  for store in memory "${@/#/memory/}"; do
    live="$(git -C "$store" rev-parse live)" || return 1
    if [ -n "$(git -C "$store" status --porcelain)" ] \
      || [ "$(git -C "$store" rev-parse HEAD)" != "$live" ] \
      || [ "$(git -C "$store" ls-remote origin refs/heads/live | cut -f1)" != "$live" ]; then
      echo "build_take_base_template: $store is not clean and published at live" >&2
      return 1
    fi
  done
  seal_store_template
}

# The build itself, in $TMP_REPO and on $MEMORY_REMOTE. Args: tier names.
build_take_base_store() {
  local tier
  wire_memory_remote || return 1
  for tier in "$@"; do
    mount_tier_at_live "$tier" || return 1
  done
  set_tier_manifest "$@" || return 1
  for tier in "$@"; do
    seed_tier_bullet "$tier" shared.md "a portable fact" || return 1
    git -C "memory/$tier" add -A || return 1
    git -C "memory/$tier" commit -qm "seed $tier" || return 1
    git -C "memory/$tier" push -q . HEAD:refs/heads/live || return 1
    git -C "memory/$tier" push -q origin live || return 1
  done
  # The pin guard compares each tier with the gitlink the index records.
  git -C memory add -- "$@" || return 1
  gitlore_compose memory || return 1
  commit_memory_state || return 1
  git -C memory push -q . HEAD:refs/heads/live || return 1
  git -C memory push -q origin live
}

# Publish a memory commit that records tier $1 at commit $2 and carries root
# line $3 when given, on top of the memory remote's `live`. The sha goes to
# stdout.
memory_remote_records() {
  local tier="$1" sha="$2" line="${3-}" work out
  work="$(mktemp -d "$TMP_REPO/mwork.XXXXXX")"
  scratch_clone "$MEMORY_REMOTE" "$work" live || return 1
  git -C "$work" update-index --cacheinfo "160000,$sha,$tier" || return 1
  [ -z "$line" ] || printf '%s\n' "$line" >> "$work/MEMORY.md"
  git -C "$work" add MEMORY.md || return 1
  git -C "$work" commit -qm "other checkout records $tier" || return 1
  git -C "$work" push -q origin live || return 1
  out=$(git -C "$work" rev-parse HEAD)
  rm -rf "$work"
  printf '%s\n' "$out"
}

# Commit a fact in tier $1 (file $2), then record it locally: the carrier's line
# in root, the new gitlink, one memory commit with `live` following. Unpublished.
local_tier_commit_recorded() {
  local tier="$1" file="$2"
  seed_tier_bullet "$tier" "$file" "committed here"
  git -C "memory/$tier" add -A
  git -C "memory/$tier" commit -qm "local tier fact $file"
  git -C "memory/$tier" push -q . HEAD:refs/heads/live
  seed_root_bullet "$tier/$file" "committed here"
  git -C memory add -A
  git -C memory commit -qm "record $tier fact $file"
  git -C memory push -q . HEAD:refs/heads/live
}

# The upstream half of a pin move: tier $1 gains a commit on its remote and the
# memory remote records it. Echoes the tier commit's sha.
upstream_moves_pin() {
  local tier="$1" file="$2" sha
  sha=$(push_tier_fact "$tier" "- [${file%.md}](${file}) — from upstream")
  memory_remote_records "$tier" "$sha" "- [${file%.md}]($tier/${file}) — from upstream" >/dev/null
  printf '%s\n' "$sha"
}

# Publish to tier $1's remote a commit whose carrier line welds two bullets and
# whose tree holds the file the second names, which is what the arrival repair
# splits on. Echoes the commit's sha.
push_tier_weld() {
  local tier="$1" work out
  work="$(mktemp -d "$TMP_REPO/twork.XXXXXX")"
  scratch_clone "$TMP_REPO/.bare-$tier.git" "$work" live || return 1
  printf -- '- [A](welded_a.md) — a- [B](welded_b.md) — b\n' >> "$work/MEMORY.md"
  printf 'body\n' > "$work/welded_b.md"
  scratch_publish "$work" "welded arrival" live || return 1
  out=$(git -C "$work" rev-parse HEAD)
  rm -rf "$work"
  printf '%s\n' "$out"
}

# A commit on top of tier $1's remote `live`, built in a scratch clone and never
# pushed, so no repository but the scratch clone holds it. Echoes its sha.
unpublished_tier_commit() {
  local tier="$1" work out
  work="$(mktemp -d "$TMP_REPO/twork.XXXXXX")"
  scratch_clone "$TMP_REPO/.bare-$tier.git" "$work" live || return 1
  printf -- '- [lost](lost.md) — held by one checkout only\n' >> "$work/MEMORY.md"
  scratch_publish "$work" "never pushed" || return 1
  out=$(git -C "$work" rev-parse HEAD)
  rm -rf "$work"
  printf '%s\n' "$out"
}

# A commit on tier $1's remote branch `side`, which `live` does not contain,
# fetched into the mounted tier as well. Echoes its sha.
side_branch_tier_commit() {
  local tier="$1" work out
  work="$(mktemp -d "$TMP_REPO/twork.XXXXXX")"
  scratch_clone "$TMP_REPO/.bare-$tier.git" "$work" live || return 1
  git -C "$work" checkout -q -b side || return 1
  printf -- '- [side](side.md) — on a branch live never took\n' >> "$work/MEMORY.md"
  scratch_publish "$work" "side branch fact" side || return 1
  out=$(git -C "$work" rev-parse HEAD)
  rm -rf "$work"
  git -C "memory/$tier" fetch -q origin side
  printf '%s\n' "$out"
}

# Run the take; while it yields a prepared merge, record, once the take has
# exited with its state file written, which store the file belongs to, what the
# store's index holds unmerged and what the file lists as conflicted, land the
# merge with the stub merger, and take again.
# Leaves, one line per yield in TAKE_YIELDS: "<store> unmerged=<paths>
# conflicted=<paths>", each <paths> the comma-joined list ("" when none), and in
# TAKE_STATUS the status of the last take. A yield of memory also records
# " gitlink=<sha>:<tier HEAD sha>" for the first tier among the arguments: the
# commit memory's index holds for it at stage 0 (empty while it is unmerged), and
# the commit the tier sits at.
# Args: the tier stores (memory/<tier>) whose state file to look for besides
# memory's own.
# shellcheck disable=SC2034  # TAKE_YIELDS and TAKE_STATUS are read by the callers
drive_take_to_rest() {
  local store n=0 rc found paths conflicted line
  TAKE_YIELDS=()
  while [ "$n" -lt 6 ]; do
    n=$((n + 1))
    rc=0
    bash "$CMD" >"$BATS_TEST_TMPDIR/take.$n.out" 2>"$BATS_TEST_TMPDIR/take.$n.err" || rc=$?
    TAKE_STATUS=$rc
    [ "$rc" -ne 0 ] || return 0
    found=""
    for store in memory "$@"; do
      [ -f "$(gitlore_merge_state_file "$store")" ] || continue
      found="$store"
      paths=$(git -C "$store" diff --name-only --diff-filter=U | paste -sd, -)
      conflicted=$(jq -r '.conflicted_files[]?' "$(gitlore_merge_state_file "$store")" | paste -sd, -)
      line="$store unmerged=$paths conflicted=$conflicted"
      if [ "$store" = memory ] && [ "$#" -gt 0 ]; then
        line="$line gitlink=$(git -C memory ls-files -s -- "${1#memory/}" | awk '$3 == 0 { print $2 }'):$(git -C "$1" rev-parse HEAD)"
      fi
      TAKE_YIELDS+=("$line")
      break
    done
    [ -n "$found" ] || return 0
    run_stub_synth "$found" >>"$BATS_TEST_TMPDIR/take.$n.out" 2>>"$BATS_TEST_TMPDIR/take.$n.err" || return 1
  done
}

# Fork memory's HEAD from its local `live`: `live` takes the memory remote's
# `live` (which a fixture has already made record something), and HEAD gains a
# root-only commit that `live` lacks, so neither contains the other.
fork_root_from_live() {
  git -C memory fetch -q --no-recurse-submodules origin live
  git -C memory push -q . origin/live:refs/heads/live
  printf 'local only\n' > memory/local-only.md
  git -C memory add local-only.md
  git -C memory commit -qm "a root-only fact on HEAD"
}

# Every yield of memory's own merge in TAKE_YIELDS (drive_take_to_rest given the
# tier) holds tier HEAD $1 both in memory's index and in the tier: the tier was
# taken before the merge was prepared. At least one such yield must exist.
assert_root_yields_at_tier_head() {
  local want="$1" y n=0
  for y in "${TAKE_YIELDS[@]}"; do
    [[ "$y" == "memory "* ]] || continue
    n=$((n + 1))
    [[ "$y" == *"gitlink=$want:$want" ]] || { printf 'yield: %s\nwant the index gitlink and the tier HEAD both %s\n' "$y" "$want" >&2; return 1; }
  done
  [ "$n" -ge 1 ] || { printf 'memory never yielded a merge: %s\n' "${TAKE_YIELDS[*]-}" >&2; return 1; }
}

# The fixture root moves to a path with a space; called first in a test.
spaced_repo() {
  reroot_repo "$BATS_TEST_TMPDIR/outer dir/proj dir"
}

fork_live_locally() {
  git -C memory branch -f live "$(git -C memory commit-tree "HEAD^{tree}" -p HEAD~1 -m elsewhere)"
  [ "$(git -C memory merge-base HEAD live)" != "$(git -C memory rev-parse live)" ]
}

dirty_root() {
  printf -- '---\nname: dirty\ndescription: ""\n---\n\nbody\n' > memory/dirty.md
  seed_root_bullet dirty.md "an uncommitted root fact"
}

# A git on PATH that logs the physical directory of every fetch, whatever its
# shape: global options before the subcommand are skipped (`-C` dirs compose as
# git composes them, `-c` and the other value-taking ones take their value), and
# the directory is the cwd when no `-C` is given. Fetches git starts itself
# (submodule recursion) resolve through git's exec-path and are not seen.
make_fetch_log_git() {
  local real
  real=$(command -v git)
  mkdir -p "$TMP_REPO/stub"
  cat > "$TMP_REPO/stub/git" <<STUB
#!/bin/sh
dir=. want=
for a in "\$@"; do
  if [ -n "\$want" ]; then
    if [ "\$want" = C ]; then
      case "\$a" in /*) dir=\$a ;; *) dir=\$dir/\$a ;; esac
    fi
    want=
    continue
  fi
  case "\$a" in
    -C) want=C ;;
    -c|--git-dir|--work-tree|--namespace|--super-prefix) want=value ;;
    -*) ;;
    *)
      if [ "\$a" = fetch ]; then
        (cd "\$dir" && pwd -P) >> "$TMP_REPO/fetch.log"
      fi
      break ;;
  esac
done
exec "$real" "\$@"
STUB
  chmod 755 "$TMP_REPO/stub/git"
  : > "$TMP_REPO/fetch.log"
}

# How many fetches the stub logged for tier $1 (the scripts fetch with
# `git -C memory/<tier>`; the logged directory is physical, matched as a suffix).
# For the memory store itself, `memory_fetches` in session_fetch_timeout.bats.
fetches_of() { grep -cE "(^|/)memory/$1\$" "$TMP_REPO/fetch.log" || true; }
