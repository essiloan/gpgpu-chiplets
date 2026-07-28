#!/usr/bin/env bash
# bb-hook-rtl-subagent-stop.sh — SubagentStop.
# INTENT: when an RTL worker stops without having produced its expected stage report, surface
# it so the bba-guru-rtl coordinator does not silently continue on a missing artifact
# (bba-guru-rtl refactor plan §13.1).
#
# ⚠️ ADVISORY ONLY (warn on stderr + exit 0), BY DESIGN. The SubagentStop input schema on
# Claude Code 2.1.195 is not yet confirmed here (fields carrying the stopping agent's type/name
# are uncertain), and a SubagentStop hook that wrongly exit-2 blocks would wedge the whole flow.
# So this hook fails OPEN on every ambiguity and NEVER blocks. It only prints a warning when it
# can positively identify (a) the stopping agent as a bba-rtl-* worker AND (b) a single in-flight
# design AND (c) the expected report is absent.
#
# EXACT-BLOCK UPGRADE PATH (once the 2.1.195 SubagentStop schema is confirmed): replace the
# `exit 0` in the "missing report" branch below with `exit 2` and the same heredoc on stderr —
# the detection logic (worker→report map, design resolution, existence test) stays identical.
# Do NOT flip to blocking until the field carrying subagent_type is verified against a live
# 2.1.195 SubagentStop payload, or legitimate no-report-yet stops will deadlock the coordinator.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"

# Try the plausible fields for the stopping agent's identity; fail open if none present.
worker="$(printf '%s' "$input" | ti_field subagent_type)"
[ -n "$worker" ] || worker="$(printf '%s' "$input" | ti_field agent_type)"
[ -n "$worker" ] || worker="$(printf '%s' "$input" | ti_field name)"

# Not identifiable as an RTL worker → nothing to check → allow.
case "$worker" in
  bba-rtl-*) : ;;
  *) exit 0 ;;
esac

# Map worker → expected stage report filename.
case "$worker" in
  bba-rtl-contract)    expected="rtl_contract_report.json" ;;
  bba-rtl-implementer) expected="rtl_implementation_report.json" ;;
  bba-rtl-integrator)  expected="rtl_integration_report.json" ;;
  bba-rtl-static)      expected="rtl_static_report.json" ;;
  bba-rtl-review)      expected="rtl_review_report.json" ;;
  bba-rtl-release)     expected="rtl_artifact.json" ;;
  *) exit 0 ;;
esac

# Resolve the in-flight design: prefer an explicit env var, else a SINGLE design carrying a
# live rtl_flow_state.json. If it is ambiguous (0 or >1), fail open (advisory hook).
DESIGN="${BB_RTL_DESIGN:-}"
if [ -z "$DESIGN" ]; then
  _states="$(find designs -maxdepth 3 -path 'designs/*/rtl/rtl_flow_state.json' -type f 2>/dev/null)"
  _n="$(printf '%s\n' "$_states" | grep -c . || true)"
  if [ "$_n" = "1" ]; then
    DESIGN="$(design_from_path "$_states")"
  fi
fi
[ -n "$DESIGN" ] || exit 0
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# Where the expected report should live: rtl_artifact.json at the design root, others under reports/.
if [ "$expected" = "rtl_artifact.json" ]; then
  report_path="designs/$DESIGN/rtl_artifact.json"
else
  report_path="designs/$DESIGN/rtl/reports/$expected"
fi

# Present → fine. Absent → advisory warning (fail open). See upgrade path in the header.
if [ ! -f "$report_path" ]; then
  cat >&2 <<EOF
⚠️ RTL_WORKER_STOP_ADVISORY: worker '$worker' stopped without its expected stage report
    design:   $DESIGN
    expected: $report_path  (MISSING)

    The coordinator should not treat this stage as complete. This hook is advisory (exit 0)
    until the Claude Code 2.1.195 SubagentStop schema is confirmed — see the exact-block
    upgrade path in this hook's header (bba-guru-rtl refactor plan §13.1).
EOF
fi
exit 0
