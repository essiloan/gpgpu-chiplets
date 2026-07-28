#!/usr/bin/env bash
set -o pipefail
# replay for job job-clk-cov-report
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/cov_report/job-clk-cov-report_20260716_150951_2392557_758080
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator_coverage --report summary /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/coverage.dat
rc=$?
echo "exit:$rc"
exit "$rc"
