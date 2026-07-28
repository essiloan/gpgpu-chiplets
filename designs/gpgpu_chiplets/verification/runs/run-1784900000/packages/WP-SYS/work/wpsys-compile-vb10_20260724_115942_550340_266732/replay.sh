#!/usr/bin/env bash
set -o pipefail
# replay for job wpsys-compile-vb10
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS/work/wpsys-compile-vb10_20260724_115942_550340_266732
/home/s8/.local/bin/verilator --cc --build --exe --timing --coverage --public-flat-rw --no-assert --build-jobs 4 -DVB3_VERILATOR_NO_SVA -CFLAGS -fcoroutines -Wno-WIDTH -Wno-UNOPTFLAT -Wno-CASEINCOMPLETE -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-PINMISSING -Wno-fatal -Wno-TIMESCALEMOD -Wno-COVERIGN -Wno-UNSIGNED -Wno-CMPCONST -Wno-PINCONNECTEMPTY -Wno-IMPLICIT -Wno-LITENDIAN --top-module tb_sys_harness -Mdir /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS/work/obj_dir -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS/work/tb_file_list_minimal.f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS/src/tb_sys_main.cpp /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS/src/e2e_tests.cpp
rc=$?
echo "exit:$rc"
exit "$rc"
