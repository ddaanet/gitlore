#!/usr/bin/env bash
# The parent pre-push hook running gitlore's gate, and the record a gate run
# leaves. Source from a .bats file with: `load helpers/gate-hook`.

# The gate command of the install contract, and its `exec` form.
# shellcheck disable=SC2016  # literal: the hook expands it when git runs it
GATE_COMMAND='"$(git rev-parse --git-common-dir)/gitlore-pre-push" "$@"'
# shellcheck disable=SC2034   # used by callers' @test bodies
GATE="exec $GATE_COMMAND"

# Write .git/hooks/pre-push as an executable sh hook whose body is line $1.
# Args: $1 = "$GATE" or "$GATE_COMMAND".
write_gate_hook() {
  printf '#!/usr/bin/env sh\n%s\n' "$1" > .git/hooks/pre-push
  chmod +x .git/hooks/pre-push
}

# The gitlore.hookVerified record (D104) of the repo in the current directory.
recorded() { git config --local --get gitlore.hookVerified; }
