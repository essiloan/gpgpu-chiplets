#!/usr/bin/env bash
set -o pipefail
# replay for job build_endpoint
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_endpoint/runroot/build_endpoint_20260721_223721_2770308_423761
bash -c 'source /opt/rh/gcc-toolset-13/enable 2>/dev/null; exec /home/s8/.local/bin/verilator --binary --timing -Wno-fatal -Wno-ENUMVALUE -Wno-WIDTHEXPAND -Wno-UNOPTFLAT -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-DECLFILENAME -Wno-MULTIDRIVEN -Wno-INITIALDLY -Wno-PINMISSING -Wno-IMPLICIT -Wno-CASEINCOMPLETE -Wno-PINCONNECTEMPTY -Wno-ALWNEVER -CFLAGS -fcoroutines -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_endpoint/filelist.f --top-module tb_hipi_endpoint -Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_endpoint/obj --build-jobs 4 -o /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/_laneA_probe_1784644561/sim_endpoint/Vtb_hipi_endpoint'
rc=$?
echo "exit:$rc"
exit "$rc"
