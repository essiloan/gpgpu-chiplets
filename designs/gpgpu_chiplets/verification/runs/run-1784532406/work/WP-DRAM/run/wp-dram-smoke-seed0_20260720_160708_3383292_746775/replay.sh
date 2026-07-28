#!/usr/bin/env bash
set -o pipefail
# replay for job wp-dram-smoke-seed0
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/work/WP-DRAM/run/wp-dram-smoke-seed0_20260720_160708_3383292_746775
verilator --binary --timing -CFLAGS -fcoroutines --public-flat-rw -Wno-WIDTH -Wno-UNOPTFLAT -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-PINMISSING -Wno-DECLFILENAME -Wno-INITIALDLY -Wno-TIMESCALEMOD -Wno-UNOPTFLAT -Wno-ASSERTION -Wno-WIDTH --top-module tb_wp_dram_integ -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/work/WP-DRAM/run/work_smoke_seed0/file_list.f --Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/work/WP-DRAM/run/work_smoke_seed0/Vobj -o /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784532406/work/WP-DRAM/run/work_smoke_seed0/Vwp_dram_integ
rc=$?
echo "exit:$rc"
exit "$rc"
