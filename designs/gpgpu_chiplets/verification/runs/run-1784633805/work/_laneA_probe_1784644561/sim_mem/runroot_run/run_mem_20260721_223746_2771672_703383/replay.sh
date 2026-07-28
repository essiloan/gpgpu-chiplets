#!/usr/bin/env bash
set -o pipefail
# replay for job run_mem
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_mem/runroot_run/run_mem_20260721_223746_2771672_703383
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_mem/Vtb_hipi_mem_cdc_bridge
rc=$?
echo "exit:$rc"
exit "$rc"
