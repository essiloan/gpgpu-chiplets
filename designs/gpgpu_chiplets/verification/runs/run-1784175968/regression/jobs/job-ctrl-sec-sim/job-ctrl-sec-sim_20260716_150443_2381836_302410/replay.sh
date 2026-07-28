#!/usr/bin/env bash
set -o pipefail
# replay for job job-ctrl-sec-sim
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-ctrl-sec-sim/job-ctrl-sec-sim_20260716_150443_2381836_302410
/home/s8/.local/bin/vvp /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CTRL/job_logs/sim_sec
rc=$?
echo "exit:$rc"
exit "$rc"
