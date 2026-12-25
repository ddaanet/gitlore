#!/usr/bin/env bash
# Moving a built memory store with mounted tiers to another root. The store's
# absolute path is in tracked content: memory/.gitmodules holds each tier's url,
# in every memory commit since the first mount. So a copy replays those commits
# with its own urls, and every ref and reflog naming one takes its new sha.

# Prepare the store at $TMP_REPO, memory remote at $MEMORY_REMOTE, for
# copy_store_template. Leaves beside it, under its own path plus a suffix:
#   .stream    the memory commits past the one the parent records, all of
#              which carry a .gitmodules, for a fast-import that prints each
#              replayed sha on stdout
#   .commits   the shas they have here, in the same order
#   .carriers  the files holding, as text, one of those shas or a fixture path
# and drops the originals of those commits from both object stores, so that a
# copy cannot reach the paths in them.
seal_store_template() {
  local commit parent object dir n=0
  parent="$(git rev-parse :memory)" || return 1
  git -C memory rev-list --reverse "$parent..live" > "$TMP_REPO.commits" || return 1
  while IFS= read -r commit; do
    n=$((n + 1))
    printf 'commit refs/heads/live\nmark :%s\n' "$n"
    git -C memory log -1 --date=raw \
      --format='author %an <%ae> %ad%ncommitter %cn <%ce> %cd%ndata <<END%n%BEND' "$commit" || return 1
    printf 'from %s\n' "$parent"
    parent=":$n"
    printf 'deleteall\n'
    git -C memory ls-tree "$commit" | grep -v '	\.gitmodules$' \
      | sed 's/^\([0-9]*\) [a-z]* \([0-9a-f]*\)	/M \1 \2 /'
    printf 'M 100644 inline .gitmodules\ndata <<END\n'
    git -C memory show "$commit:.gitmodules" || return 1
    printf 'END\nget-mark :%s\n' "$n"
  done < "$TMP_REPO.commits" > "$TMP_REPO.stream"

  (cd "$TMP_REPO" && grep -rlF -e "$(_gitlore_fixture_cache_dir)" -e "$TMP_REPO" \
    -f "$TMP_REPO.commits" .) > "$TMP_REPO.carriers" || return 1

  while IFS= read -r commit; do
    git -C memory rev-parse "$commit" "$commit^{tree}" "$commit:.gitmodules" || return 1
  done < "$TMP_REPO.commits" | sort -u > "$TMP_REPO.dropped" || return 1
  while IFS= read -r object; do
    for dir in "$(git -C memory rev-parse --absolute-git-dir)" "$MEMORY_REMOTE"; do
      rm "$dir/objects/${object:0:2}/${object:2}" || return 1
    done
  done < "$TMP_REPO.dropped"
}

# Copy the sealed template $1 into the working directory, as if built there.
copy_store_template() {
  local template="$1" root from to stream shas store carriers=() file
  root="$(pwd -P)"
  # The memory clone's reflog names the template the store was itself copied
  # from.
  from="$template"$'\n'"${template%/*}/parent-with-memory"
  to="$root"$'\n'"$root"
  cp -a "$template/." . || return 1

  stream="$(replace_literals "$from" "$to" - "$template.stream")" || return 1
  for store in memory .memory-remote.git; do
    shas="$(printf '%s\n' "$stream" | git -C "$store" fast-import --quiet --force)" || return 1
  done

  # After the imports, which move `live` and its reflog themselves.
  while IFS= read -r file; do
    carriers+=("$template/${file#./}")
  done < "$template.carriers"
  replace_literals "$from"$'\n'"$(<"$template.commits")" "$to"$'\n'"$shas" "$root" "${carriers[@]}" || return 1

  git -C memory add .gitmodules || return 1
  # Copied files have new inodes, which a plumbing diff reads as changes until
  # the index is refreshed; status refreshes it in every store it descends to.
  git status --porcelain >/dev/null
}

# Rewrite each literal of $1 as the one on the same line of $2, in the files
# from $4 on: to stdout when $3 is `-`, else each to its own path relative to
# the template ($1's first line) under directory $3. One process, because a
# store has some twenty carriers; ENVIRON, because awk expands escapes in -v.
replace_literals() {
  local from="$1" to="$2" dest="$3"
  shift 3
  FROM="$from" TO="$to" DEST="$dest" awk '
    BEGIN {
      n = split(ENVIRON["FROM"], from, "\n")
      split(ENVIRON["TO"], to, "\n")
      dest = ENVIRON["DEST"]
    }
    FNR == 1 && dest != "-" {
      if (out != "") close(out)
      out = dest substr(FILENAME, length(from[1]) + 1)
    }
    {
      line = $0
      for (i = 1; i <= n; i++) {
        done = ""
        while (at = index(line, from[i])) {
          done = done substr(line, 1, at - 1) to[i]
          line = substr(line, at + length(from[i]))
        }
        line = done line
      }
      if (dest == "-") print line
      else print line > out
    }' "$@"
}
