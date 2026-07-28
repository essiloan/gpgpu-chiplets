#!/usr/bin/env bash
set -o pipefail
# replay for job job-link-sim
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-link-sim/job-link-sim_20260716_150538_2383913_303520
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-LINK/obj_dir/tb_m11_lifecycle_fsm_sim
rc=$?
echo "exit:$rc"
exit "$rc"
