#!/usr/bin/env bash
# bb-hook-architect-fanin-check.sh — PreToolUse on Write|Edit.
# When the architecture split flow is in use (architecture_*_report*.json present under
# designs/<d>/architecture/reports/), block the ready-for-rtl handoff write unless
# validate_architecture_fanin.py passes the dependency-aware fan-in: all 7 gating stage reports
# present + passed, ONE consistent architecture_candidate_id, 0 CRITICAL / 0 HIGH, reverse-coverage
# present on static+review, every HIGH+ reproduced, review byte-coverage complete, every obligation
# owned, and the evidence_grade floor met (plan §5.9, §9.2, §11.1).
#
# In the legacy monolithic flow there are no architecture_*_report*.json files, so this hook is a
# no-op (bb-hook-handoff-lesson-check + commit-quality-gate cover legacy). Mirrors
# bb-hook-rtl-fanin-check.sh; keyed on the .handoff/ready-for-rtl.md write, the sole opener.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

case "$target" in
  *designs/*/.handoff/ready-for-rtl.md) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Only act when a split flow produced per-stage reports. Legacy flow → no-op.
REPORTS_DIR="designs/$DESIGN/architecture/reports"
if ! find "$REPORTS_DIR" -name 'architecture_*_report*.json' -type f 2>/dev/null | grep -q .; then
  exit 0
fi

FANIN_OUT="$(mktemp "${TMPDIR:-/tmp}/arch_fanin_XXXXXX.json")"
if ! "$(cad_python)" .claude/scripts/validate_architecture_fanin.py \
      --reports-dir "$REPORTS_DIR" >"$FANIN_OUT" 2>&1; then
  cat >&2 <<EOF
❌ HANDOFF BLOCKED — architecture fan-in failed (split-flow dependency check)
    design: $DESIGN

$(sed -n '1,40p' "$FANIN_OUT")

    Every required stage report must be present + passed, bind to ONE consistent
    architecture_candidate_id, carry 0 CRITICAL / 0 HIGH with reverse-coverage on static+review,
    reproduce every HIGH+, declare complete review byte-coverage, own every obligation, and meet the
    evidence_grade floor before ready-for-rtl opens (bba-architect refactor plan §5.9, §9.2, §11.1).
EOF
  mv -f "$FANIN_OUT" "${FANIN_OUT}.consumed" 2>/dev/null || true
  exit 2
fi
mv -f "$FANIN_OUT" "${FANIN_OUT}.consumed" 2>/dev/null || true
exit 0
