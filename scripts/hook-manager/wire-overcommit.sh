#!/usr/bin/env bash
# wire-overcommit.sh — inject gitlore wrappers into .overcommit.yml
#
# YAML duplicate-key safety: overcommit uses Ruby's Psych.safe_load which silently
# takes the last value for duplicate keys. A naive append of a second `PreCommit:`
# block would silently discard the user's existing PreCommit configuration.
# We therefore merge in place with python3 and PyYAML. The round-trip drops the
# config's own YAML comments; the marker is appended after the dump.
set -euo pipefail

CONFIG=".overcommit.yml"
[ -f "$CONFIG" ] || { echo "wire-overcommit: no $CONFIG" >&2; exit 1; }

# Idempotency check — if marker already present, nothing to do.
if grep -q '# gitlore: managed' "$CONFIG"; then
  mkdir -p .claude
  printf 'overcommit --install\n' > .claude/gitlore-hook-setup
  exit 0
fi

# Merge gitlore entries into the config with python3 and PyYAML.
# Redirect kept: this is a feature probe — the ImportError, or the TypeError of
# a PyYAML before 5.1 that has no sort_keys, IS the answer. It runs before the
# merge opens the config for writing.
if ! python3 -c 'import yaml; yaml.dump({}, sort_keys=False)' 2>/dev/null; then
  echo "wire-overcommit: need python3 with PyYAML 5.1 or later to safely merge .overcommit.yml" >&2
  exit 1
fi
python3 - "$CONFIG" <<'PYEOF'
import sys, yaml

path = sys.argv[1]
with open(path) as fh:
    data = yaml.safe_load(fh) or {}

for hook, wrapper in (
    ('PrePush',   'gitlore-pre-push'),
):
    # `or {}`: a key written with no value loads as None.
    hook_data = data[hook] = data.get(hook) or {}
    # Overcommit exec's the array directly (no shell); reach the wrapper through
    # an explicit `sh -c`. $0='gitlore'; for PrePush overcommit appends the
    # remote name and url as $@, and writes git's ref lines to stdin (D11).
    # The key is `Gitlore`: overcommit makes a hook name a Ruby constant, and
    # `gitlore` is not a valid one, which fails every push.
    hook_data['Gitlore'] = {
        'enabled': True,
        'command': [
            'sh', '-c',
            'exec "$(git rev-parse --git-common-dir)/%s" "$@"' % wrapper,
            'gitlore',
        ],
    }

with open(path, 'w') as fh:
    yaml.dump(data, fh, default_flow_style=False, allow_unicode=True,
              sort_keys=False)
    fh.write('\n# gitlore: managed\n')
PYEOF

mkdir -p .claude
printf 'overcommit --install\n' > .claude/gitlore-hook-setup
