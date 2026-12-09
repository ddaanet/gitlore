#!/usr/bin/env bash
# write_old_pyyaml <dir>: a `yaml` module in <dir> standing in for PyYAML before
# 5.1, whose dump takes no sort_keys. Put <dir> on PYTHONPATH to shadow the real
# one. safe_load returns an empty mapping, so a merge that skips the probe gets
# as far as dump — after the config is opened for writing.
write_old_pyyaml() {
  mkdir -p "$1"
  cat > "$1/yaml.py" <<'PY'
def safe_load(stream):
    return {}

def dump(data, stream=None, default_flow_style=None, allow_unicode=None):
    return ''
PY
}
