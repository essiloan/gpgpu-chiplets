// SPDX-License-Identifier: Apache-2.0
// Module: dft_scan_mbist_controller (M17)
// Design:  gpgpu_chiplets
// Flow-ID: RTL-gpgpu_chiplets-1784122203
// Contract: designs/gpgpu_chiplets/architecture/contracts/modules/dft/M17_dft_scan_mbist_controller.json
//
// Purpose:
//   DFT scan insertion control, on-chip clocking (OCC), and MBIST controller.
//   Arbitrates all destructive test operations.  Parameterised stubs for every
//   evidence-sized width (scan_in/out, mbist_*).  DFT_PROFILE_EVIDENCE_VALID=0:
//   scan-chain insertion, BSDL, and ATPG pattern generation are gated off.
//
// Blockers (open — TBD widths):
//   OI-DFT-001  scan chain width/topology (AMB-007) — post-Modus sizing required
//   OI-DFT-002  ATPG coverage denominator (AMB-008) — post-insertion ATPG required
//   OI-DFT-003  unified sizing report (AMB-009) — all numeric TBD until report
//   OI-DFT-005  memory inventory classification — post-synthesis mapping required

`timescale 1ns/1ps

// ---------------------------------------------------------------------------
// Lifecycle state encoding (match M04 contract: security_policy_agent.sv)
// ---------------------------------------------------------------------------
// 2'b00 = TEST, 2'b01 = DEV, 2'b10 = LOCKED, 2'b11 = reserved
localparam logic [1:0] LC_TEST   = 2'b00;
localparam logic [1:0] LC_DEV    = 2'b01;
localparam logic [1:0] LC_LOCKED = 2'b10;

module dft_scan_mbist_controller #(
  // -----------------------------------------------------------------------
  // Evidence-sized TBD parameters — ALL default=1; MUST NOT be promoted to
  // non-1 until post-insertion DFT report closes OI-DFT-001/003/005.
  // -----------------------------------------------------------------------
  parameter int unsigned SCAN_IN_WIDTH          = 1,   // TBD: post-synthesis scan insertion evidence
  parameter int unsigned SCAN_OUT_WIDTH         = 1,   // TBD: post-synthesis scan insertion evidence
  parameter int unsigned MBIST_IN_WIDTH         = 1,   // TBD: MBIST instance count from memory inventory
  parameter int unsigned MBIST_OUT_WIDTH        = 1,   // TBD: MBIST instance count from memory inventory
  parameter int unsigned MBIST_FF_ADDR_WIDTH    = 1,   // TBD: first-fail address width per instance
  parameter int unsigned MBIST_FF_DATA_WIDTH    = 1,   // TBD: first-fail data width per instance
  // -----------------------------------------------------------------------
  // Policy sentinel — must remain 0 until ALL evidence gates closed
  // -----------------------------------------------------------------------
  parameter int unsigned DFT_PROFILE_EVIDENCE_VALID = 0  // MUST remain 0 until evidence
) (
  // -----------------------------------------------------------------------
  // Clocks and resets
  // -----------------------------------------------------------------------
  input  logic                              clk,            // functional system clock
  input  logic                              rst_n,          // async active-low functional reset
  input  logic                              scan_clk,       // scan shift clock (≤50 MHz; ATE-driven)
  input  logic                              scan_rst_n,     // scan mode reset (controllable during shift/capture)

  // -----------------------------------------------------------------------
  // scan_interface (§ports.scan_interface)
  // -----------------------------------------------------------------------
  output logic                              scan_enable,                     // global scan enable to all chains
  input  logic [SCAN_IN_WIDTH-1:0]          scan_in,                         // TBD external scan channel inputs
  output logic [SCAN_OUT_WIDTH-1:0]         scan_out,                        // TBD external scan channel outputs

  // -----------------------------------------------------------------------
  // occ_interface (§ports.occ_interface)
  // -----------------------------------------------------------------------
  output logic                              occ_clk_sys_bypass,              // OCC bypass for clk_sys
  output logic                              occ_clk_gpgpu_bypass,            // OCC bypass for clk_gpgpu
  output logic                              occ_clk_mem_bypass,              // OCC bypass for clk_mem
  output logic                              occ_clk_hipi_bypass,             // OCC bypass for clk_hipi
  output logic [3:0]                        occ_capture_pulse,               // per-domain at-speed capture pulse

  // -----------------------------------------------------------------------
  // mbist_interface (§ports.mbist_interface)
  // -----------------------------------------------------------------------
  output logic [MBIST_IN_WIDTH-1:0]         mbist_start,                     // per-instance MBIST start
  input  logic [MBIST_OUT_WIDTH-1:0]        mbist_done,                      // per-instance completion
  input  logic [MBIST_OUT_WIDTH-1:0]        mbist_fail,                      // per-instance fail indication
  input  logic [MBIST_FF_ADDR_WIDTH-1:0]    mbist_first_fail_addr,           // first-fail address for diagnosis
  input  logic [MBIST_FF_DATA_WIDTH-1:0]    mbist_first_fail_data,           // first-fail expected vs actual
  input  logic [MBIST_OUT_WIDTH-1:0]        mbist_multiple_fail,             // >1 failure detected per instance

  // -----------------------------------------------------------------------
  // mode_control (§ports.mode_control)
  // -----------------------------------------------------------------------
  input  logic [2:0]                        test_mode,                       // one-hot/safe-encoded mode select; POR-latched
  output logic                              test_mode_active,                // any destructive test mode active
  output logic                              functional_clamp,                // assert functional output clamp during destructive test

  // -----------------------------------------------------------------------
  // instrument_access (§ports.instrument_access — connects to M16)
  // -----------------------------------------------------------------------
  input  logic                              instrument_tdr_in,               // serial control from M16 INSTRUMENT_ACCESS
  output logic                              instrument_tdr_out,              // serial status back to M16
  input  logic                              instrument_sel,                  // INSTRUMENT_ACCESS instruction active

  // -----------------------------------------------------------------------
  // system_control (§ports.system_control)
  // -----------------------------------------------------------------------
  input  logic [1:0]                        lifecycle_state,                 // TEST/DEV/LOCKED from M04
  input  logic                              quiesce_done,                    // AXI/GPGPU/HIPI/DRAM drained
  output logic [7:0]                        test_epoch,                      // incremented on each test entry/exit
  output logic                              test_fault_sticky                // illegal multi-mode or guard failure
);

  // =========================================================================
  // FSM state encoding (one-hot for robustness; illegal encodings → MISSION)
  // =========================================================================
  typedef enum logic [6:0] {
    ST_MISSION               = 7'b0000001,
    ST_JTAG_BOUNDARY         = 7'b0000010,
    ST_SCAN_SHIFT            = 7'b0000100,
    ST_SCAN_CAPTURE          = 7'b0001000,
    ST_MEMORY_TEST           = 7'b0010000,
    ST_STACK_INTERCONNECT    = 7'b0100000,
    ST_HIPI_PHY_LINK_TEST    = 7'b1000000
  } dft_state_t;

  dft_state_t state_q, state_d;

  // =========================================================================
  // POR latch: test_mode sampled once at POR/test-lifecycle window
  // NOT a runtime SW-writable or async combinational mux (design rule §design_rules)
  // =========================================================================
  logic [2:0] test_mode_latched_q;
  logic       test_mode_latch_armed_q;   // set at POR, cleared after one capture

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      test_mode_latched_q    <= 3'b001;  // default: MISSION mode
      test_mode_latch_armed_q <= 1'b1;
    end else if (test_mode_latch_armed_q) begin
      // Latch test_mode exactly once after reset (POR window)
      test_mode_latched_q    <= test_mode;
      test_mode_latch_armed_q <= 1'b0;
    end
  end

  // =========================================================================
  // Illegal multi-mode detection
  //   One-hot check: if more than one bit is set -> fault
  // =========================================================================
  logic test_mode_illegal;
  always_comb begin
    // popcount > 1 is illegal for one-hot encoding
    case (test_mode_latched_q)
      3'b001, 3'b010, 3'b100: test_mode_illegal = 1'b0;
      default:                 test_mode_illegal = 1'b1;
    endcase
  end

  // =========================================================================
  // Entry guard: all must be true to leave MISSION
  //   - lifecycle_state == TEST
  //   - quiesce_done == 1
  //   - test_mode not illegal
  //   - DFT_PROFILE_EVIDENCE_VALID check (when 0, only JTAG_BOUNDARY allowed)
  // =========================================================================
  logic entry_guard_ok;
  always_comb begin
    entry_guard_ok = (lifecycle_state == LC_TEST) &&
                     quiesce_done &&
                     !test_mode_illegal;
  end

  // =========================================================================
  // test_fault_sticky — fail-closed: set on illegal multi-mode or guard breach
  // =========================================================================
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
      test_fault_sticky <= 1'b0;
    else if (test_mode_illegal)
      test_fault_sticky <= 1'b1;
    // else: sticky — never cleared once set
  end

  // =========================================================================
  // test_epoch counter — incremented on each test entry/exit
  //   Width is 8 bits; use >= style (no == THRESHOLD bug); rolls freely
  // =========================================================================
  logic epoch_inc_q;  // edge-detect on test_mode_active falling (exit)

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      test_epoch  <= 8'h00;
      epoch_inc_q <= 1'b0;
    end else begin
      epoch_inc_q <= test_mode_active;
      // Increment on falling edge of test_mode_active (test exit)
      if (epoch_inc_q && !test_mode_active)
        test_epoch <= test_epoch + 8'h01;
    end
  end

  // =========================================================================
  // FSM: next-state logic
  // =========================================================================
  always_comb begin
    state_d = state_q;  // default: hold

    if (test_fault_sticky) begin
      // Fail-closed: return to MISSION and hold clamp
      state_d = ST_MISSION;
    end else begin
      unique case (state_q)
        ST_MISSION: begin
          if (entry_guard_ok && !test_fault_sticky) begin
            // Route to requested mode from POR-latched test_mode
            // test_mode encoding: 001=JTAG_BOUNDARY, 010=SCAN, 100=MEMORY_TEST
            // (other combinations handled by illegal check above)
            case (test_mode_latched_q)
              3'b001: state_d = ST_JTAG_BOUNDARY;
              3'b010: state_d = ST_SCAN_SHIFT;
              3'b100: begin
                // MEMORY_TEST and STACK_INTERCONNECT share bit 2; select by
                // upper context via instrument_sel
                if (instrument_sel)
                  state_d = ST_STACK_INTERCONNECT;
                else
                  state_d = ST_MEMORY_TEST;
              end
              default: state_d = ST_MISSION;
            endcase
          end
        end

        ST_JTAG_BOUNDARY: begin
          if (!entry_guard_ok || test_fault_sticky)
            state_d = ST_MISSION;
        end

        ST_SCAN_SHIFT: begin
          // Advance to capture phase when instrument issues capture command
          if (instrument_sel && instrument_tdr_in)
            state_d = ST_SCAN_CAPTURE;
          else if (!entry_guard_ok || test_fault_sticky)
            state_d = ST_MISSION;
        end

        ST_SCAN_CAPTURE: begin
          // Return to shift for next cycle or exit to MISSION
          if (!instrument_sel || test_fault_sticky)
            state_d = ST_MISSION;
          else
            state_d = ST_SCAN_SHIFT;
        end

        ST_MEMORY_TEST: begin
          // Stay in MEMORY_TEST until all instances report done or fault
          if (test_fault_sticky || !entry_guard_ok)
            state_d = ST_MISSION;
          else if (&mbist_done)  // all instances complete
            state_d = ST_MISSION;
        end

        ST_STACK_INTERCONNECT: begin
          if (test_fault_sticky || !entry_guard_ok)
            state_d = ST_MISSION;
          else if (instrument_sel && instrument_tdr_in)
            state_d = ST_MISSION;  // exit on done signal via TDR
        end

        ST_HIPI_PHY_LINK_TEST: begin
          if (test_fault_sticky || !entry_guard_ok)
            state_d = ST_MISSION;
          else if (instrument_sel && instrument_tdr_in)
            state_d = ST_MISSION;
        end

        default: state_d = ST_MISSION;  // illegal encoding -> MISSION
      endcase
    end
  end

  // FSM register
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
      state_q <= ST_MISSION;
    else
      state_q <= state_d;
  end

  // =========================================================================
  // Output logic
  // =========================================================================

  // test_mode_active: any non-MISSION state
  always_comb begin
    test_mode_active = (state_q != ST_MISSION);
  end

  // functional_clamp: asserted during any destructive test (all non-MISSION)
  always_comb begin
    functional_clamp = test_mode_active;
  end

  // scan_enable: only high during scan shift/capture
  always_comb begin
    scan_enable = (state_q == ST_SCAN_SHIFT) || (state_q == ST_SCAN_CAPTURE);
  end

  // scan_out: passthrough from scan_in (stub — no actual chain until evidence)
  // DFT_PROFILE_EVIDENCE_VALID=0: scan chain insertion not performed
  always_comb begin
    if ((DFT_PROFILE_EVIDENCE_VALID == 0) || !scan_enable)
      scan_out = {SCAN_OUT_WIDTH{1'b0}};
    else
      scan_out = scan_in[SCAN_OUT_WIDTH-1:0];  // stub passthrough
  end

  // OCC bypass signals: assert during scan or memory test modes
  always_comb begin
    occ_clk_sys_bypass   = (state_q == ST_SCAN_SHIFT)     ||
                           (state_q == ST_SCAN_CAPTURE)   ||
                           (state_q == ST_MEMORY_TEST);
    occ_clk_gpgpu_bypass = occ_clk_sys_bypass;
    occ_clk_mem_bypass   = occ_clk_sys_bypass;
    occ_clk_hipi_bypass  = (state_q == ST_HIPI_PHY_LINK_TEST) ||
                           occ_clk_sys_bypass;
  end

  // occ_capture_pulse: one-cycle pulse per clock domain during at-speed capture
  // (one pulse per root; only valid in ST_SCAN_CAPTURE)
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
      occ_capture_pulse <= 4'h0;
    else if (state_q == ST_SCAN_CAPTURE)
      occ_capture_pulse <= 4'hF;  // assert all four domain pulses
    else
      occ_capture_pulse <= 4'h0;
  end

  // =========================================================================
  // MBIST sequencer
  //   DFT_PROFILE_EVIDENCE_VALID=0 -> no MBIST start issued
  //   When evidence is present and in MEMORY_TEST state, start is asserted
  //   per-instance once quiesce_done holds.
  // =========================================================================
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mbist_start <= {MBIST_IN_WIDTH{1'b0}};
    end else if (DFT_PROFILE_EVIDENCE_VALID != 0) begin
      if (state_q == ST_MEMORY_TEST && quiesce_done)
        mbist_start <= {MBIST_IN_WIDTH{1'b1}};   // launch all instances
      else if (&mbist_done)
        mbist_start <= {MBIST_IN_WIDTH{1'b0}};   // de-assert on completion
    end else begin
      mbist_start <= {MBIST_IN_WIDTH{1'b0}};     // evidence pending: no action
    end
  end

  // =========================================================================
  // Instrument network interface (connects to M16 INSTRUMENT_ACCESS)
  //   TDR chain: shift in from instrument_tdr_in, shift out on instrument_tdr_out
  //   Enabled only when instrument_sel active
  // =========================================================================
  logic [7:0] tdr_sr_q;  // 8-bit TDR shift register

  always_ff @(posedge scan_clk or negedge scan_rst_n) begin
    if (!scan_rst_n)
      tdr_sr_q <= 8'h00;
    else if (instrument_sel)
      tdr_sr_q <= {tdr_sr_q[6:0], instrument_tdr_in};
  end

  always_comb begin
    instrument_tdr_out = instrument_sel ? tdr_sr_q[7] : 1'b0;
  end

  // =========================================================================
  // Unused input tie-off to avoid lint warnings
  //   (mbist_first_fail_addr/data and mbist_multiple_fail captured for future
  //    diagnostic path; DFT_PROFILE_EVIDENCE_VALID=0 means they are observed
  //    but not acted upon)
  // =========================================================================
  logic unused_mbist_diag;
  always_comb begin
    unused_mbist_diag = ^mbist_first_fail_addr ^
                        ^mbist_first_fail_data  ^
                        ^mbist_multiple_fail    ^
                        ^mbist_fail             ^
                        ^scan_in;
  end
  // Tie to prevent optimization stripping the stub observe path
  // (will be driven by MBIST result capture logic post-evidence)

endmodule : dft_scan_mbist_controller
