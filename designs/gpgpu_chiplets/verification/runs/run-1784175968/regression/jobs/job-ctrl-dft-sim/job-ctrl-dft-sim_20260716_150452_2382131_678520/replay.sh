#!/usr/bin/env bash
set -o pipefail
# replay for job job-ctrl-dft-sim
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-ctrl-dft-sim/job-ctrl-dft-sim_20260716_150452_2382131_678520
/home/s8/.local/bin/vvp /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CTRL/job_logs/sim_dft
rc=$?
echo "exit:$rc"
exit "$rc"
