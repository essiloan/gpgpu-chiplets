#!/usr/bin/env bash
set -o pipefail
# replay for job job-clk-cov-summary
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/cov_summary/job-clk-cov-summary_20260716_150909_2390964_42700
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator_coverage --annotate-all --write-info /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/cov_summary/cov.info /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/coverage.dat
rc=$?
echo "exit:$rc"
exit "$rc"
