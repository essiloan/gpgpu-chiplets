#!/usr/bin/env bash
set -o pipefail
# replay for job job-compute-build
cd designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-compute-build/job-compute-build_20260716_145126_2362850_730089
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --binary --timing -CFLAGS -fcoroutines -sv --top-module wp_compute_tb_top --Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/regression/jobs/job-compute-build/obj_dir --coverage --assert -Wall -Wno-fatal -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN -Wno-UNDRIVEN -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM -Wno-PROCASSINIT -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC -Wno-DECLFILENAME --exe /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/src/wp_compute_tb_main.cpp -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/src/wp_compute.f
rc=$?
echo "exit:$rc"
exit "$rc"
