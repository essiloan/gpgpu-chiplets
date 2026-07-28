#!/usr/bin/env bash
# bb-hook-architect-agent-allowlist.sh — PreToolUse on Agent.
# The bba-architect coordinator may ONLY spawn the 8 approved bba-arch-* worker agents. Claude
# Code ignores the Agent(worker-a,worker-b) type list inside a nested subagent definition (the
# allowlist only works for main-thread `claude --agent`), so this hook is the actual enforcement:
# it reads tool_input.subagent_type and blocks anything outside the allowlist
# (bba-architect refactor plan §5.1/§11.1 architect-agent-allowlist).
#
# Correctness comes from spawn-TARGET scoping: a spawn whose target is not in the bba-arch-*
# family is self-evidently not an architecture-worker spawn (PreToolUse cannot see the parent
# agent, so an allowlist-only check would misfire on main-session / other-domain spawns). This
# mirrors bb-hook-rtl-agent-spawn-policy.sh exactly, retargeted to the arch worker set.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
tool_name="$(printf '%s' "$input" | ti_field tool_name)"
[ "$tool_name" = "Agent" ] || exit 0

subagent_type="$(printf '%s' "$input" | ti_field subagent_type)"

# Spawn-TARGET scoping — a spawn whose target is not even in the arch family is self-evidently
# not an architecture worker spawn → allow (main session, other domains, Explore/Plan/general,
# bba-rtl-*, bba-guru-*).
case "$subagent_type" in
  bba-arch-*) : ;;  # an architecture worker spawn — enforce the 8-worker allowlist below
  *) exit 0 ;;
esac

ALLOWED="bba-arch-contract bba-arch-prd bba-arch-system bba-arch-module bba-arch-integrator bba-arch-static bba-arch-review bba-arch-release"
case " $ALLOWED " in
  *" $subagent_type "*) exit 0 ;;
esac

cat >&2 <<EOF
❌ AGENT SPAWN BLOCKED — non-approved architecture worker
    requested subagent_type: ${subagent_type:-<empty>}

    bba-architect may only spawn the 8 architecture workers:
      $ALLOWED
    A worker may NEVER spawn another worker (depth-1 fan-out only). Nested-subagent Agent(...)
    type lists are ignored by Claude Code, so this hook is the real gate (bba-architect refactor
    plan §5.1/§11.1).
EOF
exit 2
