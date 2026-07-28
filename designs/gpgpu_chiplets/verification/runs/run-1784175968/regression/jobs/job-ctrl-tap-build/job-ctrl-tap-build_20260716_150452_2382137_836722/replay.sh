#!/usr/bin/env bash
set -o pipefail
# replay for job job-ctrl-tap-build
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-ctrl-tap-build/job-ctrl-tap-build_20260716_150452_2382137_836722
/home/s8/.local/bin/vvp /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CTRL/job_logs/sim_tap
rc=$?
echo "exit:$rc"
exit "$rc"
