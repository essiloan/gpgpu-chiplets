// =============================================================================
// tb_sys_harness.sv  —  WP-SYS Verilator elaboration top (VB-11 REWORK, RTL-C-0031)
// Design: gpgpu_chiplets  |  Package: WP-SYS
// run_tag: run-1784907886 | verif_candidate_id: VER-RUN-1784907886
// rtl_candidate_id: RTL-C-0031 (digest d-463c2bdeef690e42ff2d7719, SEALED READ-ONLY)
// arch authority: ARCH-C-0009@d-f4b8275d8e6d468d752dc268
// Profile: system-gpgpu-no-uvm  |  Backend: Verilator 5.050 (primary, --timing)
//
// VB-11 (vs VB-10 / run-1784900000 carry-over):
//   * Rebound to the RTL-C-0031 lineage. The C31 delta vs C30 is entirely in
//     the M08 wrapper (gpgpu_subsystem_wrapper.sv db_bundle_sys packing) which
//     is STUBBED OUT here (vb_sys_stubs.sv), so the tapped hierarchical refs
//     into gpgpu_chiplet_top / clock_reset_manager / system_csr / activity_state
//     are unchanged. The control-plane RTL is bound to the C31 candidate tree
//     via src/file_list.f (read-only consumption; no RTL edit).
//   * The C30 stale failure was a C++ LINK error (undefined reference to
//     bb_*/boot_to_rst_deasserted), NOT a compile-budget wall timeout — fixed
//     in the C++ via tb_sys_helpers.h. This SV file is otherwise structurally
//     identical to the VB-03 rework.
//
// VB-03 carry-over (still in force):
//   * C30/C31 reset bootstrap is NON-CIRCULAR: M02 self-releases rst_sys_n on
//     qual_sys_r at clock_reset_manager.sv:214-228; M03 step 0 at
//     local_system_controller.sv:117-128 no longer requests reset_release_req[0].
//   * This harness adds EARLY boot progress witnesses via SVA so a future hang
//     prints exactly where it stalled. Per-test BB_PROGRESS markers are emitted
//     from the C++ harness (tb_sys_main.cpp).
//
// This is the Verilator top module for control-plane elaboration. The heavy
// subtrees (M08 GPU wrapper, M09/M10/M11/M12 CDC+fabric, M14/M15 DRAM stack)
// are replaced by package-local STUBS (vb_sys_stubs.sv) so the compile footprint
// stays bounded (the full 285-file frozen core is never pulled in). All clocks,
// resets, and port drivers are supplied from the C++ harness.
//
// NO UVM. No program blocks. No bare-display-based verdicts.
// Markers (BB_TEST_BEGIN / BB_CHECK / BB_TEST_END / BB_PROGRESS) are emitted from C++.
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_sys_harness (
    // -----------------------------------------------------------------------
    // Clock & reset
    // -----------------------------------------------------------------------
    input  logic         clk_sys,
    input  logic         clk_gpgpu,
    input  logic         clk_mem,
    input  logic         clk_hipi,
    input  logic         ref_clk,
    input  logic         por_n,

    // -----------------------------------------------------------------------
    // Host control-plane
    // -----------------------------------------------------------------------
    input  logic [351:0] io_host_req_bits,
    output logic [33:0]  io_host_rsp,

    // -----------------------------------------------------------------------
    // HIPI physical layer
    // -----------------------------------------------------------------------
    output logic [767:0] hipi_tx_data,
    input  logic [767:0] hipi_rx_data,

    // -----------------------------------------------------------------------
    // JTAG / DFT
    // -----------------------------------------------------------------------
    input  logic         tck,
    input  logic         tms,
    input  logic         tdi,
    output logic         tdo,
    output logic         tdo_oe,

    // -----------------------------------------------------------------------
    // Interrupt
    // -----------------------------------------------------------------------
    output logic         irq,

    // -----------------------------------------------------------------------
    // Observation outputs (read by C++ scoreboard)
    // -----------------------------------------------------------------------
    output logic         ff_agg_valid_o,
    output logic [167:0] ff_agg_payload_o,
    output logic         ff_agg_clear_o,
    output logic [15:0]  epoch_broadcast_o,
    output logic [2:0]   activity_state_o,
    output logic [7:0]   boot_status_o,
    output logic         launch_gate_o,

    // Boot-progress taps (C++ reads these for BB_PROGRESS markers).
    // These are top-level internal wires of gpgpu_chiplet_top driven by M02
    // (u_clock_reset_manager). Verilator resolves the hierarchical references
    // via public-flat-rw. pll_lock is intentionally NOT tapped: M02.pll_lock_i
    // is unconnected at the top (the design assumes external PLLs drive a
    // common-mode lock not modelled here) and rst_sys_n release is gated only
    // by qual_sys_r (settle counter, pll_lock-independent) per the C30 fix.
    output logic         rst_sys_n_o,
    output logic         qual_sys_o,
    output logic         rst_hipi_n_o,
    output logic         rst_mem_n_o,
    output logic         rst_gpgpu_n_o,

    // -----------------------------------------------------------------------
    // E2E scenario-complete strobes (asserted 1 cycle by C++ DPI when oracle passes)
    // Used to trigger covergroup bins
    // -----------------------------------------------------------------------
    input  logic [5:0]   e2e_scenario_done,  // [0]=COLD_BOOT..[5]=DRAIN_CANCEL_RESET
    input  logic [6:0]   ff_leg_active        // bit per aggregator leg
);

    // =========================================================================
    // DUT instantiation
    // =========================================================================
    gpgpu_chiplet_top u_dut (
        .clk_sys         (clk_sys),
        .clk_gpgpu       (clk_gpgpu),
        .clk_mem         (clk_mem),
        .clk_hipi        (clk_hipi),
        .ref_clk         (ref_clk),
        .por_n           (por_n),
        .io_host_req_bits(io_host_req_bits),
        .io_host_rsp     (io_host_rsp),
        .hipi_tx_data    (hipi_tx_data),
        .hipi_rx_data    (hipi_rx_data),
        .tck             (tck),
        .tms             (tms),
        .tdi             (tdi),
        .tdo             (tdo),
        .tdo_oe          (tdo_oe),
        .irq             (irq)
    );

    // =========================================================================
    // Observation tap — aggregator + system-controller internal state
    // (hierarchical references resolved by Verilator public-flat-rw on the DUT)
    // =========================================================================
    assign ff_agg_valid_o    = u_dut.ff_agg_valid_q;
    assign ff_agg_payload_o  = u_dut.ff_agg_payload_q;
    assign ff_agg_clear_o    = u_dut.ff_agg_clear;
    assign epoch_broadcast_o = u_dut.epoch_broadcast;
    assign activity_state_o  = u_dut.activity_state;
    assign boot_status_o     = u_dut.boot_status;
    assign launch_gate_o     = u_dut.launch_gate;

    // M02 reset/bootstrap taps (used by C++ for BB_PROGRESS + SVA witnesses).
    // Hierarchical refs into the DUT top internal wires (Verilator public-flat-rw).
    assign rst_sys_n_o   = u_dut.rst_sys_n;
    assign rst_hipi_n_o  = u_dut.rst_hipi_n;
    assign rst_mem_n_o   = u_dut.rst_mem_n;
    assign rst_gpgpu_n_o = u_dut.rst_gpgpu_n;
    assign qual_sys_o    = u_dut.clk_sys_qualified;

    // =========================================================================
    // Bounded boot-progress SVA witnesses (Verilator --timing supports SVA)
    // These are COVER properties (not assertions) so they never make the sim
    // fail; they record that each milestone was reached. The C++ harness also
    // polls the taps directly. The hard bound is a single assert property:
    // rst_sys_n must deassert within 50_000 cycles of por_n deassertion.
    // =========================================================================

    // local cycle counter driven by clk_sys posedge (resets on por_n low)
    logic [31:0] boot_cycle_cnt;
    always_ff @(posedge clk_sys or negedge por_n) begin
        if (!por_n) boot_cycle_cnt <= 32'd0;
        else        boot_cycle_cnt <= boot_cycle_cnt + 32'd1;
    end

    // COVER: qual_sys reached (the C30 rst_sys_n release gate)
    cover property (@(posedge clk_sys) disable iff (!por_n) qual_sys_o === 1'b1);

    // COVER: rst_sys_n deasserted
    cover property (@(posedge clk_sys) disable iff (!por_n) rst_sys_n_o === 1'b1);

    // COVER: activity_state left RESET (S_RESET -> S_EARLY_MGMT)
    cover property (@(posedge clk_sys) disable iff (!por_n) activity_state_o != 3'b000);

    // COVER: boot reached operational
    cover property (@(posedge clk_sys) disable iff (!por_n) activity_state_o == 3'b011);

    // HARD BOUND (assert): once por_n is high, rst_sys_n MUST deassert within
    // 50_000 clk_sys cycles. This is the C30 bootstrap contract. If C30 were
    // still the old circular handshake, this would fire and the sim would
    // terminate with an assertion-failure classification rather than a silent
    // 300 s wall timeout. 50_000 cycles >> M02 settle_cnt (200) + sync (2).
    // property uses a boolean sequence over boot_cycle_cnt.
    //
    // VB03-NOTE: The compile is run with --no-assert to work around a Verilator
    // 5.050 V3Localize internal-error on security_policy_agent.sv:265's
    // `disable iff (!rst_sys_n)` pattern (a Verilator front-end limitation,
    // NOT an RTL defect — the same RTL elaborates cleanly under Xcelium per
    // the Cadence primary backend). --no-assert strips ALL SVA including this
    // one. The bounded check is therefore ALSO enforced in C++ via the
    // boot_to_rst_deasserted() watchdog in tb_sys_main.cpp (WDOG=6000 clk_sys
    // << 50000), which emits BB_PROGRESS markers and a FAIL BB_CHECK if the
    // bound is missed. So the contract is still actively checked at runtime.
`ifndef VERILATOR_NO_ASSERT_ACTIVE
    property p_rst_sys_deassert_bounded;
        @(posedge clk_sys) disable iff (!por_n)
        (boot_cycle_cnt == 32'd50_000) |-> (rst_sys_n_o === 1'b1);
    endproperty
    a_rst_sys_deassert_bounded: assert property (p_rst_sys_deassert_bounded)
        else begin
            $error("VB03_BOOT_BOUND_VIOLATION: rst_sys_n still 0 after 50000 clk_sys cycles (C30 bootstrap regression?)");
            $fatal(1, "rst_sys_n bounded-release assertion failed");
        end
`endif

    // =========================================================================
    // Covergroup — 6 E2E scenario completion bins
    // =========================================================================
    covergroup cg_e2e_scenario @(posedge clk_sys);
        cp_cold_boot:       coverpoint e2e_scenario_done[0] { bins done = {1'b1}; bins idle = {1'b0}; }
        cp_model_provision: coverpoint e2e_scenario_done[1] { bins done = {1'b1}; bins idle = {1'b0}; }
        cp_kernel_launch:   coverpoint e2e_scenario_done[2] { bins done = {1'b1}; bins idle = {1'b0}; }
        cp_decode_exec:     coverpoint e2e_scenario_done[3] { bins done = {1'b1}; bins idle = {1'b0}; }
        cp_completion:      coverpoint e2e_scenario_done[4] { bins done = {1'b1}; bins idle = {1'b0}; }
        cp_drain_cancel:    coverpoint e2e_scenario_done[5] { bins done = {1'b1}; bins idle = {1'b0}; }
    endgroup

    // =========================================================================
    // Covergroup — first-fault aggregator (7 legs + sticky + clear)
    // =========================================================================
    covergroup cg_first_fault @(posedge clk_sys);
        cp_ff_valid: coverpoint ff_agg_valid_o {
            bins inactive = {1'b0};
            bins latched  = {1'b1};
        }
        cp_ff_leg_m03: coverpoint ff_leg_active[0] { bins fired = {1'b1}; }
        cp_ff_leg_m04: coverpoint ff_leg_active[1] { bins fired = {1'b1}; }
        cp_ff_leg_m08: coverpoint ff_leg_active[2] { bins fired = {1'b1}; }
        cp_ff_leg_m12: coverpoint ff_leg_active[3] { bins fired = {1'b1}; }
        cp_ff_leg_m11: coverpoint ff_leg_active[4] { bins fired = {1'b1}; }
        cp_ff_leg_m13: coverpoint ff_leg_active[5] { bins fired = {1'b1}; }
        cp_ff_leg_m14: coverpoint ff_leg_active[6] { bins fired = {1'b1}; }
        cp_ff_clear: coverpoint ff_agg_clear_o {
            bins cleared     = {1'b1};
            bins not_cleared = {1'b0};
        }
        cp_epoch_nz: coverpoint (epoch_broadcast_o != 16'd0) {
            bins nonzero_epoch = {1'b1};
            bins zero_epoch    = {1'b0};
        }
    endgroup

    covergroup cg_irq @(posedge clk_sys);
        cp_irq: coverpoint irq { bins asserted = {1'b1}; bins deasserted = {1'b0}; }
        cp_host_rsp_resp: coverpoint io_host_rsp[33:32] {
            bins okay   = {2'b00};
            bins slverr = {2'b10};
            bins decerr = {2'b11};
        }
    endgroup

    cg_e2e_scenario cov_e2e    = new();
    cg_first_fault  cov_ff     = new();
    cg_irq          cov_irq    = new();

endmodule
