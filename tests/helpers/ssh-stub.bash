#!/usr/bin/env bash
# A `GIT_SSH_COMMAND` stub for the credential-relay suites. git hands ssh the
# `user:password@host` of an `ssh://` url as its destination, and OpenSSH
# repeats that destination in `dest: Permission denied (publickey).` No ssh
# host exists here, so the stub stands in: it refuses with that OpenSSH-shaped
# line, or runs the git command locally against the url's path. Bound: real
# ssh's wording is not observed, only the destination git passes it.

# Install the stub and export GIT_SSH_COMMAND, which the sandbox's own export
# would otherwise override. It refuses a call whose git command is named in
# SSH_STUB_REFUSE (space-separated, e.g. "git-receive-pack"), and every call
# past the first SSH_STUB_SERVE ones when that is set; any other call runs.
install_ssh_stub() {
  local stub="$BATS_TEST_TMPDIR/ssh-stub" calls="$BATS_TEST_TMPDIR/ssh-stub-calls"
  : > "$calls"
  {
    printf '#!/bin/sh\n'
    printf 'calls=%q\n' "$calls"
    cat <<'STUB'
# git first probes the variant with `-G destination`; refused, git treats the
# stub as a simple ssh. The probe is not a call to count.
[ "$1" = -G ] && exit 1
# git calls this as: [options] destination command.
for a; do dest=$cmd; cmd=$a; done
printf '%s\n' "$cmd" >> "$calls"
n=$(($(wc -l < "$calls")))
refuse=""
case " $SSH_STUB_REFUSE " in *" ${cmd%% *} "*) refuse=1 ;; esac
if [ -n "$SSH_STUB_SERVE" ] && [ "$n" -gt "$SSH_STUB_SERVE" ]; then refuse=1; fi
if [ -n "$refuse" ]; then
  echo "$dest: Permission denied (publickey)." >&2
  exit 255
fi
exec sh -c "$cmd"
STUB
  } > "$stub"
  chmod +x "$stub"
  export GIT_SSH_COMMAND="$stub"
  export SSH_STUB_REFUSE="" SSH_STUB_SERVE=""
}

# The ssh url of a local repository $1, with a password in its userinfo.
ssh_url() {
  printf 'ssh://alice:s3cret@example.invalid%s\n' "$1"
}
