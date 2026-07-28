#!/usr/bin/env bash
set -o pipefail
# replay for job WP-CLK-smoke-build
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/work/WP-CLK-smoke-build_20260716_131725_2111760_853836
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --cc --binary --Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/work/obj_dir --timing -Wall --Wno-UNUSED --Wno-UNDRIVEN --Wno-WIDTHEXPAND --Wno-WIDTHTRUNC --Wno-SYNCASYNCNET --sv -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/src/file_list.f --exe /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-CLK/src/clk_tb_main.cpp --top-module clk_tb_top
rc=$?
echo "exit:$rc"
exit "$rc"
