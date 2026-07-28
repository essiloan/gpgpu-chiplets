#!/usr/bin/env bash
set -o pipefail
# replay for job build_ctrl
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_ctrl/runroot/build_ctrl_20260721_223728_2770827_669710
bash -c 'source /opt/rh/gcc-toolset-13/enable 2>/dev/null; exec /home/s8/.local/bin/verilator --binary --timing -Wno-fatal -Wno-ENUMVALUE -Wno-WIDTHEXPAND -Wno-UNOPTFLAT -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-DECLFILENAME -Wno-MULTIDRIVEN -Wno-INITIALDLY -Wno-PINMISSING -Wno-IMPLICIT -Wno-CASEINCOMPLETE -Wno-PINCONNECTEMPTY -Wno-ALWNEVER -CFLAGS -fcoroutines -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_ctrl/filelist.f --top-module tb_hipi_ctrl_cdc_bridge -Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_ctrl/obj --build-jobs 4 -o /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_ctrl/Vtb_hipi_ctrl_cdc_bridge'
rc=$?
echo "exit:$rc"
exit "$rc"
