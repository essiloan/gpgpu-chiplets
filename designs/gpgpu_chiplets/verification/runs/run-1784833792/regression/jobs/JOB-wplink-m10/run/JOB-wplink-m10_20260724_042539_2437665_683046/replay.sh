#!/usr/bin/env bash
set -o pipefail
# replay for job JOB-wplink-m10
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/jobs/JOB-wplink-m10/run/JOB-wplink-m10_20260724_042539_2437665_683046
/bin/bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/wrappers/JOB-wplink-m10.sh
rc=$?
echo "exit:$rc"
exit "$rc"
