#!/usr/bin/env bash
# bb-hook-verif-stage-artifact-check.sh — PreToolUse on Write|Edit.
# Schema-validates any verif_<stage>_report.json a worker writes (the envelope + stage-specific
# metrics, including the required candidate identity + provenance + evidence_grade + terminal
# status). This is the per-stage gate for the split flow (Stage-1 workers); Stage-0 ships it
# ready + registered. Uses verification/validate_stage.py, which splices the envelope $ref inline
# (the harness validators use plain jsonschema.validate, no resolver). Mirrors
# bb-hook-synthesis-stage-artifact-check.sh.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

case "$target" in
  *verif_*_report*.json) ;;
  *) exit 0 ;;
esac
case "$target" in
  */schemas/*|*verif_stage_envelope*) exit 0 ;;
esac
[ -f "$target" ] || exit 0   # validate only after the write lands (PreToolUse fires pre-write)

if ! "$(cad_python)" .claude/scripts/verification/validate_stage.py \
      --validate-stage "$target" >/tmp/verif_stage_$$.json 2>&1; then
  cat >&2 <<EOF
❌ WRITE BLOCKED — verif stage report failed schema validation
    $target

$(cat /tmp/verif_stage_$$.json)

    A verif_<stage>_report must satisfy verif_stage_envelope.schema.json + its stage schema:
    required candidate identity (verif_candidate_id/rtl_candidate_id), provenance (profile_id/
    plan_id), evidence_grade, attempt, and a terminal status. See verification refactor plan
    §9/§12.1/§18.2.
EOF
  rm -f /tmp/verif_stage_$$.json
  exit 2
fi
rm -f /tmp/verif_stage_$$.json
exit 0
