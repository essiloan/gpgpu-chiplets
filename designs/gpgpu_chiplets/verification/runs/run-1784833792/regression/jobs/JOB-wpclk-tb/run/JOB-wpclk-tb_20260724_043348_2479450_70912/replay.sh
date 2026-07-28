#!/usr/bin/env bash
set -o pipefail
# replay for job JOB-wpclk-tb
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/jobs/JOB-wpclk-tb/run/JOB-wpclk-tb_20260724_043348_2479450_70912
/bin/bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/wrappers/JOB-wpclk-tb.sh
rc=$?
echo "exit:$rc"
exit "$rc"
