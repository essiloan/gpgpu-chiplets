#!/usr/bin/env bash
# bb-hook-synthesis-fanin-check.sh — PreToolUse on Write|Edit.
# When a synthesis split flow is in use (synth_<stage>_report*.json present under
# designs/<d>/synthesis/), block the ready-for-pd handoff write unless synth_fanin.py passes the
# dependency-aware fan-in: one accepted release_candidate_id across all stages, matching
# constraint/library/activity/power-intent/scope sets, setup+hold complete per view, power
# unknown-not-zero, DFT profile satisfied, LEC revised hash matches candidate, exact-byte
# promotion. Synthesis refactor plan §11.5.
#
# In the legacy monolithic flow there are no synth_*_report*.json files, so this hook is a no-op
# (the existing bb-hook-handoff-lesson-check + commit-quality-gate cover legacy). Stage-0 ships
# it dormant-but-ready. Mirrors bb-hook-pd-fanin-check.sh.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

case "$target" in
  *designs/*/.handoff/ready-for-pd.md) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Only act when a split flow produced per-stage reports. Legacy flow → no-op.
REPORTS_DIR="designs/$DESIGN/synthesis"
if ! find "$REPORTS_DIR" -name 'synth_*_report*.json' -type f 2>/dev/null | grep -q .; then
  exit 0
fi

if ! "$(cad_python)" .claude/scripts/synth_fanin.py \
      --reports-dir "$REPORTS_DIR" >/tmp/synth_fanin_$$.json 2>&1; then
  cat >&2 <<EOF
❌ SIGNOFF BLOCKED — synth fan-in failed (split-flow dependency check)
    design: $DESIGN

$(sed -n '1,40p' /tmp/synth_fanin_$$.json)

    Every required stage must bind to ONE accepted release candidate, with a consistent
    provenance vector (constraint/library/activity/power-intent/scope sets), LEC revised hash
    == candidate netlist, setup+hold complete per view, power unknown-not-zero, DFT profile
    satisfied, and exact-byte canonical promotion. Synthesis refactor plan §11.5.
EOF
  rm -f /tmp/synth_fanin_$$.json
  exit 2
fi
rm -f /tmp/synth_fanin_$$.json
exit 0
