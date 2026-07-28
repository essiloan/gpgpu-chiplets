#!/usr/bin/env bash
set -o pipefail
# replay for job WP-CLK-smoke-build
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/work/WP-CLK-smoke-build_20260716_134247_2190333_528415
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --cc --binary --timing --assert --coverage -CFLAGS -fcoroutines --Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/work/obj_dir -Wall --Wno-UNUSED --Wno-UNDRIVEN --Wno-WIDTHEXPAND --Wno-WIDTHTRUNC --Wno-SYNCASYNCNET --Wno-MULTIDRIVEN --Wno-IMPORTSTAR --Wno-TIMESCALEMOD --Wno-INITIALDLY --sv -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/src/file_list.f --exe /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/src/clk_tb_main.cpp --top-module clk_tb_top
rc=$?
echo "exit:$rc"
exit "$rc"
