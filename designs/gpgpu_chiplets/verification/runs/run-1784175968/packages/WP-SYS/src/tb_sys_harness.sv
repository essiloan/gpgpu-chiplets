// =============================================================================
// tb_sys_harness.sv  —  WP-SYS Verilator elaboration top
// Design: gpgpu_chiplets  |  Package: WP-SYS
// verif_candidate_id: VER-C-7B25057F1306 | run_tag: run-1784175968
// Profile: system-gpgpu-no-uvm  |  Backend: Verilator 5.050 (primary)
//
// This is the Verilator top module for full-chip elaboration.
// All clocks, resets, and port drivers are supplied from the C++ harness
// (tb_sys_main.cpp) via the generated V-model port interface.
//
// NO UVM. No program blocks. No bare-display-based verdicts.
// Markers (BB_TEST_BEGIN / BB_CHECK / BB_TEST_END) are emitted from C++.
//
// Coverage (consumed by Verilator structural coverage):
//   cg_e2e_scenario  — 6 E2E scenario-complete bins sampled on clk_sys posedge
//   cg_first_fault   — first-fault aggregator legsel + valid + clear bins
//
// Requirements: SYS-001 007 008 015 018 023 024 025 027 028 029 030 033 034
//               037 041 046 048 054 055 061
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
    // =========================================================================
    assign ff_agg_valid_o    = u_dut.ff_agg_valid_q;
    assign ff_agg_payload_o  = u_dut.ff_agg_payload_q;
    assign ff_agg_clear_o    = u_dut.ff_agg_clear;
    assign epoch_broadcast_o = u_dut.epoch_broadcast;
    assign activity_state_o  = u_dut.activity_state;
    assign boot_status_o     = u_dut.boot_status;
    assign launch_gate_o     = u_dut.launch_gate;

    // =========================================================================
    // Covergroup — 6 E2E scenario completion bins
    // Sampled on clk_sys posedge; each bin hit when the strobe fires.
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
        // Valid: did the sticky latch ever fire?
        cp_ff_valid: coverpoint ff_agg_valid_o {
            bins inactive = {1'b0};
            bins latched  = {1'b1};
        }
        // Which leg was first to fire? (7 one-hot bins + no-leg)
        cp_ff_leg_m03: coverpoint ff_leg_active[0] { bins fired = {1'b1}; }
        cp_ff_leg_m04: coverpoint ff_leg_active[1] { bins fired = {1'b1}; }
        cp_ff_leg_m08: coverpoint ff_leg_active[2] { bins fired = {1'b1}; }
        cp_ff_leg_m12: coverpoint ff_leg_active[3] { bins fired = {1'b1}; }
        cp_ff_leg_m11: coverpoint ff_leg_active[4] { bins fired = {1'b1}; }
        cp_ff_leg_m13: coverpoint ff_leg_active[5] { bins fired = {1'b1}; }
        cp_ff_leg_m14: coverpoint ff_leg_active[6] { bins fired = {1'b1}; }
        // Clear: software-ack path exercised
        cp_ff_clear: coverpoint ff_agg_clear_o {
            bins cleared     = {1'b1};
            bins not_cleared = {1'b0};
        }
        // Epoch non-zero at time of fault capture
        cp_epoch_nz: coverpoint (epoch_broadcast_o != 16'd0) {
            bins nonzero_epoch = {1'b1};
            bins zero_epoch    = {1'b0};
        }
    endgroup

    // =========================================================================
    // IRQ coverage
    // =========================================================================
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
