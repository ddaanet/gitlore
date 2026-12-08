#!/usr/bin/env bash
# Create the memory submodule's GitHub remote and rewire .gitmodules.
# Idempotent: no-op when remote.origin.url is already a real URL.
# Args: $1 = mempath (relative to repo root)
#       $2 = mode: auto (default) | url | local
#       $3 = remote URL (required for url mode)
set -euo pipefail
unset CDPATH   # else `cd` may echo its target into the $(cd … && pwd) capture below

mempath="$1"

PLUGIN_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
# shellcheck disable=SC1091
source "$PLUGIN_ROOT/scripts/lib/util.sh"

mode="${2:-auto}"
url_arg="${3:-}"

record_gitmodules_url() {
  # Args: $1 = origin's url. Writes its tracked https form, credentials cut,
  # into .gitmodules and stages it; the one writer for both wiring a remote and
  # repairing a stale placeholder. A hand-added origin can carry a token, and
  # .gitmodules is tracked.
  git config --file .gitmodules "submodule.${GITLORE_SUBMODULE_NAME}.url" \
    "$(gitlore_url_without_userinfo "$(gitlore_github_https_url "$1")" login)"
  git add .gitmodules
}

repair_placeholder_gitmodules() {
  # A real origin whose .gitmodules url is still the placeholder (a hand
  # `git remote add` inside memory) leaves a fresh clone unable to initialize
  # memory. origin keeps its url untouched, so no `submodule sync`, which would
  # copy the https form over it.
  local recorded
  recorded=$(git config --file .gitmodules --get "submodule.${GITLORE_SUBMODULE_NAME}.url" || true)
  gitlore_is_placeholder_url "$recorded" || return 0
  record_gitmodules_url "$(git -C "$mempath" config --get remote.origin.url)"
}

wire_and_push() {
  # Args: $1 = remote URL. Wires origin, rewrites .gitmodules URL, pushes live.
  # origin keeps $1 as given, so pushes use the transport the person chose; the
  # tracked .gitmodules records its https form, which a clone fetches with no
  # GitHub SSH key. The .gitmodules url is written and staged before the push:
  # it is settled once origin is wired, so a refused first push leaves
  # /gitlore:push as the whole remaining step, with no placeholder left behind.
  # The refusal returns 0: install runs under `set -e` and still has the
  # settings, launcher, wrappers, hook wiring and staging to do after this
  # script, and /gitlore:push publishes memory but installs none of them.
  local remote_url="$1"
  # `remote add` fails outright on an existing origin, which is exactly the
  # placeholder case reaching here — set-url is what repoints it.
  if git -C "$mempath" remote get-url origin >/dev/null 2>&1; then
    git -C "$mempath" remote set-url origin "$remote_url"
    # An origin `submodule sync` made holds a url and no fetch refspec, and
    # set-url adds none; without it the push writes no refs/remotes/origin/live,
    # which the pre-push pin check reads.
    if ! git -C "$mempath" config --get remote.origin.fetch >/dev/null; then
      git -C "$mempath" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
    fi
  else
    git -C "$mempath" remote add origin "$remote_url"
  fi
  record_gitmodules_url "$remote_url"
  if ! gitlore_git -C "$mempath" push -u origin live; then
    echo "gitlore: wired the remote but could not push memory's live branch; the install goes on. Run /gitlore:push to publish it." >&2
    return 0
  fi
}

local_only_notice() {
  echo "gitlore: installed local-only — memory is versioned in-repo with no remote." >&2
}

# Idempotency: a real (non-placeholder) origin already wired → nothing to wire,
# only a placeholder .gitmodules url to repair. A placeholder origin is a
# local-only install a `git submodule sync` has copied out of `.gitmodules`; it
# names no repository, so the slot is still ours.
if ! gitlore_store_has_no_remote "$mempath"; then
  repair_placeholder_gitmodules
  exit 0
fi

case "$mode" in
  url)
    [ -n "$url_arg" ] || { echo "gitlore: url mode requires a remote URL." >&2; exit 1; }
    wire_and_push "$url_arg"
    # Auto mode creates the remote with the parent's visibility, so only a url
    # the person supplied can put a private memory under a public parent.
    gitlore_warn_private_under_public "memory remote" "$url_arg"
    ;;

  local)
    local_only_notice
    ;;

  auto)
    # Matches the parent: no parent origin, no memory remote. Otherwise
    # opportunistic gh: only when present AND authenticated.
    if [ -z "$(git config --get remote.origin.url || true)" ]; then
      local_only_notice
    elif command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
      owner=$(gh api user -q .login)
      repo_name=$(gitlore_memory_remote_name)
      visibility=$(gitlore_parent_visibility)
      full_name="${owner}/${repo_name}"
      # Create, resolve, wire, push as four steps — do NOT collapse this into
      # `gh repo create --source=. --push`. That form rejects the memory
      # submodule outright ("current directory is not a git repository", gh
      # 2.88.1): its working tree has a `.git` *file*, not a directory, and gh's
      # source discovery does not follow the gitdir pointer even though
      # `git rev-parse --is-inside-work-tree` says true from the same directory.
      # Resolving the URL via `gh repo view` also respects the user's
      # gh-configured protocol, which `--push` would decide for them.
      if ! gh repo create "$full_name" --"$visibility"; then
        echo "gitlore: gh repo create failed. Re-run install with a remote URL." >&2
        exit 1
      fi
      remote_url=$(gh repo view "$full_name" --json sshUrl -q .sshUrl || true)
      if [ -z "$remote_url" ]; then
        echo "gitlore: created remote $full_name but could not resolve its URL. Re-run install with a remote URL." >&2
        exit 1
      fi
      wire_and_push "$remote_url"
    else
      # No usable gh → local-only (the agent offers the copy-paste URL path
      # interactively in install.md before reaching this non-interactive script).
      local_only_notice
    fi
    ;;

  *)
    echo "gitlore: unknown remote mode '$mode'." >&2
    exit 1
    ;;
esac

exit 0
