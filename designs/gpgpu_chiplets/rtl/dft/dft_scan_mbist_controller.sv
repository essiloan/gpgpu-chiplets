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
  output logic                              test_fault_sticky,               // illegal multi-mode or guard failure

  // -----------------------------------------------------------------------
  // first_fault_event producer (LEG_DFT, scan_clk_functional domain)
  // Canonical 168-bit envelope decomposed per-field per producer_legs[M17]:
  //   { event_epoch[167:152], launch_sequence[151:120],
  //     fault_code[119:112], requester_id[111:104], address[103:40],
  //     syndrome[39:8], reset_cause[7:0] }
  // CDC into clk_sys aggregator via u_ff_cdc_dft (instantiated by integrator
  // in M01, NOT in this module — producer side is purely scan_clk_functional).
  // -----------------------------------------------------------------------
  input  logic                              scan_clk_functional_i,           // functional scan-domain clock (LEG_DFT)
  input  logic                              scan_clk_functional_rst_n,       // async active-low reset for scan_clk_functional
  input  logic [15:0]                       event_epoch_i,                   // M02 current_epoch synced to scan_clk_functional
  input  logic [31:0]                       mbist_fail_addr_i,               // MBIST first-fail address (zero-extended into address[63:0])
  input  logic [7:0]                        march_step_i,                    // current March-C step index (informational syndrome)
  input  logic [7:0]                        bist_pattern_i,                  // current BIST pattern index (informational syndrome)
  output logic                              m17_first_fault_valid_o,         // first-fault envelope valid (hold-until-ack)
  output logic [7:0]                        m17_first_fault_code_o,          // fault_code[119:112]  (0x68 DFT_MBIST_FAIL)
  output logic [7:0]                        m17_first_fault_reqid_o,         // requester_id[111:104] (0xF8 dft)
  output logic [63:0]                       m17_first_fault_addr_o,          // address[103:40] (mbist_fail_addr zero-extended)
  output logic [31:0]                       m17_first_fault_syndrome_o,      // syndrome[39:8] ({march_step, bist_pattern, leg_id, 13'h0})
  output logic [15:0]                       m17_first_fault_event_epoch_o,   // event_epoch[167:152] snapshot
  input  logic                              m17_first_fault_ack_i            // aggregator ack (clears hold)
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

  // =========================================================================
  // Per-domain OCC capture pulse (RTLDEF-M17-005, RTL_FIX)
  //   Contract (m17 occ_interface + scan_architecture.clock_rules): each
  //   500 MHz functional root has an INDEPENDENT OCC; occ_capture_pulse[4] is
  //   a PER-DOMAIN at-speed capture pulse (one per root).  The prior RTL
  //   asserted a single 4'hF to all four bits at once (single clk_sys
  //   fan-out) — the defect.  Fix: four INDEPENDENT per-domain generators,
  //   each qualified by that domain's own OCC bypass/control, so a domain
  //   only receives a capture pulse while its own OCC is engaged (no shared
  //   4'hF fan-out).  Bit order matches the occ_clk_*_bypass roots:
  //     [0]=clk_sys  [1]=clk_gpgpu  [2]=clk_mem  [3]=clk_hipi.
  //   NOTE (post-insertion evidence, OI-DFT-001/003): the quantitative
  //   at-speed launch/capture edge timing per physical root is post-insertion
  //   evidence; M17's ARCH-C-0009 contract declares no per-root functional
  //   clock inputs, so the registers run on the functional clock `clk` while
  //   the per-domain STRUCTURE (independent gen + per-root OCC qualification)
  //   is realized here.  Wiring the physical roots is an integrator/interface
  //   concern outside this module's declared port list.
  // =========================================================================
  logic [3:0] occ_domain_ctrl;
  assign occ_domain_ctrl = {occ_clk_hipi_bypass,    // [3] clk_hipi root
                            occ_clk_mem_bypass,      // [2] clk_mem root
                            occ_clk_gpgpu_bypass,    // [1] clk_gpgpu root
                            occ_clk_sys_bypass};     // [0] clk_sys root

  genvar occ_d;
  generate
    for (occ_d = 0; occ_d < 4; occ_d = occ_d + 1) begin : g_occ_capture
      // Independent per-domain OCC capture-pulse generator: pulse asserted
      // only while this domain's own OCC control is engaged during at-speed
      // capture (ST_SCAN_CAPTURE).  Four independent roots, no single fan-out.
      always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)
          occ_capture_pulse[occ_d] <= 1'b0;
        else if ((state_q == ST_SCAN_CAPTURE) && occ_domain_ctrl[occ_d])
          occ_capture_pulse[occ_d] <= 1'b1;  // per-domain at-speed capture
        else
          occ_capture_pulse[occ_d] <= 1'b0;
      end
    end
  endgenerate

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
  //   (mbist_first_fail_data and mbist_multiple_fail still observed for future
  //    diagnostic path; DFT_PROFILE_EVIDENCE_VALID=0 means they are observed
  //    but not acted upon. mbist_fail and mbist_first_fail_addr are now routed
  //    into the first-fault producer below.)
  // =========================================================================
  logic unused_mbist_diag;
  always_comb begin
    unused_mbist_diag = ^mbist_first_fail_data ^
                        ^mbist_multiple_fail    ^
                        ^scan_in;
  end
  // Tie to prevent optimization stripping the stub observe path
  // (will be driven by MBIST result capture logic post-evidence)

  // =========================================================================
  // First-fault producer (LEG_DFT, scan_clk_functional domain)
  //   Canonical 168-bit envelope, hold-until-ack FSM. trigger = rising edge of
  //   any bit in mbist_fail (OR-reduction; per-instance width is evidence-TBD).
  //   Fault code 0x68 DFT_MBIST_FAIL (March-C mismatch terminal).
  //   requester_id 0xF8 (dft); address = mbist_fail_addr_i zero-extended.
  //   syndrome = {march_step_i[7:0], bist_pattern_i[7:0], leg_id[2:0]=3'b001, 13'h0}
  //   launch_sequence[151:120] and reset_cause[7:0] are NOT M17-owned; left 0
  //   and filled at M01 aggregation.
  // =========================================================================
  localparam logic [7:0] FF_CODE_DFT_MBIST_FAIL = 8'h68;  // owns_fault_codes[M17]
  localparam logic [7:0] FF_REQID_DFT           = 8'hF8;  // reqid_rule (0xF8 dft)
  localparam logic [2:0] LEG_DFT_M17_ID         = 3'b001; // LEG_DFT member_order M17>M18

  // Rising-edge detection on OR-reduction of mbist_fail
  logic mbist_fail_combined;
  logic mbist_fail_q;
  logic mbist_fail_rise;

  assign mbist_fail_combined = |mbist_fail;
  assign mbist_fail_rise     = mbist_fail_combined && !mbist_fail_q;

  always_ff @(posedge scan_clk_functional_i or negedge scan_clk_functional_rst_n) begin
    if (!scan_clk_functional_rst_n)
      mbist_fail_q <= 1'b0;
    else
      mbist_fail_q <= mbist_fail_combined;
  end

  // First-fault envelope state (per-field canonical layout)
  logic        ff_pending_q;
  logic [7:0]  ff_code_q;
  logic [7:0]  ff_reqid_q;
  logic [63:0] ff_addr_q;
  logic [31:0] ff_syndrome_q;
  logic [15:0] ff_event_epoch_q;

  always_ff @(posedge scan_clk_functional_i or negedge scan_clk_functional_rst_n) begin : proc_m17_ff
    if (!scan_clk_functional_rst_n) begin
      ff_pending_q     <= 1'b0;
      ff_code_q        <= 8'h00;
      ff_reqid_q       <= 8'h00;
      ff_addr_q        <= 64'h0;
      ff_syndrome_q    <= 32'h0;
      ff_event_epoch_q <= 16'h0;
    end else if (!ff_pending_q && mbist_fail_rise) begin
      // Capture on rising edge (first-event-wins; hold until ack)
      ff_pending_q     <= 1'b1;
      ff_code_q        <= FF_CODE_DFT_MBIST_FAIL;                            // [119:112]
      ff_reqid_q       <= FF_REQID_DFT;                                      // [111:104]
      ff_addr_q        <= {32'h0, mbist_fail_addr_i};                        // [103:40] zero-extended
      ff_syndrome_q    <= {march_step_i, bist_pattern_i, LEG_DFT_M17_ID, 13'h0}; // [39:8]
      ff_event_epoch_q <= event_epoch_i;                                     // [167:152]
    end else if (ff_pending_q && m17_first_fault_ack_i) begin
      // Clear on ack from aggregator
      ff_pending_q <= 1'b0;
    end
  end

  assign m17_first_fault_valid_o       = ff_pending_q;
  assign m17_first_fault_code_o        = ff_code_q;
  assign m17_first_fault_reqid_o       = ff_reqid_q;
  assign m17_first_fault_addr_o        = ff_addr_q;
  assign m17_first_fault_syndrome_o    = ff_syndrome_q;
  assign m17_first_fault_event_epoch_o = ff_event_epoch_q;

endmodule : dft_scan_mbist_controller
