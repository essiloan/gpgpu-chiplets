#!/usr/bin/env bash
# bb-hook-pd-stage-artifact-check.sh — PreToolUse on Write|Edit.
# Schema-validates any pd_<stage>_report.json a worker writes (the envelope + stage-specific
# metrics, including the required provenance fields + evidence_grade + physical_checkpoint
# sha). This is the per-stage gate for the split flow (Stage-1 workers); Stage-0 ships it
# ready + registered. Uses aggregate_pd_report.py --validate-stage, which splices the
# envelope $ref inline (the harness validators use plain jsonschema.validate, no resolver).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

# Match a pd_<stage>_report*.json write, but not the schema files or the envelope.
case "$target" in
  *pd_*_report*.json) ;;
  *) exit 0 ;;
esac
case "$target" in
  */schemas/*|*pd_stage_envelope*) exit 0 ;;
esac
[ -f "$target" ] || exit 0   # validate only after the write lands (PreToolUse fires pre-write)

if ! TARGET="$target" "$(cad_python)" .claude/scripts/aggregate_pd_report.py \
      --validate-stage "$target" >/tmp/pd_stage_$$.json 2>&1; then
  cat >&2 <<EOF
❌ WRITE BLOCKED — PD stage report failed schema validation
    $target

$(cat /tmp/pd_stage_$$.json)

    A pd_<stage>_report must satisfy the common envelope (pd_stage_envelope.schema.json)
    + its stage schema: required provenance *_set_id fields, evidence_grade, and a
    content-hashed physical_checkpoint. See refactor plan §9.2/§13.3.
EOF
  rm -f /tmp/pd_stage_$$.json
  exit 2
fi
rm -f /tmp/pd_stage_$$.json
exit 0
