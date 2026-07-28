#!/usr/bin/env bash
# bb-hook-verif-bash-runner-policy.sh — PreToolUse on Bash.
# Verification EDA runs must go through the verification spine (scheduler.py / job_runner.py /
# probe_capabilities.py) so every simulation/proof gets a reproducible argv + captured evidence
# (verification refactor plan §4.15: hooks are policy + fail-closed checks; the deterministic
# scripts are the only fact source). This hook is INTENTIONALLY NARROW: it blocks ONLY a direct,
# bare invocation of a raw EDA binary that is NOT routed through an approved spine runner.
#
# It is the verif sibling of bb-hook-rtl-bash-runner-policy.sh and reuses that hook's careful
# word-boundary anchoring (NOT the architect hook's broad substring match). It COMPLEMENTS
# bb-hook-verif-write-scope.sh: that hook governs Write/Edit of verification artifacts, this one
# governs Bash-launched EDA runs, because Bash can otherwise bypass Write/Edit entirely.
#
# Deliberately NOT blocked (documented false-positive avoidance):
#   * verilator_coverage           — trailing boundary requires a non-word char after the token
#   * ./logs/xrun.log, grep xrun   — leading boundary requires start/;/&/|/space before the token
#   * any python script, git, ls, grep, source env, bb-* skill invocation
#   * anything already routed through scheduler.py / job_runner.py / rtl_job_runner.py /
#     probe_capabilities.py
#
# HV-HARNESS-SWEEP-01 (O2): this hook was documented in doc/cadence_harness/cadence-harness-guide.md
# but did not exist on disk and was not registered in settings.json, so verification workers ran
# without the raw-EDA-binary gate that RTL workers have.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
tool_name="$(printf '%s' "$input" | ti_field tool_name)"
[ "$tool_name" = "Bash" ] || exit 0

command="$(printf '%s' "$input" | ti_field command)"
[ -n "$command" ] || exit 0

# Already routed through an approved verification-spine runner → always allow.
case "$command" in
  *scheduler.py*|*job_runner.py*|*probe_capabilities.py*) exit 0 ;;
esac

# Detect a bare EDA binary at a command boundary. Anchored on (start | ; | & | | | space) before
# the token and (space | ; | & | | | end) after it, so substrings and path components never match.
# `jg` is JasperGold's short launcher; `vvp` is the Icarus runtime.
_bins='xrun|jaspergold|jg|verilator|iverilog|vvp'
if printf '%s' "$command" | grep -qE "(^|[;&|[:space:]])($_bins)([[:space:]]|;|&|\||$)"; then
  cat >&2 <<EOF
❌ BASH BLOCKED — raw EDA binary must route through the verification spine
    command: $command

    Direct invocation of xrun / jaspergold / jg / verilator / iverilog / vvp is not allowed
    for a verification worker. Route it through an approved runner so argv + evidence are
    captured reproducibly:
      \$(cad_python) .claude/scripts/verification/scheduler.py ...
      \$(cad_python) .claude/scripts/rtl_job_runner.py run --config <job.json>
      \$(cad_python) .claude/scripts/verification/probe_capabilities.py ...
    (verification refactor plan §4.15 — this gate is intentionally narrow: verilator_coverage,
    paths containing "xrun", and python scripts all pass untouched.)
EOF
  exit 2
fi
exit 0
