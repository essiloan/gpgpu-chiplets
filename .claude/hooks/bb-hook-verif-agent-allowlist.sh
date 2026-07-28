#!/usr/bin/env bash
# bb-hook-verif-agent-allowlist.sh — PreToolUse on Agent. Dormant until Stage 1.
# The bba-guru-verification coordinator may ONLY spawn the 7 approved bba-verif-* workers.
# Two-layer activation (inherited from the corrected synthesis/PD spawn-policy pattern):
#   1. Dormant until Stage-1 worker files exist (bba-verif-*.md under .claude/agents/). If none
#      exist yet → exit 0 always (no-op for the legacy monolithic flow).
#   2. Spawn-TARGET scoping: even once workers exist, only `bba-verif-*` spawns are restricted to
#      the 7 allowlist names. A main-session / sibling-domain dispatch of Explore, general-purpose,
#      Plan, bba-architect, bba-guru-* etc. is self-evidently not a verif-worker spawn and MUST
#      pass (Claude Code PreToolUse hooks cannot see the parent agent, so an allowlist-only check
#      would fire on every Agent call — the bug the PD hook had before its fix).
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
tool_name="$(printf '%s' "$input" | ti_field tool_name)"
[ "$tool_name" = "Agent" ] || exit 0

# Layer 1 — dormant until Stage-1 worker agents actually exist.
_agents_dir="${CLAUDE_PROJECT_DIR:-$(project_root 2>/dev/null || pwd)}/.claude/agents"
if ! ls "$_agents_dir"/bba-verif-*.md >/dev/null 2>&1; then
  exit 0
fi

subagent_type="$(printf '%s' "$input" | ti_field subagent_type)"

# Layer 2 — spawn-target scoping. Only bba-verif-* spawns hit the allowlist.
case "$subagent_type" in
  bba-verif-*) : ;;
  *) exit 0 ;;
esac

ALLOWED="bba-verif-contract bba-verif-env bba-verif-test-author bba-verif-regression bba-verif-formal bba-verif-coverage bba-verif-release"
case " $ALLOWED " in
  *" $subagent_type "*) exit 0 ;;
esac

cat >&2 <<EOF
❌ AGENT SPAWN BLOCKED — non-approved verification worker
    requested subagent_type: ${subagent_type:-<empty>}

    bba-guru-verification may only spawn the 7 verification workers:
      $ALLOWED
    Nested-subagent Agent(...) type lists are ignored by Claude Code, so this hook is the
    real gate (verification refactor plan §9.3/§18.2). Stage 1 defines these workers.
EOF
exit 2
