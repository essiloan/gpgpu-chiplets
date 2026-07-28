#!/usr/bin/env bash
set -o pipefail
# replay for job job-dram-sim
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-dram-sim/job-dram-sim_20260716_150525_2383308_206759
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-DRAM/work/obj_dir/Vtb_dram_top +verilator+coverage+file+/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-dram-sim/coverage.dat
rc=$?
echo "exit:$rc"
exit "$rc"
