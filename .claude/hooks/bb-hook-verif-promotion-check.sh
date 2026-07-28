#!/usr/bin/env bash
# bb-hook-verif-promotion-check.sh — PreToolUse on Write|Edit.
# The canonical release gate for the ready-for-synth handoff (verification refactor plan §18.2/§18.3).
# When a verification split flow is in use (a canonical verification_release_report.json exists under
# designs/<d>/), block the ready-for-synth handoff write unless that report is schema-valid AND
# carries promotion=accepted with zero blockers and an intact candidate identity. The report is the
# ONLY artifact that authorizes the handoff; a hand-written handoff without an accepted release
# report is refused. Mirrors bb-hook-synthesis-fanin-check.sh's handoff-gate role.
#
# In the legacy monolithic flow there is no verification_release_report.json, so this hook is a
# no-op (bb-hook-handoff-lesson-check + commit-quality-gate cover legacy). Stage-0 ships it
# dormant-but-ready.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

case "$target" in
  *designs/*/.handoff/ready-for-synth.md) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Only act when a split flow produced a canonical release report. Legacy flow → no-op.
REPORT="designs/$DESIGN/verification_release_report.json"
[ -f "$REPORT" ] || exit 0

verdict="$(REPORT="$REPORT" "$(cad_python)" - <<'PY' 2>/tmp/verif_promo_$$.err
import json, os, sys
try:
    r = json.load(open(os.environ["REPORT"]))
except Exception as e:
    print(f"LOAD_FAIL: {e}"); sys.exit(0)
promotion = r.get("promotion") or (r.get("metrics") or {}).get("promotion")
blockers = r.get("blockers") or (r.get("metrics") or {}).get("blockers") or []
cand = r.get("candidate") or {}
dims = r.get("dimensions") or {}
req = ("evidence_integrity", "dynamic_quality", "formal_quality",
       "coverage_quality", "requirement_closure")
problems = []
if promotion != "accepted":
    problems.append(f"promotion={promotion!r} (need 'accepted')")
if blockers:
    problems.append(f"{len(blockers)} blocker(s): {blockers[:3]}")
for k in req:
    if dims.get(k) != "pass":
        problems.append(f"dimension {k}={dims.get(k)!r} (need 'pass')")
if not (cand.get("verif_candidate_id") and cand.get("rtl_candidate_id")):
    problems.append("candidate identity incomplete (need verif_candidate_id + rtl_candidate_id)")
print("OK" if not problems else "BLOCK: " + "; ".join(problems))
PY
)"

case "$verdict" in
  OK) rm -f /tmp/verif_promo_$$.err; exit 0 ;;
esac

cat >&2 <<EOF
❌ SIGNOFF BLOCKED — verification release report not accepted
    design: $DESIGN
    report: $REPORT

    $verdict
$( [ -s /tmp/verif_promo_$$.err ] && sed -n '1,10p' /tmp/verif_promo_$$.err )

    The ready-for-synth handoff requires an accepted verification_release_report.json:
    promotion=accepted, zero blockers, every signoff dimension=pass, and a complete candidate
    identity. Produce it via assemble_release.py + promote_release.py (never hand-write the
    handoff). Verification refactor plan §18.2/§18.3.
EOF
rm -f /tmp/verif_promo_$$.err
exit 2
