#!/usr/bin/env bash
set -o pipefail
# replay for job WP-COMPUTE-random-compile
cd designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/run/random_wd/WP-COMPUTE-random-compile_20260721_211227_2588263_599402
bash -c 'source /opt/rh/gcc-toolset-13/enable 2>/dev/null; /home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --binary --timing -CFLAGS -fcoroutines -CFLAGS -std=c++20 -Wall -Wno-fatal -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/src/file_list.f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/src/tb_wp_compute_random.sv --top-module tb_wp_compute_random -Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/run/obj_random --build-jobs 4 && /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/run/obj_random/Vtb_wp_compute_random +seed=3235831860'
rc=$?
echo "exit:$rc"
exit "$rc"
