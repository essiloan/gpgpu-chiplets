#!/usr/bin/env bash
# bb-hook-pd-agent-spawn-policy.sh — PreToolUse on Agent.
# The bba-guru-pd coordinator may ONLY spawn the 8 approved PD closure-owner workers.
# Claude Code ignores the Agent(worker-a,worker-b) type list inside a nested subagent
# definition (the allowlist only works for main-thread `claude --agent`), so this hook is
# the actual enforcement: it reads tool_input.subagent_type and blocks anything outside the
# allowlist (refactor plan §6.2/§6.4/§14.4).
#
# Dormant in Stage 0: the monolithic /bba-guru-pd flow does not use the Agent tool at all,
# so this hook never fires. It activates unchanged the moment Stage-1 workers exist.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
tool_name="$(printf '%s' "$input" | ti_field tool_name)"
[ "$tool_name" = "Agent" ] || exit 0

# Dormant in Stage 0: only activate once the Stage-1 PD worker agents actually exist
# (refactor plan §14.4). Before that, the monolithic flows don't use the Agent tool and
# this hook MUST NOT gate non-PD agents — e.g. the main thread spawning bba-architect /
# bba-guru-* — or it blocks legitimate orchestration. The glob below matches nothing in
# Stage 0, so we exit 0 (allow). Once bba-pd-*.md workers land, the allowlist below gates.
_pd_agents_dir="${CLAUDE_PROJECT_DIR:-$(project_root 2>/dev/null || pwd)}/.claude/agents"
if ! ls "$_pd_agents_dir"/bba-pd-*.md >/dev/null 2>&1; then
  exit 0
fi

subagent_type="$(printf '%s' "$input" | ti_field subagent_type)"

# Spawn-TARGET scoping (the robust correctness mechanism, active in every stage).
# Claude Code PreToolUse hooks cannot see the parent agent, so an allowlist-only check
# would fire on EVERY Agent call once Stage-1 worker files exist — including a main
# session / coordinator dispatching Explore, general-purpose, Plan, bba-architect, or a
# bba-guru-* sibling — and block all legitimate orchestration. A spawn whose target is
# not even in the PD family is self-evidently not a PD worker spawn, so it is allowed
# through and the 8-worker allowlist below never runs for it. The file-existence guard
# above is kept as a complementary Stage-0 early-exit; THIS scoping is what keeps the
# hook correct once Stage-1 lands. The synthesis spawn-policy hook reuses this pattern.
case "$subagent_type" in
  bba-pd-*) : ;;  # a PD worker spawn — enforce the 8-worker allowlist below
  *) exit 0 ;;    # not a PD worker spawn — allow (main session, other domains, general)
esac

ALLOWED="bba-pd-floorplan bba-pd-implementation bba-pd-extraction bba-pd-timing bba-pd-power bba-pd-physverify bba-pd-lec bba-pd-release"
case " $ALLOWED " in
  *" $subagent_type "*) exit 0 ;;
esac

cat >&2 <<EOF
❌ AGENT SPAWN BLOCKED — non-approved PD worker
    requested subagent_type: ${subagent_type:-<empty>}

    bba-guru-pd may only spawn the 8 PD closure owners:
      $ALLOWED
    Nested-subagent Agent(...) type lists are ignored by Claude Code, so this hook is the
    real gate (refactor plan §6.2/§14.4). Stage 1 defines these workers.
EOF
exit 2
