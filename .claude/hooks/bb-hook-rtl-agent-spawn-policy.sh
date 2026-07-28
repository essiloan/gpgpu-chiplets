#!/usr/bin/env bash
# bb-hook-rtl-agent-spawn-policy.sh — PreToolUse on Agent.
# The bba-guru-rtl coordinator may ONLY spawn the 6 approved RTL worker agents. Claude Code
# ignores the Agent(worker-a,worker-b) type list inside a nested subagent definition (the
# allowlist only works for main-thread `claude --agent`), so this hook is the actual
# enforcement: it reads tool_input.subagent_type and blocks anything outside the allowlist
# (bba-guru-rtl refactor plan §6/§13.1).
#
# NOTE: unlike the synth/pd spawn-policy hooks, the RTL workers ALREADY EXIST, so there is NO
# "dormant until worker files exist" early-exit — this hook is active now. Correctness comes
# entirely from spawn-TARGET scoping below: a spawn whose target is not in the bba-rtl-* family
# is self-evidently not an RTL-worker spawn (Claude Code PreToolUse cannot see the parent
# agent, so an allowlist-only check would misfire on main-session / other-domain spawns).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
tool_name="$(printf '%s' "$input" | ti_field tool_name)"
[ "$tool_name" = "Agent" ] || exit 0

subagent_type="$(printf '%s' "$input" | ti_field subagent_type)"

# Spawn-TARGET scoping (the robust correctness mechanism, active in every stage).
# A spawn whose target is not even in the RTL family is self-evidently not an RTL worker
# spawn — allow it through so the 6-worker allowlist below never runs for main-session /
# sibling-domain dispatches (Explore, general-purpose, Plan, bba-architect, bba-guru-*).
case "$subagent_type" in
  bba-rtl-*) : ;;  # an RTL worker spawn — enforce the 6-worker allowlist below
  *) exit 0 ;;      # not an RTL worker spawn — allow (main session, other domains, general)
esac

ALLOWED="bba-rtl-contract bba-rtl-implementer bba-rtl-integrator bba-rtl-static bba-rtl-review bba-rtl-release"
case " $ALLOWED " in
  *" $subagent_type "*) exit 0 ;;
esac

cat >&2 <<EOF
❌ AGENT SPAWN BLOCKED — non-approved RTL worker
    requested subagent_type: ${subagent_type:-<empty>}

    bba-guru-rtl may only spawn the 6 RTL workers:
      $ALLOWED
    Nested-subagent Agent(...) type lists are ignored by Claude Code, so this hook is the
    real gate (bba-guru-rtl refactor plan §6/§13.1).
EOF
exit 2
