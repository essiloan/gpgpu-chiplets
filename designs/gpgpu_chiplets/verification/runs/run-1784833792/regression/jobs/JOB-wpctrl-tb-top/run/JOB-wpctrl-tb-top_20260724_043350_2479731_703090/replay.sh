#!/usr/bin/env bash
set -o pipefail
# replay for job JOB-wpctrl-tb-top
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/jobs/JOB-wpctrl-tb-top/run/JOB-wpctrl-tb-top_20260724_043350_2479731_703090
/bin/bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/wrappers/JOB-wpctrl-tb-top.sh
rc=$?
echo "exit:$rc"
exit "$rc"
