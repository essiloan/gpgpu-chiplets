// =============================================================================
// file_list.f  —  WP-SYS SCOPED Verilator file list (VB-11, RTL-C-0031)
// Design: gpgpu_chiplets  |  Package: WP-SYS
// run_tag: run-1784907886   rtl_candidate_id: RTL-C-0031 (d-463c2bdeef690e42ff2d7719)
//
// VB-11 scope-reduction strategy (carries VB-10 forward, bound to C31):
//   The full frozen GPGPU core (rtl/gpgpu/**, 285 files) is NEVER pulled in.
//   WP-SYS taps only top-level + control-plane internal wires
//   (u_dut.activity_state, u_dut.rst_sys_n, u_dut.ff_agg_*, u_dut.epoch_broadcast,
//    u_dut.boot_status, u_dut.launch_gate, u_dut.clk_sys_qualified) — all of which
//   live in gpgpu_chiplet_top itself or its ctrl/dft/mgmt children. The heavy
//   subtrees are replaced by package-local STUBS (vb_sys_stubs.sv, outputs tied
//   to 0) that appear FIRST so Verilator resolves the stub definitions. The real
//   frozen RTL files are byte-identical on disk; this list simply does NOT
//   include them. No RTL is modified.
//
//   Stubs (in vb_sys_stubs.sv): gpgpu_subsystem_wrapper (M08, drops the 285-file
//   GPU core), dram_stack_controller + dram_stack_blackbox (M14/M15), hipi_endpoint
//   (M11), hipi_mem_cdc_bridge (M12), gpgpu_mem_cdc_bridge (M09),
//   axi_mem_fabric_2m1s (M10).
//
//   KEPT REAL (C31 candidate tree, read-only): M01 top + inline first-fault
//   aggregator, M02 clock_reset_manager, M03 local_system_controller, M04
//   security_policy_agent (VB03-filtered for SVA skip at runtime), M05 system_csr,
//   M06 ctrl_ingress_mux, M07 axil_ctrl_fabric_1m2s, M13 hipi_ctrl_cdc_bridge,
//   M16 jtag_tap_debug_gateway, M17 dft_scan_mbist_controller, M18
//   multidie_stack_test_wrapper, and the cbb/rtl CBB primitives.
//
//   The C31 delta vs C30 lives entirely in gpgpu_subsystem_wrapper.sv (M08),
//   which is STUBBED here — so this WP does not directly exercise the C31 fix
//   (that is WP-COMPUTE's job, which binds the real M08 wrapper). WP-SYS
//   exercises the control-plane + 6 E2E flows that ride on top of it; the M08
//   stub provides the fail-closed tie-off the control plane needs to elaborate.
//
// Ordering rule: stubs FIRST, then CBB primitives, then control-plane RTL
// (filtered M04 from the work dir), then top, then the TB harness last.
// =============================================================================

// --- STUBS (package-local; outputs tied to 0; win over real definitions) ---
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-SYS/src/vb_sys_stubs.sv

// --- CBB primitives (read-only reuse) ---
/home/s8/Babel/designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv

// --- ctrl (M01-M07/M13 control plane; stubbed modules excluded) ---
// C31 candidate tree (read-only consumption; exact C31 bytes).
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/axil_ctrl_fabric_1m2s.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/clock_reset_manager.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/ctrl_ingress_mux.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/local_system_controller.sv
// M04 security_policy_agent: VB03-filtered copy (assert properties wrapped in
// `ifndef VB3_VERILATOR_NO_SVA) generated into the build dir by wpsys_driver.py
// at compile time so the Verilator 5.050 V3Localize front-end limitation on
// `disable iff (!rst_sys_n)` does not abort elaboration. The original C31 file
// is byte-identical and untouched. The driver generates the filtered copy to
// the path below BEFORE invoking the compiler; this line references it
// directly so no runtime substitution is needed.
+define+VB3_VERILATOR_NO_SVA
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-SYS/build/security_policy_agent_vb3filtered.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/ctrl/system_csr.sv

// --- dft (M17/M18 DFT controllers) ---
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/dft/dft_scan_mbist_controller.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/dft/multidie_stack_test_wrapper.sv

// --- mgmt (M16 JTAG TAP) ---
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/mgmt/jtag_tap_debug_gateway.sv

// --- top (chiplet top integration + inline first-fault aggregator) ---
/home/s8/Babel/designs/gpgpu_chiplets/rtl/candidates/RTL-C-0031/src/rtl/top/gpgpu_chiplet_top.sv

// --- TB harness (Verilator top module) ---
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784907886/packages/WP-SYS/src/tb_sys_harness.sv
