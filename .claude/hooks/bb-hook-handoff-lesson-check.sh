#!/usr/bin/env bash
# bb-hook-handoff-lesson-check.sh — PreToolUse on Write|Edit.
# Hard-blocks the creation of a stage handoff (.handoff/ready-for-*.md | signoff.md)
# unless the PRODUCING stage artifact satisfied `lesson_captured`: a non-empty
# `lessons[]` (every entry with a non-empty path into wiki/lessons/), OR an explicit
# `lessons_declined.reason`. This is the local-learning-loop enforcement point that
# covers ALL 5 stages including bba-architect (which has no gate). Branch-independent —
# it bites on master too, where bb-hook-commit-quality-gate.sh is a feature/*|dev/* no-op.
#
# Sibling check (defense-in-depth): gate_runner.py `lesson_captured` predicate covers
# rtl/test/synth/pd at /bb-gate time, slightly earlier in the flow.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

# Only act on stage-handoff writes (exact label set).
case "$target" in
  *designs/*/.handoff/ready-for-rtl.md|\
  *designs/*/.handoff/ready-for-verification.md|\
  *designs/*/.handoff/ready-for-synth.md|\
  *designs/*/.handoff/ready-for-pd.md|\
  *designs/*/.handoff/signoff.md) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Handoff label → producing stage artifact (the one that must carry lessons[]).
base="$(basename "$target")"
case "$base" in
  ready-for-rtl.md)          ART="designs/$DESIGN/mas/mas.json" ;;
  ready-for-verification.md) ART="designs/$DESIGN/rtl_artifact.json" ;;
  ready-for-synth.md)        ART="designs/$DESIGN/test_report.json" ;;
  ready-for-pd.md)           ART="designs/$DESIGN/synth_report.json" ;;
  signoff.md)                ART="designs/$DESIGN/pd_report.json" ;;
  *) exit 0 ;;
esac

# Missing producer artifact is NOT our failure mode — validate-input-schema owns that
# (it blocks the *next* agent's start on a missing upstream). Don't block the handoff
# write for a missing artifact here.
[ -f "$ART" ] || exit 0

# Apply the same lesson_captured predicate as gate_runner._lesson_captured (shape-only,
# no filesystem). Exit 0 from python = captured (allow); exit 1 = not captured (block).
if ART="$ART" "$(cad_python)" -c '
import json, os, sys
try:
    a = json.load(open(os.environ["ART"]))
except Exception:
    sys.exit(0)  # corrupt JSON is not our failure mode either; let downstream hooks handle it
lessons = a.get("lessons")
if isinstance(lessons, list) and lessons and all(
        isinstance(e, dict) and str(e.get("path", "")).strip() for e in lessons):
    sys.exit(0)
declined = a.get("lessons_declined")
if isinstance(declined, dict) and str(declined.get("reason", "")).strip():
    sys.exit(0)
sys.exit(1)
'; then
  exit 0
fi

cat >&2 <<EOF
❌ HANDOFF BLOCKED — lesson_captured not satisfied for $ART
    ($base for design "$DESIGN")

    The local learning loop requires, before this handoff, that the producing artifact
    carries EITHER:
      • a non-empty \`lessons[]\` whose entries each have a non-empty \`path\` into
        wiki/lessons/<stage>/  (write one via /bb-capture-lesson, then record its
        returned \`path\` + title + kind + stage into $ART.lessons[]), OR
      • an explicit \`lessons_declined: { reason: "<one concrete sentence>" }\`
        when the run genuinely produced nothing reusable.

    Silent skip is not allowed. Distil from gate failures / fix-iteration history /
    surprise reuse / tool workarounds — do not dump raw logs.
EOF
exit 2
