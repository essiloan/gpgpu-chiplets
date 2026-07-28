#!/usr/bin/env bash
set -o pipefail
# replay for job run_ctrl
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_ctrl/rr_r4/run_ctrl_20260721_224215_2780398_834444
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_ctrl/Vtb_hipi_ctrl_cdc_bridge
rc=$?
echo "exit:$rc"
exit "$rc"
