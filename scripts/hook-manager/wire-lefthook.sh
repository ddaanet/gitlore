#!/usr/bin/env bash
# wire-lefthook.sh — inject gitlore wrappers into lefthook.yml
#
# YAML duplicate-key safety: lefthook uses gopkg.in/yaml.v3 which silently takes
# the last value for duplicate keys (same as PyYAML safe_load). A naive append of
# a second `pre-commit:` block would silently discard the user's existing commands.
# We therefore merge in place with python3 and PyYAML. The round-trip drops the
# config's own YAML comments; the marker is appended after the dump.
set -euo pipefail

CONFIG="lefthook.yml"
[ -f "$CONFIG" ] || CONFIG=".lefthook.yml"
[ -f "$CONFIG" ] || { echo "wire-lefthook: no lefthook config found" >&2; exit 1; }

# Idempotency check — if marker already present, nothing to do.
if grep -q '# gitlore: managed' "$CONFIG"; then
  # Still write the sentinel (handles case where .claude/ was deleted but YAML was not).
  mkdir -p .claude
  printf 'lefthook install\n' > .claude/gitlore-hook-setup
  exit 0
fi

# Merge gitlore commands into the config with python3 and PyYAML.
# Redirect kept: this is a feature probe — the ImportError, or the TypeError of
# a PyYAML before 5.1 that has no sort_keys, IS the answer. It runs before the
# merge opens the config for writing.
if ! python3 -c 'import yaml; yaml.dump({}, sort_keys=False)' 2>/dev/null; then
  echo "wire-lefthook: need python3 with PyYAML 5.1 or later to safely merge lefthook.yml" >&2
  exit 1
fi
python3 - "$CONFIG" <<'PYEOF'
import sys, yaml

path = sys.argv[1]
with open(path) as fh:
    data = yaml.safe_load(fh) or {}

for hook, wrapper in (
    ('pre-push', '$(git rev-parse --git-common-dir)/gitlore-pre-push'),
):
    # use_stdin: lefthook hands a command no stdin without it, and the wrapper
    # reads git's ref lines there.
    # `or {}`: a key written with no value loads as None.
    hook_data = data[hook] = data.get(hook) or {}
    commands = hook_data['commands'] = hook_data.get('commands') or {}
    commands['gitlore'] = {
        'run': wrapper,
        'use_stdin': True,
    }

with open(path, 'w') as fh:
    yaml.dump(data, fh, default_flow_style=False, allow_unicode=True,
              sort_keys=False)
    fh.write('\n# gitlore: managed\n')
PYEOF

mkdir -p .claude
printf 'lefthook install\n' > .claude/gitlore-hook-setup
