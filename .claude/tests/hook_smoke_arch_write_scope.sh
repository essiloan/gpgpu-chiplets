#!/usr/bin/env bash
# Ad-hoc smoke reproduction for the architecture write-scope hook (repo + design CWD).
set -u
HOOK="/home/s8/Babel/.claude/hooks/bb-hook-architect-write-scope.sh"
export CLAUDE_PROJECT_DIR="/home/s8/Babel"
RPT='{"tool_input":{"file_path":"/home/s8/Babel/designs/gpgpu_chiplets/architecture/reports/phase1_adjudication.json"}}'
MAS='{"tool_input":{"file_path":"/home/s8/Babel/designs/gpgpu_chiplets/mas/mas.json"}}'

echo "=== A: CWD=repo root, worker report path (expect exit 0) ==="
( cd /home/s8/Babel && printf '%s' "$RPT" | bash "$HOOK" >/dev/null 2>&1; echo "  exit=$?" )

echo "=== B: CWD=designs/gpgpu_chiplets, worker report path (was false-block; expect 0) ==="
( cd /home/s8/Babel/designs/gpgpu_chiplets && printf '%s' "$RPT" | bash "$HOOK" >/dev/null 2>&1; echo "  exit=$?" )

echo "=== C: CWD=design dir, canonical compat spec path (expect exit 2 = still blocked) ==="
( cd /home/s8/Babel/designs/gpgpu_chiplets && printf '%s' "$MAS" | bash "$HOOK" >/dev/null 2>&1; echo "  exit=$?" )

echo "=== shellcheck ==="
shellcheck -x "$HOOK" && echo "  shellcheck clean"
