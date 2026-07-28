#!/usr/bin/env bash
set -o pipefail
# replay for job job-sys-build
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-sys-build/job-sys-build_20260716_145405_2368620_870847
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --cc --exe --build --build-jobs 8 --top-module tb_sys_harness --coverage --Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-sys-build/obj_dir -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-sys-build/file_list_abs.f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-SYS/src/tb_sys_harness.sv /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-SYS/src/tb_sys_main.cpp /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-SYS/src/e2e_tests.cpp --Wall --Wno-UNOPTFLAT --Wno-MULTIDRIVEN --Wno-WIDTHEXPAND --Wno-WIDTHTRUNC --Wno-SYMRSVDWORD --Wno-PINCONNECTEMPTY --Wno-UNUSEDSIGNAL --Wno-TIMESCALEMOD --Wno-UNUSEDPARAM --Wno-COVERIGN --Wno-VARHIDDEN --Wno-SYNCASYNCNET --Wno-UNSIGNED --Wno-DECLFILENAME --Wno-UNDRIVEN --Wno-CMPCONST --Wno-fatal
rc=$?
echo "exit:$rc"
exit "$rc"
