#!/usr/bin/env bash
set -o pipefail
# replay for job wpsys-vlt-lint-coldboot2
cd /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/self_test/wpsys-vlt-lint-coldboot2_20260724_033405_2140207_323282
/home/s8/.local/eda-tools/install/verilator/5.050/bin/verilator --lint-only -Wno-WIDTHEXPAND -Wno-UNOPTFLAT -Wno-UNUSEDPARAM -Wno-UNUSED -Wno-BLKANDNBLK -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL --top-module tb_e2e_cold_boot -I/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/src -f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/src/rtl_candidate_file_list.f /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/bind/sys_e2e_sva.sv /home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784833792/work/WP-SYS/e2e/tb_e2e_cold_boot.sv
rc=$?
echo "exit:$rc"
exit "$rc"
