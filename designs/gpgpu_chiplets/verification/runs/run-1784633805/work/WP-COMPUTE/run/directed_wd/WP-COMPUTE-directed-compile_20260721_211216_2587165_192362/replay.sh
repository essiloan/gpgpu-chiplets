#!/usr/bin/env bash
set -o pipefail
# replay for job WP-COMPUTE-directed-compile
cd designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/run/directed_wd/WP-COMPUTE-directed-compile_20260721_211216_2587165_192362
bash -c 'source /opt/rh/gcc-toolset-13/enable 2>/dev/null; /home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --binary --timing -CFLAGS -fcoroutines -CFLAGS -std=c++20 -Wall -Wno-fatal -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/src/file_list.f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/src/tb_wp_compute_directed.sv --top-module tb_wp_compute_directed -Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/run/obj_directed --build-jobs 4 && /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784633805/work/WP-COMPUTE/run/obj_directed/Vtb_wp_compute_directed'
rc=$?
echo "exit:$rc"
exit "$rc"
