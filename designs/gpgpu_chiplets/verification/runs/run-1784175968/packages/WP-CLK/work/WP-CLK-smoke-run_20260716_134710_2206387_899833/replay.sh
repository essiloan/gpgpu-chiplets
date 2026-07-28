#!/usr/bin/env bash
set -o pipefail
# replay for job WP-CLK-smoke-run
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/work/WP-CLK-smoke-run_20260716_134710_2206387_899833
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/work/obj_dir/Vclk_tb_top +TEST=T_RST_SEQ_NORMAL +verilator+coverage+file+/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/work/coverage.dat
rc=$?
echo "exit:$rc"
exit "$rc"
