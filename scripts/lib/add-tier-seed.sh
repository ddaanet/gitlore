#!/usr/bin/env bash
# gitlore_add_tier_seed_remote: the create branch of scripts/add-tier.sh — seed
# the tier repo and push it to its remote. Part of scripts/add-tier.sh, which
# sources this and defines die and check_url and sources util.sh (for
# gitlore_url_for_display); source that, not this file. It
# reads the script's globals name and description, reads and sets url, and sets
# seed and created_visibility plus the scratch globals owner, full_name,
# desc_quoted, push_err and shown_url.

# shellcheck disable=SC2154,SC2034  # globals owned by add-tier.sh, the caller
gitlore_add_tier_seed_remote() {
  # A url supplied for create is pushed to before anything is mounted, so it is
  # checked here as well as at scripts/add-tier.sh's mount.
  if [ -n "$url" ]; then check_url "$url"; fi
  if [ -z "$url" ]; then
    command -v gh >/dev/null 2>&1 || \
      die "create without a 'url=' needs the gh CLI to make the remote. Install gh, or create the repo yourself and re-run with url=."
    gh auth status >/dev/null 2>&1 || \
      die "create without a 'url=' needs gh to be authenticated (gh auth login), or create the repo yourself and re-run with url=."
    owner=$(gh api user -q .login) || die "could not determine the gh account to create the tier remote under."
    full_name="${owner}/${name}-memory"
    gh repo create "$full_name" --private || die "gh repo create $full_name failed."
    url=$(gh repo view "$full_name" --json sshUrl -q .sshUrl) || url=""
    [ -n "$url" ] || die "created $full_name but could not resolve its URL."
    created_visibility="private"
  fi

  seed=$(mktemp -d "${TMPDIR:-/tmp}/gitlore-tier-seed.XXXXXX")
  # `-b main`: the tier remote's default branch MUST stay `main` with `live`
  # alongside. A `live` default gets checked out AS A BRANCH by the mount, and
  # the ff-only `fetch origin live:live` then refuses to update a checked-out
  # branch — propagation-in would die at the first hop.
  git init -q -b main "$seed"
  # jq quotes the description into a JSON string, which is a valid YAML double-
  # quoted scalar. Interpolating it raw truncates the frontmatter at the first
  # `"` the agent supplied — `Facts about the "core" team` reads back as garbage
  # — and a trailing backslash would eat the closing quote outright. Same
  # treatment gitlore_set_frontmatter_description already gives an edit.
  desc_quoted=$(jq -Rn --arg d "$description" '$d')
  {
    printf -- '---\ndescription: %s\n---\n\n' "$desc_quoted"
    printf '# %s tier index\n\n' "$name"
    printf 'One line per fact, same format as a project index. Facts here travel\n'
    printf 'to every repo that mounts this tier.\n'
  } > "$seed/MEMORY.md"
  git -C "$seed" add MEMORY.md
  git -C "$seed" commit -q -m "Seed $name tier index"
  git -C "$seed" branch live
  git -C "$seed" remote add origin "$url"
  # Messages show the url as scripts/add-tier.sh's do: credential cut, in git's
  # words too.
  shown_url=$(gitlore_url_for_display "$url")
  # main first so the remote's default branch settles on it, live second.
  if ! push_err=$(git -C "$seed" push -q -u origin main 2>&1); then
    push_err=$(gitlore_cut_url_credential "$push_err" "$url")
    die "could not push the seeded tier to $shown_url. git said: $push_err"
  fi
  if ! push_err=$(git -C "$seed" push -q origin live 2>&1); then
    push_err=$(gitlore_cut_url_credential "$push_err" "$url")
    die "pushed main but not live to $shown_url. git said: $push_err"
  fi
  rm -rf "$seed"
  seed=""
}
