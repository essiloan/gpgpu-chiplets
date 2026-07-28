#!/usr/bin/env bash
# bb-hook-architect-subagent-stop.sh — SubagentStop.
# INTENT: when an architecture worker stops without having produced its expected stage report,
# surface it so the bba-architect coordinator does not silently continue on a missing artifact
# (bba-architect refactor plan §11.1 architect-subagent-stop / §6.3).
#
# ⚠️ ADVISORY ONLY (warn on stderr + exit 0), BY DESIGN — identical stance to
# bb-hook-rtl-subagent-stop.sh. The SubagentStop input schema on this Claude Code build is not
# confirmed to carry the stopping agent's type/name, and a SubagentStop hook that wrongly exit-2
# blocks would wedge the whole flow. So this hook fails OPEN on every ambiguity and NEVER blocks.
# It warns only when it can positively identify (a) the stopping agent as a bba-arch-* worker,
# (b) a single in-flight design, and (c) the expected report is absent.
#
# EXACT-BLOCK UPGRADE PATH (once the SubagentStop schema is confirmed): replace `exit 0` in the
# "missing report" branch with `exit 2` and the same heredoc — the detection logic stays
# identical. Do NOT flip to blocking until the subagent_type field is verified against a live
# payload, or legitimate no-report-yet stops will deadlock the coordinator.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"

# Try the plausible fields for the stopping agent's identity; fail open if none present.
worker="$(printf '%s' "$input" | ti_field subagent_type)"
[ -n "$worker" ] || worker="$(printf '%s' "$input" | ti_field agent_type)"
[ -n "$worker" ] || worker="$(printf '%s' "$input" | ti_field name)"

case "$worker" in
  bba-arch-*) : ;;
  *) exit 0 ;;   # not identifiable as an architecture worker → nothing to check → allow
esac

# Map worker → expected stage report filename. The read-only contract/system/module/static/
# review workers write under architecture/reports/; the integrator seals the candidate; the
# release worker produces the release report.
case "$worker" in
  bba-arch-contract)    expected="architecture_contract_report.json" ;;
  bba-arch-prd)         expected="architecture_prd_report.json" ;;
  bba-arch-system)      expected="architecture_system_report.json" ;;
  bba-arch-module)      expected="architecture_module_report.json" ;;
  bba-arch-integrator)  expected="architecture_integration_report.json" ;;
  bba-arch-static)      expected="architecture_static_report.json" ;;
  bba-arch-review)      expected="architecture_review_report.json" ;;
  bba-arch-release)     expected="architecture_release_report.json" ;;
  *) exit 0 ;;
esac

# Resolve the in-flight design: prefer an explicit env var, else a SINGLE design carrying a live
# architecture_flow_state.json. Ambiguous (0 or >1) → fail open (advisory hook).
DESIGN="${BB_ARCH_DESIGN:-}"
if [ -z "$DESIGN" ]; then
  _states="$(find designs -maxdepth 3 -path 'designs/*/architecture/architecture_flow_state.json' -type f 2>/dev/null)"
  _n="$(printf '%s\n' "$_states" | grep -c . || true)"
  if [ "$_n" = "1" ]; then
    DESIGN="$(design_from_path "$_states")"
  fi
fi
[ -n "$DESIGN" ] || exit 0
[[ "$DESIGN" =~ ^[a-z0-9][a-z0-9_-]{0,31}$ ]] || exit 0

# The module worker is instantiated once per package, so its report is per-package; a bare
# architecture_module_report.json may legitimately not exist. For the module worker, treat ANY
# report under reports/ matching the module pattern as satisfying the check.
if [ "$worker" = "bba-arch-module" ]; then
  if compgen -G "designs/$DESIGN/architecture/reports/architecture_module_report*.json" >/dev/null 2>&1; then
    exit 0
  fi
  report_path="designs/$DESIGN/architecture/reports/architecture_module_report*.json"
else
  report_path="designs/$DESIGN/architecture/reports/$expected"
fi

# Present → fine. Absent → advisory warning (fail open). See upgrade path in the header.
if ! compgen -G "$report_path" >/dev/null 2>&1 && [ ! -f "$report_path" ]; then
  cat >&2 <<EOF
⚠️ ARCH_WORKER_STOP_ADVISORY: worker '$worker' stopped without its expected stage report
    design:   $DESIGN
    expected: $report_path  (MISSING)

    The coordinator should not treat this stage as complete. This hook is advisory (exit 0)
    until the SubagentStop schema is confirmed — see the exact-block upgrade path in this hook's
    header (bba-architect refactor plan §11.1).
EOF
fi
exit 0
