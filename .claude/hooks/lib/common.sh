#!/usr/bin/env bash
# lib/common.sh — shared helpers for cadence_harness hooks.
# Ported from Babel's hooks/lib/common.sh (logic identical; this is the Cadence variant).
set -euo pipefail

# Resolve project root. CWD anchor (D3-04): prefer $CLAUDE_PROJECT_DIR, else git toplevel.
project_root() {
  if [ -n "${CLAUDE_PROJECT_DIR:-}" ] && [ -d "${CLAUDE_PROJECT_DIR:-}" ]; then
    echo "$CLAUDE_PROJECT_DIR"
  elif r="$(git rev-parse --show-toplevel 2>/dev/null)"; then
    echo "$r"
  else
    return 1
  fi
}


# Resolve the only allowed Python runtime for this harness: Babel uv .venv.
cad_python() {
  local root py
  root="$(project_root 2>/dev/null || pwd)"
  py="${BB_CAD_PYTHON:-$root/.venv/bin/python}"
  if [ ! -x "$py" ]; then
    echo "❌ required Babel uv venv Python not executable: $py" >&2
    return 2
  fi
  echo "$py"
}

# Safe stdin read — defaults to empty object so hooks never hang.
read_stdin_json() {
  cat 2>/dev/null || echo '{}'
}

# Extract tool_input.<field> from the stdin JSON (or top-level <field>).
# Security (D8-07): field name passed via env var, NEVER string-interpolated into Python source.
ti_field() {
  local field="$1"
  TI_FIELD="$field" "$(cad_python)" -c '
import sys, json, os
f = os.environ["TI_FIELD"]
try:
    d = json.load(sys.stdin)
except Exception:
    print(""); sys.exit(0)
ti = d.get("tool_input", {}) if isinstance(d, dict) else {}
print(ti.get(f, d.get(f, "")))
'
}

json_field() {
  local json_str="$1" field="$2" default="${3:-}"
  JSON_FIELD="$field" PY_JSON="$json_str" PY_DEFAULT="$default" "$(cad_python)" -c '
import os, json
f, j, df = os.environ["JSON_FIELD"], os.environ["PY_JSON"], os.environ["PY_DEFAULT"]
try:
    d = json.loads(j)
except Exception:
    print(df); raise SystemExit
ti = d.get("tool_input", {}) if isinstance(d, dict) else {}
v = ti.get(f, d.get(f, df))
print(v if v is not None else df)
'
}

# Pull the design slug out of a path like designs/<slug>/...
design_from_path() {
  printf '%s' "$1" | sed -nE 's|.*designs/([^/]+)/.*|\1|p'
}

iso_now() { date -u +'%Y-%m-%dT%H:%M:%SZ'; }
stamp_now() { date -u +'%Y%m%d_%H%M%S'; }
