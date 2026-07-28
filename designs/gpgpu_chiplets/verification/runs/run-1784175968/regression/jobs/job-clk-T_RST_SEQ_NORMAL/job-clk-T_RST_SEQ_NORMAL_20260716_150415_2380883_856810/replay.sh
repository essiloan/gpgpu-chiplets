#!/usr/bin/env bash
set -o pipefail
# replay for job job-clk-T_RST_SEQ_NORMAL
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/job-clk-T_RST_SEQ_NORMAL_20260716_150415_2380883_856810
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/work/obj_dir/Vclk_tb_top +TEST=T_RST_SEQ_NORMAL +verilator+coverage+file+/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/coverage.dat
rc=$?
echo "exit:$rc"
exit "$rc"
