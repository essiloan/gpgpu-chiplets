#!/usr/bin/env bash
set -o pipefail
# replay for job wpsys-vlt-lint-smoke
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/self_test/wpsys-vlt-lint-smoke_20260724_032821_2091563_924356
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --lint-only -Wall --top-module tb_e2e_cold_boot -I/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/src --bbox-sys -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/src/rtl_candidate_file_list.f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/src/tb_sys_pkg.svh /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/src/sys_dut_bind.svh /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/bind/sys_e2e_sva.sv /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/e2e/tb_e2e_cold_boot.sv
rc=$?
echo "exit:$rc"
exit "$rc"
