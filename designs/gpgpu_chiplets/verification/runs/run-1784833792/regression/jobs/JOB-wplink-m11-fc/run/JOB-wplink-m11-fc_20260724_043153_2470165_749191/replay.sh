#!/usr/bin/env bash
set -o pipefail
# replay for job JOB-wplink-m11-fc
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/jobs/JOB-wplink-m11-fc/run/JOB-wplink-m11-fc_20260724_043153_2470165_749191
/bin/bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/wrappers/JOB-wplink-m11-fc.sh
rc=$?
echo "exit:$rc"
exit "$rc"
