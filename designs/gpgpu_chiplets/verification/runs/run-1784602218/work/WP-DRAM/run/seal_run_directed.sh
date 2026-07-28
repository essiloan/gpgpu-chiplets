#!/bin/bash
# seal_run_directed.sh — RTL-C-0019 SEAL GATE directed-scenario driver.
# Runs each directed scenario via wp_dram_build.sh and reports per-scenario
# PASS/FAIL from the BB_TEST_END verdict. Each scenario gets its own job_id.
set -uo pipefail
WP_RUN=/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/work/WP-DRAM/run
LOG_BASE=/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784602218/work/WP-DRAM/log/seal_directed
mkdir -p "${LOG_BASE}"

# Args: scenario mode
SCEN="${1:-}"
MUTATION="${2:-none}"
CAND_LABEL="${3:-RTL-C-0019}"
if [[ -z "${SCEN}" ]]; then
    echo "Usage: $0 <SCENARIO> [MUTATION] [CAND_LABEL]"
    exit 2
fi
JOB_ID="seal_${SCEN}_${MUTATION}_${CAND_LABEL}"
JOB_FILE="${LOG_BASE}/job_${JOB_ID}.json"
cat > "${JOB_FILE}" <<EOF
{
  "job_id": "${JOB_ID}",
  "command": "CAND_LABEL=${CAND_LABEL} ${WP_RUN}/wp_dram_build.sh ${SCEN} ${MUTATION}",
  "shell": true,
  "cwd": "${WP_RUN}",
  "timeout_s": 1800,
  "env": {},
  "declared_typed_status": "unknown",
  "log_dir": "${LOG_BASE}",
  "expect_rc": 0
}
EOF
exec /home/s8/Babel/.venv/bin/python /home/s8/Babel/.claude/scripts/rtl_job_runner.py run --config "${JOB_FILE}"
