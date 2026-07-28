#!/usr/bin/env bash
set -o pipefail
# replay for job JOB-wpctrl-srcid
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/jobs/JOB-wpctrl-srcid/run/JOB-wpctrl-srcid_20260724_042539_2437667_836910
/bin/bash /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/regression/wrappers/JOB-wpctrl-srcid.sh
rc=$?
echo "exit:$rc"
exit "$rc"
