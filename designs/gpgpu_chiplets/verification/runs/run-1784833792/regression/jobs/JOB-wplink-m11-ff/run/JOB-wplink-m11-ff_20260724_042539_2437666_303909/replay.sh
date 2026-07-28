#!/usr/bin/env bash
set -o pipefail
# replay for job JOB-wplink-m11-ff
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/jobs/JOB-wplink-m11-ff/run/JOB-wplink-m11-ff_20260724_042539_2437666_303909
/bin/bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/wrappers/JOB-wplink-m11-ff.sh
rc=$?
echo "exit:$rc"
exit "$rc"
