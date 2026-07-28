// WP-COMPUTE C31-bound coverage + functional + wide-stimulus scope (run-1784956044)
// DUT: REAL RTL M08 (gpgpu_subsystem_wrapper.sv) at RTL-C-0031 bytes
// GPU stub: behavioral stub (byte-identical to canonical run-1784950932 build)
// TBs (3):
//   - tb_wp_compute_cov.sv        (functional + coverage carrier; extended with
//                                  SEQ-14/15/16 wide-bus directed patterns +
//                                  8-pattern rdata responder phase cycle)
//   - tb_wp_compute.sv            (functional T5 SYS-079 wg_id guard, copied
//                                  from run-1784907886; run_tag updated)
//   - tb_wp_compute_wide_stimulus.sv (VR-OBL-C wide-bus directed oracle with
//                                     +define+MUTATE_WDATA_BIT=<n> hook)
// verif_candidate_id: RTL-C-0031@d-463c2bdeef690e42ff2d7719
// coverage_authority: ARCH-R-0005 (coverage_scope_contract v3.0-successor-C31-RTL-C-0031)
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784956044/packages/WP-COMPUTE/src/gpu_stub.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/gpgpu_subsystem_wrapper.sv
