#!/usr/bin/env bash
set -o pipefail
# replay for job job-ctrl-csr-build
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-ctrl-csr-build/job-ctrl-csr-build_20260716_150452_2382134_127196
/home/s8/.local/bin/vvp /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CTRL/job_logs/sim_csr
rc=$?
echo "exit:$rc"
exit "$rc"
