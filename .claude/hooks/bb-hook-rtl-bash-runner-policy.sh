#!/usr/bin/env bash
# bb-hook-rtl-bash-runner-policy.sh — PreToolUse on Bash.
# EDA lint/elab binaries must be driven through rtl_job_runner.py so the static worker gets a
# reproducible argv + captured evidence (bba-guru-rtl refactor plan §13.1). This hook is
# INTENTIONALLY NARROW: it blocks ONLY a direct, bare invocation of a raw EDA binary
# (jaspergold / xrun / slang / iverilog / verilator) that is NOT routed through
# rtl_job_runner.py. Everything else — python scripts, git, ls, grep, source env, bb-* skills,
# verilator_coverage, filenames that merely contain "xrun", etc. — passes untouched.
#
# It COMPLEMENTS (does not replace) bb-hook-rtl-write-scope.sh: that hook governs Write/Edit of
# RTL sources; this one governs Bash-launched EDA runs. Word-boundary anchors avoid false
# positives on substrings/paths.
. "$(dirname "$0")/lib/common.sh"

input="$(read_stdin_json)"
tool_name="$(printf '%s' "$input" | ti_field tool_name)"
[ "$tool_name" = "Bash" ] || exit 0

command="$(printf '%s' "$input" | ti_field command)"
[ -n "$command" ] || exit 0

# Already routed through the approved runner → always allow.
case "$command" in
  *rtl_job_runner.py*) exit 0 ;;
esac

# Detect a bare EDA binary at a command boundary. Anchored on (start | ; | & | |) + optional
# spaces before the token and (space | ; | & | | | end) after, so:
#   - "verilator_coverage" does NOT match "verilator" (trailing boundary requires non-word)
#   - a path/filename containing "xrun" (e.g. ./logs/xrun.log) does NOT match (leading boundary)
_bins='jaspergold|xrun|slang|iverilog|verilator'
if printf '%s' "$command" | grep -qE "(^|[;&|[:space:]])($_bins)([[:space:]]|;|&|\||$)"; then
  cat >&2 <<EOF
❌ BASH BLOCKED — raw EDA binary must route through rtl_job_runner.py
    command: $command

    Direct invocation of jaspergold / xrun / slang / iverilog / verilator is not allowed.
    The static worker must run them via the approved runner so argv + evidence are captured
    reproducibly:
      \$(cad_python) .claude/scripts/rtl_job_runner.py run --config <job.json>
    (bba-guru-rtl refactor plan §13.1 — this gate is intentionally narrow.)
EOF
  exit 2
fi
exit 0
