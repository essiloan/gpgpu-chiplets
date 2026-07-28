#!/usr/bin/env bash
set -o pipefail
# replay for job WP-SYS-COMPILE-RTL-C-0024
cd designs/gpgpu_chiplets/verification/runs/run-1784733702/WP-SYS-COMPILE-RTL-C-0024_20260723_000258_1829378_455793
bash -c 'source /opt/rh/gcc-toolset-13/enable && exec /home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --binary --timing -CFLAGS -fcoroutines -Wno-fatal --coverage-line --coverage-toggle --coverage-user -j 4 -Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-SYS/build --top-module tb_wp_sys_e2e -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784733702/work/WP-SYS/src/file_list.f -o vsys'
rc=$?
echo "exit:$rc"
exit "$rc"
