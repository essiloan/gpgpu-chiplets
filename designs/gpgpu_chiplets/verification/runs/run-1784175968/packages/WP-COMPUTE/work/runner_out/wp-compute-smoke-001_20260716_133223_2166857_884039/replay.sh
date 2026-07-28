#!/usr/bin/env bash
set -o pipefail
# replay for job wp-compute-smoke-001
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/work/runner_out/wp-compute-smoke-001_20260716_133223_2166857_884039
/home/s8/.local/bin/verilator --binary --timing -sv --top-module wp_compute_tb_top --Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/work/verilator_obj --coverage --assert -Wall -Wno-fatal -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN -Wno-UNDRIVEN -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM --exe /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/src/wp_compute_tb_main.cpp -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784175968/packages/WP-COMPUTE/src/wp_compute.f
rc=$?
echo "exit:$rc"
exit "$rc"
