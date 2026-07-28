#!/usr/bin/env bash
# bb-hook-architect-stage-artifact-check.sh — PostToolUse on Write|Edit (fires AFTER the write).
# Schema-validates any architecture_<stage>_report.json a worker writes.
#
# ARCH-H6: delegates to `assemble_architecture_release.py --validate-stage`, which validates the
# report against its DEDICATED per-stage schema when one exists (architecture_static_report /
# architecture_review_report / architecture_release_report) and falls back to the shared
# architecture_stage_envelope PROJECTION otherwise (a stage with no dedicated schema still has its
# envelope contract — artifact_type/stage/worker/status/evidence_grade — enforced; legal extra
# keys are projected out so additionalProperties:false does not false-reject). This is strictly
# stronger than the H2 embedded envelope-only check it replaces. If the assemble helper is absent
# (partial checkout), we fall back to the embedded envelope projection so the hook still bites.
# PostToolUse (the write already landed) mirrors bb-hook-rtl-stage-artifact-check.sh.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

# Match architecture_<stage>_report*.json ...
case "$target" in
  *architecture_*_report*.json) ;;
  *) exit 0 ;;
esac
# ... but NOT the schema files or the envelope itself.
case "$target" in
  */schemas/*|*architecture_stage_envelope*) exit 0 ;;
esac
[ -f "$target" ] || exit 0   # PostToolUse: skip if the write did not land

ASSEMBLE="${CLAUDE_PROJECT_DIR:-.}/.claude/scripts/assemble_architecture_release.py"
if [ -f "$ASSEMBLE" ]; then
  # H6 path: delegate to the deterministic --validate-stage helper (dedicated schema or envelope).
  # `set -e` (from common.sh) must NOT abort on the expected non-zero: guard with &&/|| so we keep rc.
  out="$("$(cad_python)" "$ASSEMBLE" --validate-stage "$target" 2>&1)" && rc=0 || rc=$?
  if [ "$rc" != "0" ]; then
    cat >&2 <<EOF
❌ WRITE REJECTED — architecture stage report failed schema validation
    $target

$(printf '%s' "$out" | sed -n '1,20p')

    An architecture_<stage>_report must satisfy its dedicated schema (static/review/release) or,
    where none exists yet, the architecture_stage_envelope contract: artifact_type
    (^architecture_[a-z_]+_report$), a known stage + worker, a typed status
    (pass/fail/tool_error/not_run/partial/unknown), and an evidence_grade on the ordered ladder.
    See bba-architect refactor plan §7.2/§11.1/§9.
EOF
    exit 2
  fi
  exit 0
fi

# Fallback path (assemble helper absent): embedded envelope projection so the hook still bites.
REPORT="$target" "$(cad_python)" - <<'PY' >/tmp/arch_stage_$$.txt 2>&1
import json, os, sys
from pathlib import Path
report_path = os.environ["REPORT"]
schema_path = Path(".claude/schemas/architecture_stage_envelope.schema.json")
try:
    rec = json.loads(Path(report_path).read_text())
except Exception as e:  # unreadable/not-JSON → reject
    print(f"UNREADABLE: {e}"); sys.exit(2)
try:
    schema = json.loads(schema_path.read_text())
except Exception as e:
    print(f"SCHEMA_LOAD_ERROR: {e}"); sys.exit(0)  # missing schema → do not block (advisory)
try:
    import jsonschema
except Exception:
    # jsonschema unavailable → minimal required-key check so the hook still bites.
    missing = [k for k in schema.get("required", []) if k not in rec]
    if missing:
        print("MISSING_REQUIRED: " + ", ".join(missing)); sys.exit(2)
    sys.exit(0)
# Project the report onto the envelope's own properties (stage reports add extra keys legally
# in H5/H6; here we validate the shared envelope contract only).
env_props = set(schema.get("properties", {}).keys())
projection = {k: v for k, v in rec.items() if k in env_props}
try:
    jsonschema.Draft7Validator(schema).validate(projection)
except jsonschema.ValidationError as e:
    print("ENVELOPE_INVALID: " + e.message + " at " + str(list(e.absolute_path))); sys.exit(2)
sys.exit(0)
PY
rc=$?
if [ "$rc" = "2" ]; then
  cat >&2 <<EOF
❌ WRITE REJECTED — architecture stage report failed envelope validation
    $target

$(sed -n '1,20p' /tmp/arch_stage_$$.txt)

    An architecture_<stage>_report must satisfy architecture_stage_envelope.schema.json:
    artifact_type (^architecture_[a-z_]+_report$), a known stage + worker, a typed status
    (pass/fail/tool_error/not_run/partial/unknown), and an evidence_grade on the ordered
    ladder. See bba-architect refactor plan §7.2/§11.1.
EOF
  rm -f /tmp/arch_stage_$$.txt
  exit 2
fi
rm -f /tmp/arch_stage_$$.txt
exit 0
