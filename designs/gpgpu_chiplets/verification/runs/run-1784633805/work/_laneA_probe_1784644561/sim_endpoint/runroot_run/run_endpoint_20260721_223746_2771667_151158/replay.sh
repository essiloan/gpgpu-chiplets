#!/usr/bin/env bash
set -o pipefail
# replay for job run_endpoint
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_endpoint/runroot_run/run_endpoint_20260721_223746_2771667_151158
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_endpoint/Vtb_hipi_endpoint
rc=$?
echo "exit:$rc"
exit "$rc"
