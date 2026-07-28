// file_list.f — WP-DRAM test package source list for Verilator.
// run_tag: run-1784907886 | rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)
//
// C31 rebind note (supersedes run-1784845705/C30 file_list): the M14/M15 DRAM
// source bytes are byte-identical between RTL-C-0030 and RTL-C-0031 (verified
// by diff: controller_rc=0, blackbox_rc=0); only the M08 wrapper changed in
// C31 and WP-DRAM does not bind M08. The DUT paths are repointed at the C31
// sealed candidate tree; TB sources live under this package's src/.
// Frozen RTL DUT (READ-ONLY, from the sealed candidate tree — do NOT edit):
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/dram/dram_stack_controller.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/dram/dram_stack_blackbox.sv
// TB package + scoreboard + SVA + coverage + top (VB-03 corrected package):
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-DRAM/src/tb_wp_dram_pkg.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-DRAM/src/tb_wp_dram_scoreboard.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-DRAM/src/tb_wp_dram_sva.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-DRAM/src/tb_wp_dram.sv
