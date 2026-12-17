#!/usr/bin/env bash
# check_url: refuse a url add-tier.sh would hand to git. Part of
# scripts/add-tier.sh, which sources this, defines die and refuses a url
# holding a secret before calling it; source that, not this file.

# Refuse any url that is not a plain transport or a local path.
#
# Not a shell-injection guard — the url is a quoted argument after `--`, never
# interpolated. It bounds which git TRANSPORT the url can select. Git's own
# `protocol.ext.allow` already defaults to `never` (2.47.3: `fatal: transport
# 'ext' not allowed`), so `ext::sh -c …` is dead out of the box; this makes that
# independent of the user's git config, and closes the same class for any other
# `helper::address` transport.
#
# It matters because the mount clones the url from the agent's command sandbox,
# whose network reaches only the hosts it allows. The url's host is added to
# allowed_domains for this one call (D71). A helper transport would run a command
# that reaches past that allowlist, so it is refused whatever the sandbox permits.
check_url() {
  local url="$1" head rest
  case "$url" in
    "")   die "empty url." ;;
    -*)   die "url '$url' starts with '-'; git would read it as an option." ;;
    /*|./*|../*) return 0 ;;                     # local path
  esac
  case "$url" in
    *:*) head="${url%%:*}"; rest="${url#*:}" ;;
    *)   die "url '$url' is neither a path nor a remote; use https://, ssh://, git@host:path, or an absolute path." ;;
  esac
  case "$rest" in
    //*)
      head=$(printf '%s' "$head" | tr '[:upper:]' '[:lower:]')
      case "$head" in
        http|https|ssh|git|file) return 0 ;;
        *) die "url scheme '$head' is not allowed; use https, ssh, git, or file." ;;
      esac ;;
    :*)
      # `helper::address` — git's remote-helper form, of which `ext::` runs a
      # shell command. Never needed to reach a tier remote.
      die "url '$url' selects the git transport helper '$head'; that form is not allowed." ;;
    *)
      # scp-like [user@]host:path — a host has no slash and no whitespace.
      case "$head" in
        ""|*[/[:space:]]*) die "url '$url' is not a usable remote." ;;
        *) return 0 ;;
      esac ;;
  esac
}

# Print the url `git -C <top> submodule add -- <url>` clones, for a url starting
# with ./ or ../; any other url is printed unchanged. The mount clones the tier
# itself before `submodule add` adopts it, so it must clone from where git would.
# Mirrors git 2.47's resolve_relative_url (builtin/submodule--helper.c) and
# relative_url (remote.c): the base is remote.<default>.url, the default remote
# being the current branch's `branch.<b>.remote`, else origin (detached HEAD
# included); with no such url the base is <top>'s physical path. Each leading
# ../ strips the base's last /-component, or its last :-component (the result
# then joins with ':'), and ./ is skipped. A relative base resolves relative to
# <top>, the directory the clone runs in. Returns 1 with git's wording on stderr
# where git refuses the url.
gitlore_submodule_add_url() {
  local top="$1" url="$2" remote=origin ref branch_remote base
  local is_relative=0 colonsep=0 sep=/ out
  case "$url" in
    ./*|../*) ;;
    *) printf '%s\n' "$url"; return 0 ;;
  esac
  if ref=$(git -C "$top" symbolic-ref -q HEAD); then
    case "$ref" in
      refs/heads/*)
        if branch_remote=$(git -C "$top" config --get "branch.${ref#refs/heads/}.remote"); then
          remote="$branch_remote"
        fi ;;
    esac
  fi
  if ! base=$(git -C "$top" config --get "remote.$remote.url"); then
    base=$(cd "$top" && pwd -P) || return 1
  fi
  base="${base%/}"
  # Local and not absolute — no ':' before the first '/' — is a relative base.
  case "$base" in
    /*) ;;
    *:*) case "${base%%:*}" in */*) is_relative=1 ;; esac ;;
    *) is_relative=1 ;;
  esac
  if [ "$is_relative" = 1 ]; then
    case "$base" in ./*|../*) ;; *) base="./$base" ;; esac
  fi
  while :; do
    case "$url" in
      ../*)
        url="${url#../}"
        case "$base" in
          */*) base="${base%/*}" ;;
          *:*) base="${base%:*}"; colonsep=1 ;;
          *)
            if [ "$is_relative" = 1 ] || [ "$base" = . ]; then
              printf "cannot strip one component off url '%s'\n" "$base" >&2
              return 1
            fi
            base=. ;;
        esac ;;
      ./*) url="${url#./}" ;;
      *) break ;;
    esac
  done
  [ "$colonsep" = 0 ] || sep=:
  out="$base$sep$url"
  case "$url" in */) out="${out%/}" ;; esac
  printf '%s\n' "${out#./}"
}
