// =============================================================================
// tb_file_list_minimal.f  —  WP-SYS SCOPED Verilator file list (VB-10 fix)
// Design: gpgpu_chiplets  |  Package: WP-SYS
// run_tag: run-1784900000   rtl_candidate_id: RTL-C-0030 (SEALED READ-ONLY)
//
// VB-10 compile-budget fix vs run-1784845705:
//   * The prior run compiled the FULL frozen GPGPU core (285 files) via the
//     canonical rtl/file_list.f, producing 1728 .cpp TUs and exhausting the
//     1800s wall budget at 268/1728 (15.5%). WP-SYS taps only top-level
//     internal wires (u_dut.activity_state, u_dut.rst_sys_n, u_dut.ff_agg_*,
//     u_dut.epoch_broadcast, u_dut.boot_status, u_dut.launch_gate) — all of
//     which live in gpgpu_chiplet_top itself or its ctrl/dft/mgmt children.
//   * This MINIMAL list substitutes the heavy subtrees with package-local
//     STUBS (vb_sys_stubs.sv) whose outputs are tied to 0. The stubs appear
//     FIRST so Verilator picks them over the real (frozen) definitions. The
//     real frozen RTL files are byte-identical on disk; this file list simply
//     does NOT include them. No RTL is modified.
//   * Stubs: gpgpu_subsystem_wrapper (M08, drops the 285-file GPU core),
//     dram_stack_controller + dram_stack_blackbox (M14/M15), hipi_endpoint
//     (M11), hipi_mem_cdc_bridge (M12), gpgpu_mem_cdc_bridge (M09),
//     axi_mem_fabric_2m1s (M10).
//   * KEPT REAL: M01 top + inline aggregator, M02 clock_reset_manager,
//     M03 local_system_controller, M04 security_policy_agent (VB03-filtered
//     for SVA skip), M05 system_csr, M06 ctrl_ingress_mux, M07
//     axil_ctrl_fabric_1m2s, M13 hipi_ctrl_cdc_bridge (also defines
//     cbb_req_ack_sync inline — must stay real for the CDC CBB), M16
//     jtag_tap_debug_gateway, M17 dft_scan_mbist_controller, M18
//     multidie_stack_test_wrapper, and the cbb/rtl CBB primitives.
//
// Ordering rule: stubs FIRST, then CBB primitives, then control-plane RTL,
// then top, then the TB harness last.
// =============================================================================

// --- STUBS (package-local; outputs tied to 0; win over real definitions) ---
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS/src/vb_sys_stubs.sv

// --- CBB primitives (read-only reuse) ---
/home/s8/Babel/designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv

// --- ctrl (M01-M09/M13 control plane; stubbed modules excluded) ---
/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/axil_ctrl_fabric_1m2s.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/clock_reset_manager.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/ctrl_ingress_mux.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/local_system_controller.sv
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS/work/security_policy_agent_vb3filtered.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/ctrl/system_csr.sv

// --- dft (M17/M18 DFT controllers) ---
/home/s8/Babel/designs/gpgpu_chiplets/rtl/dft/dft_scan_mbist_controller.sv
/home/s8/Babel/designs/gpgpu_chiplets/rtl/dft/multidie_stack_test_wrapper.sv

// --- mgmt (M16 JTAG TAP) ---
/home/s8/Babel/designs/gpgpu_chiplets/rtl/mgmt/jtag_tap_debug_gateway.sv

// --- top (chiplet top integration + inline first-fault aggregator) ---
/home/s8/Babel/designs/gpgpu_chiplets/rtl/top/gpgpu_chiplet_top.sv

// --- TB harness (Verilator top module) ---
/home/s8/Babel/designs/gpgpu_chiplets/verification/runs/run-1784900000/packages/WP-SYS/src/tb_sys_harness.sv
