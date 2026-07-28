// file_list.f — WP-DRAM test package source list for Verilator.
// run_tag: run-1784956044 | rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)
// verif_candidate_id: VER-c31r3-run-1784956044
//
// COVERAGE-LIFT ROUND (supersedes run-1784950932 file_list):
//   M14/M15 DRAM source bytes are byte-identical between RTL-C-0030, RTL-C-0031
//   in run-1784950932, and the current rtl/dram/ tree (verified by diff:
//   controller_rc=0, blackbox_rc=0). Only M08 changed in C31 and WP-DRAM does
//   not bind M08.
//   This round adds 6 new directed tests for class-d corner cases
//   (simultaneous-expiry, multi-slot retirement, scrub-timer-edge,
//    write-completion-collision, backpressure, tag-wrap) to lift the M15 toggle
//   coverage from 16.2% toward the TIER_P 70% target (VR-OBL-D).
//   Mutation hooks (MUTATION_MM15_*) in dram_stack_blackbox.sv are exercised by
//   the mutation_selftest.py driver via Verilator +define.
//
// Frozen RTL DUT (READ-ONLY, from the sealed candidate tree — do NOT edit):
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/dram/dram_stack_controller.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/dram/dram_stack_blackbox.sv
// TB package + scoreboard + SVA + coverage + top (this package's src/):
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-DRAM/src/tb_wp_dram_pkg.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-DRAM/src/tb_wp_dram_scoreboard.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-DRAM/src/tb_wp_dram_sva.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-DRAM/src/tb_wp_dram.sv
