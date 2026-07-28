#!/usr/bin/env bash
# bb-hook-rtl-stage-artifact-check.sh — PostToolUse on Write|Edit (fires AFTER the write lands).
# Two jobs:
#  (A) any rtl_<stage>_report.json a worker writes → schema-validate via
#      assemble_rtl_report.py --validate-stage (loads the matching stage schema).
#  (B) designs/<name>/rtl_artifact.json → schema-validate against rtl_artifact.schema.json.
#      This is the DETERMINISTIC_RELEASE guard: rtl_artifact.json is produced SOLELY by
#      assemble_rtl_report.py (which validates before writing). A Write|Edit of it can ONLY be a
#      post-assembly hand-edit — which is how non-canonical fields (e.g. rtl_candidate_digest)
#      sneak in and then block the downstream input-schema gate 3 stages later at verif entry.
#      Catch it HERE at write time and point back to the assembler. The assembler itself writes via
#      Bash (script.write_text), which does NOT fire PostToolUse Write|Edit — so this only catches
#      human/agent hand-edits, never the deterministic write. Mirrors the synthesis sibling, but
#      PostToolUse (write already landed → file guaranteed on disk). See bba-guru-rtl plan §13.1.
. "$(dirname "$0")/lib/common.sh"

PROJECT_ROOT="$(project_root 2>/dev/null || true)"
[ -n "$PROJECT_ROOT" ] && [ -d "$PROJECT_ROOT" ] || PROJECT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")/../.." && pwd -P)"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0
[ -f "$target" ] || exit 0   # PostToolUse: the write should have landed; skip if it did not

# ── (B) the assembled external artifact: reject any non-schema hand-edit ──────────────
case "$target" in
  */rtl_artifact.json)
    schema="$PROJECT_ROOT/.claude/schemas/rtl_artifact.schema.json"
    if ! ARTIFACT="$target" SCHEMA="$schema" "$(cad_python)" -c '
import json, os, sys, jsonschema
try:
    a = json.load(open(os.environ["ARTIFACT"]))
    s = json.load(open(os.environ["SCHEMA"]))
    errs = sorted((e.message, list(e.absolute_path)) for e in jsonschema.Draft7Validator(s).iter_errors(a))
    if errs:
        msg, path = errs[0]
        print(f"SCHEMA_FAIL: {msg[:200]} @ {path}", file=sys.stderr)
        sys.exit(1)
except SystemExit:
    raise
except Exception as e:
    print(f"SCHEMA_FAIL: {e}", file=sys.stderr); sys.exit(1)
' 2>/tmp/rtl_artifact_$$.err; then
      cat >&2 <<EOF
❌ WRITE REJECTED — rtl_artifact.json is DETERMINISTIC and must be produced by assemble_rtl_report.py
    $target

    A Write|Edit of the canonical RTL artifact can only be a post-assembly hand-edit (the
    assembler writes via Bash and pre-validates). Hand-added fields break the schema and block
    the downstream verification input gate.

$(sed -n '1,20p' /tmp/rtl_artifact_$$.err)

    Fix: re-run  \$BB_CAD_PYTHON .claude/scripts/assemble_rtl_report.py  (do NOT hand-edit
    rtl_artifact.json). If a new canonical field is genuinely needed, add it to the schema AND
    emit it from the assembler — never by editing the artifact directly.
EOF
      rm -f /tmp/rtl_artifact_$$.err
      exit 2
    fi
    rm -f /tmp/rtl_artifact_$$.err
    exit 0
    ;;
esac

# ── (A) rtl_<stage>_report*.json ─────────────────────────────────────────────────────
case "$target" in
  *rtl_*_report*.json) ;;
  *) exit 0 ;;
esac
case "$target" in
  */schemas/*|*rtl_stage_envelope*) exit 0 ;;
esac

if ! "$(cad_python)" .claude/scripts/assemble_rtl_report.py \
      --validate-stage "$target" >/tmp/rtl_stage_$$.json 2>&1; then
  cat >&2 <<EOF
❌ WRITE REJECTED — RTL stage report failed schema validation
    $target

$(sed -n '1,40p' /tmp/rtl_stage_$$.json)

    An rtl_<stage>_report must carry a recognized artifact_type and satisfy its stage schema
    under .claude/schemas/ (required provenance + rtl_candidate_id + evidence_grade). See
    bba-guru-rtl refactor plan §13.1.
EOF
  rm -f /tmp/rtl_stage_$$.json
  exit 2
fi
rm -f /tmp/rtl_stage_$$.json
exit 0
