#!/usr/bin/env bash
set -o pipefail
# replay for job wpsys-compile-vb03
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784845705/packages/WP-SYS/work/wpsys-compile-vb03_20260724_074002_3479662_226146
/home/s8/.local/bin/verilator --cc --build --exe --timing --coverage --public-flat-rw --no-assert -DVB3_VERILATOR_NO_SVA -CFLAGS -fcoroutines -CFLAGS -O2 -CFLAGS -j4 -Wno-WIDTH -Wno-UNOPTFLAT -Wno-CASEINCOMPLETE -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-PINMISSING --top-module tb_sys_harness -Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784845705/packages/WP-SYS/work/obj_dir -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784845705/packages/WP-SYS/work/tb_file_list.f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784845705/packages/WP-SYS/src/tb_sys_main.cpp /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784845705/packages/WP-SYS/src/e2e_tests.cpp
rc=$?
echo "exit:$rc"
exit "$rc"
