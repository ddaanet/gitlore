#!/usr/bin/env bash
# Vibe foreign post_tool hook, wired by scripts/vibe/install.sh with
# match = "re:^(read_file|edit|write_file|bash)$": the plugin-upgrade notice,
# the D21 port (D95).
#
# CC freezes CLAUDE_PLUGIN_ROOT at process start and compares it against
# installed_plugins.json on every batch. Vibe exposes neither: the install is
# one fixed directory a re-clone replaces in place, and Vibe has no
# session-start hook to record what the session started on. So the record is
# written at this hook's FIRST watched call, into a session-keyed marker in
# the memory gitdir: the first call only records (a version change that lands
# before the session's first watched call reads as its start, which is why the
# notice is not owed for it); a later call whose on-disk version differs from
# the marker reports once and rewrites the marker — a second re-clone inside
# the same session notices again. The version read is the install the hook
# command was baked from, and the re-clone replaces this very script on disk:
# the split-version state D21 describes is what makes the comparison live.
#
# The report rides post_tool's additional_context, the one channel Vibe
# delivers a hook's text on (probed 2026-11-26: systemMessage is dropped on
# both tool points, and a pre_tool hook's additional_context is dropped —
# the model reads the context appended to the tool result, which is where
# the notice has to live to be read at all).
#
# D21's rule holds: report and never repair. No hook can re-fire Vibe's
# session load, so the remedy is only the restart: exit and relaunch with
# `vibe -c`.
set -euo pipefail

# The install the hook command baked; --user and project wiring both resolve
# here, and GITLORE_VIBE_SNAPSHOT_TAG keeps tests off real git metadata.
HOOK_ROOT=$(cd "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)

# shellcheck disable=SC1091
source "$HOOK_ROOT/scripts/lib/util.sh"

payload=$(cat)

# The session cwd rides on stdin and the process is spawned there; same gate
# as the store line: the install's gitlore.hooksDir pin is the wired mark, so
# user-wide wiring stays silent in repos that never ran the install.
cwd=$(jq -r '.cwd // empty' <<<"$payload")
if [ -n "$cwd" ] && [ -d "$cwd" ]; then
  cd "$cwd"
fi
gitlore_cd_launch_repo || exit 0
git config --local --get gitlore.hooksDir >/dev/null || exit 0
gitlore_has_submodule || exit 0
mempath=$(gitlore_memory_path) || exit 0

session=$(jq -r '.session_id // ""' <<<"$payload") || exit 0

if [ -n "${GITLORE_VIBE_SNAPSHOT_TAG:-}" ]; then
  version=$GITLORE_VIBE_SNAPSHOT_TAG
else
  version=$(git -C "$HOOK_ROOT" describe --tags --exact-match 2>/dev/null \
    || git -C "$HOOK_ROOT" rev-parse --short HEAD 2>/dev/null) || exit 0
fi
[ -n "$version" ] || exit 0

safe=$(printf '%s' "${session:-nosession}" | LC_ALL=C sed 's/[^A-Za-z0-9-]/_/g')
marker=$(git -C "$mempath" rev-parse --git-path "gitlore-vibe-snapshot-$safe") || exit 0

# Session-keyed markers whose session ended linger; the gitdir sweep keeps it
# bounded, the same grace CC's nudge-reset grants. Best-effort, as there: a
# refused unlink must not abort the hook.
marker_dir=$(dirname -- "$marker")
find "$marker_dir" -maxdepth 1 -name 'gitlore-vibe-snapshot-*' -type f -mtime +7 -delete >/dev/null 2>&1 || true

recorded=""
if [ -f "$marker" ]; then
  recorded=$(cat -- "$marker") || exit 0
fi

if [ "$recorded" = "$version" ]; then
  exit 0
fi

# Record the version best-effort, then notice iff an older record stood:
# the marker's rewrite is the once-per-episode promise, so the notice must
# not hang off the write — a rerun that cannot rewrite the marker finds the
# old record standing and notices again, repeated rather than withheld (the
# withholding side of D21's asymmetry). With no older record there is no
# previous name to notice about; the write attempt stands as the baseline.
tmp="$marker.tmp.$$"
if ! { printf '%s\n' "$version" > "$tmp" && mv -f -- "$tmp" "$marker"; }; then
  rm -f -- "$tmp" 2>/dev/null || true
fi
if [ -n "$recorded" ]; then
  old=$recorded
  jq -n --arg v "$version" --arg o "$old" \
    '{hook_specific_output: {additional_context:
      ("gitlore: this session started on Vibe plugin snapshot " + $o + ", but " + $v + " is what is installed now. A mid-session upgrade does not take effect: the session keeps the skill bodies it loaded. Exit and relaunch with `vibe -c` — it resumes this session.")}}'
fi
exit 0
