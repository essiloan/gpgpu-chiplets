#!/usr/bin/env bash
# bb-hook-pd-fanin-check.sh — PreToolUse on Write|Edit.
# When a PD split flow is in use (stage reports present under designs/<d>/), block the
# `signoff` handoff write unless validate_pd_fanin.py passes the dependency-aware fan-in
# (all stages at the same physical_revision + checkpoint sha, parasitic/constraint/activity/
# deck/blackbox sets consistent, LEC revised hash matches implementation, exact-byte release).
#
# In the legacy monolithic flow there are no pd_<stage>_report*.json files, so this hook is
# a no-op (the existing bb-hook-handoff-lesson-check + commit-quality-gate cover legacy).
# Stage-0 ships it dormant-but-ready (refactor plan §10.3/§14.4).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
target="$(printf '%s' "$input" | ti_field file_path)"
[ -n "$target" ] || exit 0

case "$target" in
  *designs/*/.handoff/signoff.md) ;;
  *) exit 0 ;;
esac

DESIGN="$(design_from_path "$target")"
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Only act when a split flow produced per-stage reports. Legacy flow → no-op.
REPORTS_DIR="designs/$DESIGN"
if ! find "$REPORTS_DIR" -name 'pd_*_report*.json' -type f 2>/dev/null | grep -q .; then
  exit 0
fi

if ! "$(cad_python)" .claude/scripts/validate_pd_fanin.py \
      --reports-dir "$REPORTS_DIR" >/tmp/pd_fanin_$$.json 2>&1; then
  cat >&2 <<EOF
❌ SIGNOFF BLOCKED — PD fan-in failed (split-flow dependency check)
    design: $DESIGN

$(sed -n '1,40p' /tmp/pd_fanin_$$.json)

    Every required stage must be at the same physical_revision + checkpoint sha, with a
    consistent provenance vector (parasitic/constraint/activity/deck sets), LEC revised
    hash == implementation post-route netlist hash, and exact-byte release promotion.
EOF
  rm -f /tmp/pd_fanin_$$.json
  exit 2
fi
rm -f /tmp/pd_fanin_$$.json
exit 0
