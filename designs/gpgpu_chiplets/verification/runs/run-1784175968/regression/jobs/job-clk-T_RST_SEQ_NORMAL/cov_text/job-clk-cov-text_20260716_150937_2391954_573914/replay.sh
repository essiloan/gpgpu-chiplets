#!/usr/bin/env bash
set -o pipefail
# replay for job job-clk-cov-text
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/cov_text/job-clk-cov-text_20260716_150937_2391954_573914
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator_coverage --write-info-source-var /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-clk-T_RST_SEQ_NORMAL/coverage.dat
rc=$?
echo "exit:$rc"
exit "$rc"
