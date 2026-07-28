#!/usr/bin/env bash
# bb-hook-synthesis-agent-allowlist.sh — PreToolUse on Agent. Dormant until Stage 1.
# The bba-guru-synthesis coordinator may ONLY spawn the 8 approved synth closure-owner workers
# (Stage 1). Two-layer activation (both inherited from the corrected PD spawn-policy pattern):
#   1. Dormant until Stage-1 worker files exist (bba-synth-*.md under .claude/agents/). Stage 0
#      has none → exit 0 always. No-op for the legacy monolithic flow.
#   2. Spawn-TARGET scoping: even once workers exist, only `bba-synth-*` spawns are restricted to
#      the 8 allowlist names. A main-session / sibling-domain dispatch of Explore, general-
#      purpose, Plan, bba-architect, bba-guru-* etc. is self-evidently not a synth-worker spawn
#      and MUST pass (Claude Code PreToolUse hooks cannot see the parent agent, so an allowlist-
#      only check would fire on every Agent call — the bug the PD hook had before its fix).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
tool_name="$(printf '%s' "$input" | ti_field tool_name)"
[ "$tool_name" = "Agent" ] || exit 0

# Layer 1 — dormant until Stage-1 worker agents actually exist.
_agents_dir="${CLAUDE_PROJECT_DIR:-$(project_root 2>/dev/null || pwd)}/.claude/agents"
if ! ls "$_agents_dir"/bba-synth-*.md >/dev/null 2>&1; then
  exit 0
fi

subagent_type="$(printf '%s' "$input" | ti_field subagent_type)"

# Layer 2 — spawn-target scoping. Only bba-synth-* spawns hit the allowlist.
case "$subagent_type" in
  bba-synth-*) : ;;
  *) exit 0 ;;
esac

ALLOWED="bba-synth-constraints bba-synth-cdc bba-synth-implementation bba-synth-dft bba-synth-equivalence bba-synth-timing bba-synth-power bba-synth-release"
case " $ALLOWED " in
  *" $subagent_type "*) exit 0 ;;
esac

cat >&2 <<EOF
❌ AGENT SPAWN BLOCKED — non-approved synthesis worker
    requested subagent_type: ${subagent_type:-<empty>}

    bba-guru-synthesis may only spawn the 8 synth closure owners:
      $ALLOWED
    Nested-subagent Agent(...) type lists are ignored by Claude Code, so this hook is the
    real gate (synthesis refactor plan §6.1/§14.11). Stage 1 defines these workers.
EOF
exit 2
