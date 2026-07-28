#!/usr/bin/env bash
set -o pipefail
# replay for job job-compute-sim
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-compute-sim/job-compute-sim_20260716_150550_2384367_800277
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-compute-build/obj_dir/Vwp_compute_tb_top +verilator+coverage+file+/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-compute-sim/coverage.dat
rc=$?
echo "exit:$rc"
exit "$rc"
