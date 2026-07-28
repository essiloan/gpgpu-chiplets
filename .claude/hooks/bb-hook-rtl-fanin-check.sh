#!/usr/bin/env bash
# bb-hook-rtl-fanin-check.sh — PreToolUse on Write|Edit.
# When the RTL split flow is in use (rtl_*_report*.json present under designs/<d>/rtl/reports/),
# block the ready-for-verification handoff write unless validate_rtl_fanin.py passes the
# dependency-aware fan-in: all 5 stage reports schema-valid, one consistent rtl_candidate_id,
# frozen digest unchanged, no gating tool_error, and the evidence_grade floor met.
#
# In the legacy monolithic flow there are no rtl_*_report*.json files, so this hook is a no-op
# (bb-hook-handoff-lesson-check + commit-quality-gate cover legacy). Mirrors
# bb-hook-synthesis-fanin-check.sh (bba-guru-rtl refactor plan §13.1).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

case "$target" in
  *designs/*/.handoff/ready-for-verification.md) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Only act when a split flow produced per-stage reports. Legacy flow → no-op.
REPORTS_DIR="designs/$DESIGN/rtl/reports"
if ! find "$REPORTS_DIR" -name 'rtl_*_report*.json' -type f 2>/dev/null | grep -q .; then
  exit 0
fi

# Pass the design's rtl_profile so the fan-in enforces the profile-declared evidence floor
# (compile-only / structural-lint / formal-lint). Without it the validator defaults to
# structural-lint, which would over- or under-gate a non-default profile.
PROFILE="designs/$DESIGN/rtl/rtl_profile.json"
profile_arg=()
[ -f "$PROFILE" ] && profile_arg=(--profile-json "$PROFILE")

if ! "$(cad_python)" .claude/scripts/validate_rtl_fanin.py \
      --reports-dir "$REPORTS_DIR" "${profile_arg[@]}" >/tmp/rtl_fanin_$$.json 2>&1; then
  cat >&2 <<EOF
❌ HANDOFF BLOCKED — RTL fan-in failed (split-flow dependency check)
    design: $DESIGN

$(sed -n '1,40p' /tmp/rtl_fanin_$$.json)

    Every required stage report must be schema-valid, bind to ONE consistent rtl_candidate_id,
    keep the frozen digest unchanged, carry no gating tool_error, and meet the profile
    evidence_grade floor before ready-for-verification opens (bba-guru-rtl refactor plan §13.1).
EOF
  rm -f /tmp/rtl_fanin_$$.json
  exit 2
fi
rm -f /tmp/rtl_fanin_$$.json
exit 0
