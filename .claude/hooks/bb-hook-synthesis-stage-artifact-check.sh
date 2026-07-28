#!/usr/bin/env bash
# bb-hook-synthesis-stage-artifact-check.sh — PreToolUse on Write|Edit.
# Schema-validates any synth_<stage>_report.json a worker writes (the envelope + stage-specific
# metrics, including the required candidate identity + provenance + evidence_grade). This is the
# per-stage gate for the split flow (Stage-1 workers); Stage-0 ships it ready + registered.
# Uses assemble_synth_report.py --validate-stage, which splices the envelope $ref inline (the
# harness validators use plain jsonschema.validate, no resolver). Mirrors bb-hook-pd-stage-artifact-check.sh.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

case "$target" in
  *synth_*_report*.json) ;;
  *) exit 0 ;;
esac
case "$target" in
  */schemas/*|*synth_stage_envelope*) exit 0 ;;
esac
[ -f "$target" ] || exit 0   # validate only after the write lands (PreToolUse fires pre-write)

if ! "$(cad_python)" .claude/scripts/assemble_synth_report.py \
      --validate-stage "$target" >/tmp/synth_stage_$$.json 2>&1; then
  cat >&2 <<EOF
❌ WRITE BLOCKED — synth stage report failed schema validation
    $target

$(cat /tmp/synth_stage_$$.json)

    A synth_<stage>_report must satisfy synth_stage_envelope.schema.json + its stage schema:
    required candidate identity (logic_candidate_id/release_candidate_id), provenance *_set_id,
    evidence_grade, and attempt. See synthesis refactor plan §9/§14.9.
EOF
  rm -f /tmp/synth_stage_$$.json
  exit 2
fi
rm -f /tmp/synth_stage_$$.json
exit 0
