#!/usr/bin/env bash
# gitlore_add_tier_read_intent: the intent of scripts/add-tier.sh — parse the
# key=value lines on stdin into the globals mode, name, url and description,
# and refuse an intent that cannot be mounted before anything is written. Part
# of scripts/add-tier.sh, which sources this and defines die and no_intent;
# source that, not this file. It reads the script's global mempath and sets
# scratch globals of its own.

# shellcheck disable=SC2154,SC2034  # globals owned by add-tier.sh, the caller
gitlore_add_tier_read_intent() {
  # ---------------------------------------------------------------- parse intent
  # `key=value`, value is the REST OF THE LINE verbatim — a description carries
  # spaces by construction and a url may. Only the line's outer whitespace is
  # trimmed. Unknown keys are an error, not a silent drop: a typo'd `descripton=`
  # would otherwise seed a tier with no routing guidance at all.
  mode="" name="" url="" description=""
  lineno=0 seen=0
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [ -n "$line" ] || continue
    case "$line" in \#*) continue ;; esac
    seen=1
    case "$line" in
      *=*) key="${line%%=*}"; value="${line#*=}" ;;
      *)   die "intent line $lineno is not key=value: $line" ;;
    esac
    key="${key%"${key##*[![:space:]]}"}"
    value="${value#"${value%%[![:space:]]*}"}"
    case "$key" in
      mode)        mode="$value" ;;
      name)        name="$value" ;;
      url)         url="$value" ;;
      description) description="$value" ;;
      *)           die "unknown intent key '$key' on line $lineno." ;;
    esac
  done
  [ "$seen" = 1 ] || no_intent

  # ------------------------------------------------------------------ validation
  case "$mode" in
    mount|create) ;;
    "") die "intent has no 'mode='; write mode=mount or mode=create." ;;
    *)  die "unknown mode '$mode'; write mode=mount or mode=create." ;;
  esac

  [ -n "$name" ] || die "intent has no 'name=' (the directory the tier mounts at, under $mempath/)."
  case "$name" in
    */*)  die "tier name '$name' contains a slash; a tier mounts directly under $mempath/." ;;
    .*)   die "tier name '$name' starts with a dot." ;;
  esac
  # A name with whitespace would mount fine but could never be LISTED: the
  # activation manifest is line-oriented and trims its entries. Refuse up front
  # rather than produce a tier that composition can never activate.
  case "$name" in
    *[[:space:]]*) die "tier name '$name' contains whitespace; the activation manifest could never list it." ;;
  esac

  [ ! -e "$mempath/$name" ] || die "$mempath/$name already exists."
  # A tier mounted here before and removed leaves its git directory under the
  # memory store's, where `submodule absorbgitdirs` would move the new clone's and
  # cannot. Refused before any write: neither the remote nor root is touched.
  stale_gitdir=$(git -C "$mempath" rev-parse --path-format=absolute --git-path "modules/$name") || \
    die "could not locate the memory store's git directory."
  [ ! -e "$stale_gitdir" ] || \
    die "a tier named '$name' was mounted here before, and its git directory survives at $stale_gitdir, so nothing was mounted. Delete that directory if its unpushed commits are not needed, or mount the tier under another name, then add it again."
  while IFS= read -r existing; do
    if [ "$existing" = "$name" ]; then die "'$name' is already a mounted tier."; fi
  done < <(gitlore_tier_paths "$mempath")

  # A url holding a secret is refused before any git call takes it, in both
  # modes, and before check_url, so no message shows it as given: git prints a
  # url as given, in its errors, in .gitmodules and in the tier's config, so a
  # token handed over here would reach all of them. A url derived from gh below
  # never carries one.
  if [ -n "$url" ] && gitlore_url_has_credential "$url"; then
    undone="nothing was mounted"
    [ "$mode" != create ] || undone="no tier was created and $undone"
    die "$(gitlore_credential_url_refusal "$url" "$undone")"
  fi
  if [ "$mode" = "mount" ]; then
    [ -n "$url" ] || die "mount needs a 'url=' for the existing tier remote."
    check_url "$url"
  else
    [ -n "$description" ] || \
      die "create needs a 'description=' — it becomes the tier's routing guidance, which is how every consumer learns what belongs in it."
  fi
}
