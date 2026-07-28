// SPDX-License-Identifier: Apache-2.0
// Module: multidie_stack_test_wrapper (M18)
// Design:  gpgpu_chiplets
// Flow-ID: RTL-gpgpu_chiplets-1784122203
// Contract: designs/gpgpu_chiplets/architecture/contracts/modules/dft/M18_multidie_stack_test_wrapper.json
//
// Purpose:
//   Multi-die / TSV test access wrapper for the 6-die HBM-style stack
//   (1 logic + 1 base/interface + 4 data dies).  Implements IEEE 1838
//   architecture planning only — no per-die wrapper collateral, no FPP
//   patterns, no supplier data available.
//
//   DFT_PROFILE_EVIDENCE_VALID=0:
//     FPP TX/RX are stub ports (no patterns generated).
//     Per-die wrapper bypass and serial chain are topology-gated.
//
// Blockers (open — TBD widths / supplier collateral):
//   OI-DFT-003  FPP width/direction/lane/clock/framing (AMB-009)
//   OI-DFT-005  Memory supplier per-die wrapper/access collateral
//   OI-DFT-006  HIPI test/loopback profile (AMB-010)
//   OI-DFT-004  TSV spare/repair capability
//   AMB-025     IEEE 1838 die wrapper bypass when die missing

`timescale 1ns/1ps

module multidie_stack_test_wrapper #(
  // -----------------------------------------------------------------------
  // Evidence-sized TBD parameters — ALL default=1
  // Must NOT be promoted to non-1 until OI-DFT-003/005 are closed
  // -----------------------------------------------------------------------
  parameter int unsigned FPP_TX_WIDTH          = 1,   // TBD: supplier/topology/test-time/microbump evidence
  parameter int unsigned FPP_RX_WIDTH          = 1,   // TBD: matches fpp_tx; supplier evidence required
  // wrapper_bypass and wrapper_sel widths correspond to present die count
  // Contract: present_die_bitmap is 6 bits (6 dies); use 6 as architectural bound
  parameter int unsigned WRAPPER_BYPASS_WIDTH  = 1,   // TBD: per-present-die; AMB-025 blocks bypass for missing dies
  parameter int unsigned WRAPPER_SEL_WIDTH     = 1,   // TBD: per-die selector width
  // -----------------------------------------------------------------------
  // Policy sentinel — must remain 0 until ALL evidence gates closed
  // -----------------------------------------------------------------------
  parameter int unsigned DFT_PROFILE_EVIDENCE_VALID = 0  // MUST remain 0 until evidence
) (
  // -----------------------------------------------------------------------
  // Clocks and resets
  // -----------------------------------------------------------------------
  input  logic                               clk,              // functional clock
  input  logic                               rst_n,            // async active-low reset

  // -----------------------------------------------------------------------
  // serial_access (§ports.serial_access)
  // -----------------------------------------------------------------------
  input  logic                               stack_tdi,        // serial test data input for die-chain
  output logic                               stack_tdo,        // serial test data output from die-chain
  output logic                               stack_tdo_oe,     // output enable for stack serial path

  // -----------------------------------------------------------------------
  // fpp_interface (§ports.fpp_interface)
  // -----------------------------------------------------------------------
  output logic [FPP_TX_WIDTH-1:0]            fpp_tx,           // TBD: FPP TX (width by supplier evidence)
  input  logic [FPP_RX_WIDTH-1:0]            fpp_rx,           // TBD: FPP RX (matches fpp_tx)
  output logic                               fpp_clk,          // FPP clock (rate by supplier collateral)

  // -----------------------------------------------------------------------
  // tsv_test_interface (§ports.tsv_test_interface)
  // -----------------------------------------------------------------------
  output logic                               tsv_payload_loopback_en,    // loopback on 1024-bit payload TSVs
  output logic                               tsv_mask_loopback_en,       // loopback on 128-bit byte-mask TSVs
  output logic                               tsv_check_loopback_en,      // loopback on 72-bit check TSVs
  output logic                               tsv_ctrl_loopback_en,       // loopback on cmd/ctrl/status/clk/rst TSVs
  input  logic                               tsv_loopback_result,        // loopback comparison pass/fail
  input  logic                               tsv_stuck_at_detected,      // stuck-at fault detected on TSV

  // -----------------------------------------------------------------------
  // wrapper_control (§ports.wrapper_control)
  // -----------------------------------------------------------------------
  output logic [WRAPPER_BYPASS_WIDTH-1:0]    wrapper_bypass,             // TBD: per-die bypass (AMB-025)
  output logic [WRAPPER_SEL_WIDTH-1:0]       wrapper_sel,                // TBD: active-die selector
  output logic                               wrapper_shift_en,           // wrapper shift enable
  input  logic [7:0]                         assembly_topology_id,       // assembly-stage topology id
  input  logic [5:0]                         present_die_bitmap,         // [5:0] = [logic,base,data0..3]

  // -----------------------------------------------------------------------
  // instrument_access (§ports.instrument_access — from M17 segment)
  // -----------------------------------------------------------------------
  input  logic                               instrument_tdr_in,          // serial control from M17
  output logic                               instrument_tdr_out,         // serial status back
  input  logic                               instrument_sel,             // stack test segment selected

  // -----------------------------------------------------------------------
  // system_control (§ports.system_control)
  // -----------------------------------------------------------------------
  input  logic [1:0]                         lifecycle_state,            // TEST/DEV/LOCKED
  output logic                               stack_test_active,          // stack interconnect test in progress
  output logic [3:0]                         stack_test_epoch,           // incremented on each stack test cycle

  // -----------------------------------------------------------------------
  // first_fault_event producer (LEG_DFT, scan_clk_functional domain)
  // Canonical 168-bit envelope decomposed per-field per producer_legs[M18]:
  //   { event_epoch[167:152], launch_sequence[151:120],
  //     fault_code[119:112], requester_id[111:104], address[103:40],
  //     syndrome[39:8], reset_cause[7:0] }
  // CDC into clk_sys aggregator via u_ff_cdc_dft (instantiated by integrator
  // in M01, NOT in this module — producer side is purely scan_clk_functional).
  // Fault code 0x69 DFT_FPP_FRAMING (FPP framing-error terminal).
  // -----------------------------------------------------------------------
  input  logic                               scan_clk_functional_i,      // functional scan-domain clock (LEG_DFT)
  input  logic                               scan_clk_functional_rst_n,  // async active-low reset for scan_clk_functional
  input  logic [15:0]                        event_epoch_i,              // M02 current_epoch synced to scan_clk_functional
  input  logic                               fpp_framing_error_i,        // FPP framing error (structural detector source; fail-closed until OI-DFT-003 closes)
  input  logic [7:0]                         fpp_fail_cause_i,           // FPP fail cause code (supplier-defined; syndrome)
  input  logic [15:0]                        fpp_fail_data_i,            // FPP fail data payload (syndrome)
  output logic                               m18_first_fault_valid_o,    // first-fault envelope valid (hold-until-ack)
  output logic [7:0]                         m18_first_fault_code_o,     // fault_code[119:112]  (0x69 DFT_FPP_FRAMING)
  output logic [7:0]                         m18_first_fault_reqid_o,    // requester_id[111:104] (0xF8 dft)
  output logic [63:0]                        m18_first_fault_addr_o,     // address[103:40] (0: FPP framing is non-transactional)
  output logic [31:0]                        m18_first_fault_syndrome_o, // syndrome[39:8] ({fpp_fail_cause, fpp_fail_data, leg_id, 5'h0})
  output logic [15:0]                        m18_first_fault_event_epoch_o, // event_epoch[167:152] snapshot
  input  logic                               m18_first_fault_ack_i       // aggregator ack (clears hold)
);

  // =========================================================================
  // Lifecycle constant (match M04 contract: security_policy_agent.sv)
  // 2'b00 = TEST, 2'b01 = DEV, 2'b10 = LOCKED
  // =========================================================================
  localparam logic [1:0] LC_TEST   = 2'b00;
  localparam logic [1:0] LC_LOCKED = 2'b10;

  // =========================================================================
  // FSM state encoding — 10 states, sequential binary (4 bits sufficient)
  // =========================================================================
  typedef enum logic [3:0] {
    SS_IDLE           = 4'd0,
    SS_TOPOLOGY_CHECK = 4'd1,
    SS_SERIAL_ACCESS  = 4'd2,
    SS_FPP_ACCESS     = 4'd3,
    SS_TSV_LOOPBACK   = 4'd4,
    SS_TSV_STUCK_AT   = 4'd5,
    SS_COUPLING_TEST  = 4'd6,
    SS_RESULT_COLLECT = 4'd7,
    SS_DONE           = 4'd8,
    SS_ERROR          = 4'd9
  } stack_state_t;

  stack_state_t state_q, state_d;

  // =========================================================================
  // Topology consistency check
  //   present_die_bitmap must be consistent with assembly_topology_id parity
  //   (no full topology database at RTL level — use popcount cross-check)
  //   Error if bitmap claims a die present but topology_id encodes fewer dies
  // =========================================================================
  logic topology_valid;
  logic [2:0] present_count;

  always_comb begin
    // popcount of present_die_bitmap[5:0]
    present_count = present_die_bitmap[0] + present_die_bitmap[1] +
                    present_die_bitmap[2] + present_die_bitmap[3] +
                    present_die_bitmap[4] + present_die_bitmap[5];
    // topology_id[2:0] encodes expected present die count (architectural encoding)
    // Mismatch -> topology invalid -> ERROR
    topology_valid = (assembly_topology_id[2:0] == present_count);
  end

  // =========================================================================
  // Entry guard
  // =========================================================================
  logic entry_guard_ok;
  always_comb begin
    entry_guard_ok = (lifecycle_state == LC_TEST) && topology_valid;
  end

  // =========================================================================
  // FSM: next-state logic
  // =========================================================================
  always_comb begin
    state_d = state_q;

    unique case (state_q)
      SS_IDLE: begin
        if (entry_guard_ok && instrument_sel)
          state_d = SS_TOPOLOGY_CHECK;
        else if (instrument_sel && !topology_valid)
          state_d = SS_ERROR;
      end

      SS_TOPOLOGY_CHECK: begin
        if (!topology_valid)
          state_d = SS_ERROR;
        else if (DFT_PROFILE_EVIDENCE_VALID != 0)
          state_d = SS_SERIAL_ACCESS;   // full test path when evidence present
        else
          state_d = SS_SERIAL_ACCESS;   // serial stub always available
      end

      SS_SERIAL_ACCESS: begin
        if (!entry_guard_ok)
          state_d = SS_ERROR;
        else if (instrument_sel && instrument_tdr_in)
          // TDR done strobe: advance to TSV loopback
          state_d = SS_TSV_LOOPBACK;
      end

      SS_FPP_ACCESS: begin
        if (!entry_guard_ok)
          state_d = SS_ERROR;
        else if (instrument_sel && instrument_tdr_in)
          state_d = SS_TSV_LOOPBACK;
      end

      SS_TSV_LOOPBACK: begin
        if (!entry_guard_ok)
          state_d = SS_ERROR;
        else if (instrument_sel && instrument_tdr_in)
          state_d = SS_TSV_STUCK_AT;
      end

      SS_TSV_STUCK_AT: begin
        if (!entry_guard_ok)
          state_d = SS_ERROR;
        else if (instrument_sel && instrument_tdr_in)
          state_d = SS_COUPLING_TEST;
      end

      SS_COUPLING_TEST: begin
        if (!entry_guard_ok)
          state_d = SS_ERROR;
        else if (instrument_sel && instrument_tdr_in)
          state_d = SS_RESULT_COLLECT;
      end

      SS_RESULT_COLLECT: begin
        if (instrument_sel && instrument_tdr_in)
          state_d = SS_DONE;
        else if (!entry_guard_ok)
          state_d = SS_ERROR;
      end

      SS_DONE: begin
        state_d = SS_IDLE;  // automatic return to IDLE after done
      end

      SS_ERROR: begin
        // Fail-closed: stay in ERROR until reset
        state_d = SS_ERROR;
      end

      default: state_d = SS_IDLE;
    endcase
  end

  // FSM register
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
      state_q <= SS_IDLE;
    else
      state_q <= state_d;
  end

  // =========================================================================
  // stack_test_active
  // =========================================================================
  always_comb begin
    stack_test_active = (state_q != SS_IDLE) && (state_q != SS_DONE) && (state_q != SS_ERROR);
  end

  // =========================================================================
  // stack_test_epoch — 4-bit counter; increment on each SS_DONE transition
  // Use >= style: epoch rolls freely at 4 bits (no ==THRESHOLD bug)
  // =========================================================================
  logic epoch_inc_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      stack_test_epoch <= 4'h0;
      epoch_inc_q      <= 1'b0;
    end else begin
      epoch_inc_q <= (state_q == SS_DONE);
      if (epoch_inc_q && (state_q != SS_DONE))
        stack_test_epoch <= stack_test_epoch + 4'h1;
    end
  end

  // =========================================================================
  // TSV loopback enable outputs
  //   Gated by FSM state; enabled per-category in SS_TSV_LOOPBACK
  // =========================================================================
  always_comb begin
    tsv_payload_loopback_en = (state_q == SS_TSV_LOOPBACK);
    tsv_mask_loopback_en    = (state_q == SS_TSV_LOOPBACK);
    tsv_check_loopback_en   = (state_q == SS_TSV_LOOPBACK);
    tsv_ctrl_loopback_en    = (state_q == SS_TSV_LOOPBACK) || (state_q == SS_TSV_STUCK_AT);
  end

  // =========================================================================
  // Wrapper bypass / sel outputs
  //   Design rule: BYPASS ONLY for PRESENT AND REACHABLE dies (AMB-025).
  //   Mask by present_die_bitmap — never assert bypass for an absent die.
  //   WRAPPER_BYPASS_WIDTH=1 default stub; full implementation requires
  //   per-die evidence.
  // =========================================================================
  always_comb begin
    if (DFT_PROFILE_EVIDENCE_VALID != 0) begin
      // Post-evidence: issue wrapper controls masked to present dies
      // (top bits of present_die_bitmap are truncated to parameter width)
      wrapper_bypass = present_die_bitmap[WRAPPER_BYPASS_WIDTH-1:0];
      wrapper_sel    = present_die_bitmap[WRAPPER_SEL_WIDTH-1:0];
    end else begin
      // No evidence: hold all bypass/sel de-asserted (safe for absent dies)
      wrapper_bypass = {WRAPPER_BYPASS_WIDTH{1'b0}};
      wrapper_sel    = {WRAPPER_SEL_WIDTH{1'b0}};
    end
  end

  // wrapper_shift_en: assert during serial access state
  always_comb begin
    wrapper_shift_en = (state_q == SS_SERIAL_ACCESS);
  end

  // =========================================================================
  // Serial path: stack TDI → shift register → TDO
  //   6-bit SR matches die chain depth (6 dies architectural)
  //   OE asserted only during serial access; released otherwise
  // =========================================================================
  logic [5:0] stack_sr_q;  // 6 stages for 6-die chain

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
      stack_sr_q <= 6'h00;
    else if (wrapper_shift_en)
      stack_sr_q <= {stack_sr_q[4:0], stack_tdi};
  end

  always_comb begin
    stack_tdo    = wrapper_shift_en ? stack_sr_q[5] : 1'b0;
    stack_tdo_oe = (state_q == SS_SERIAL_ACCESS) || (state_q == SS_RESULT_COLLECT);
  end

  // =========================================================================
  // FPP stub outputs (DFT_PROFILE_EVIDENCE_VALID=0 → all zeros)
  // =========================================================================
  always_comb begin
    if (DFT_PROFILE_EVIDENCE_VALID != 0) begin
      fpp_tx  = {FPP_TX_WIDTH{1'b1}};  // placeholder when evidence available
      fpp_clk = clk;                    // stub: use functional clk
    end else begin
      fpp_tx  = {FPP_TX_WIDTH{1'b0}};
      fpp_clk = 1'b0;
    end
  end

  // =========================================================================
  // Instrument TDR path
  // =========================================================================
  logic [7:0] tdr_sr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
      tdr_sr_q <= 8'h00;
    else if (instrument_sel)
      tdr_sr_q <= {tdr_sr_q[6:0], instrument_tdr_in};
  end

  always_comb begin
    instrument_tdr_out = instrument_sel ? tdr_sr_q[7] : 1'b0;
  end

  // =========================================================================
  // Unused input observation (prevent lint stripping of stub observe path)
  // =========================================================================
  logic unused_tsv_diag;
  always_comb begin
    unused_tsv_diag = tsv_loopback_result ^ tsv_stuck_at_detected ^ ^fpp_rx;
  end

  // =========================================================================
  // First-fault producer (LEG_DFT, scan_clk_functional domain)
  //   Canonical 168-bit envelope, hold-until-ack FSM.
  //   trigger = rising edge of fpp_framing_error_i (structural detector;
  //     fail-closed stub — actual PHY evidence deferred to OI-DFT-003).
  //   Fault code 0x69 DFT_FPP_FRAMING (FPP framing-error terminal).
  //   requester_id 0xF8 (dft); address = 0 (non-transactional).
  //   syndrome = {fpp_fail_cause_i[7:0], fpp_fail_data_i[15:0], leg_id[2:0]=3'b010, 5'h0}
  //   launch_sequence[151:120] and reset_cause[7:0] are NOT M18-owned; left 0
  //   and filled at M01 aggregation.
  // =========================================================================
  localparam logic [7:0] FF_CODE_DFT_FPP_FRAMING = 8'h69;  // owns_fault_codes[M18]
  localparam logic [7:0] FF_REQID_DFT            = 8'hF8;  // reqid_rule (0xF8 dft)
  localparam logic [2:0] LEG_DFT_M18_ID          = 3'b010; // LEG_DFT member_order M17>M18

  // Rising-edge detection on fpp_framing_error_i
  logic fpp_framing_error_q;
  logic fpp_framing_error_rise;

  assign fpp_framing_error_rise = fpp_framing_error_i && !fpp_framing_error_q;

  always_ff @(posedge scan_clk_functional_i or negedge scan_clk_functional_rst_n) begin
    if (!scan_clk_functional_rst_n)
      fpp_framing_error_q <= 1'b0;
    else
      fpp_framing_error_q <= fpp_framing_error_i;
  end

  // First-fault envelope state (per-field canonical layout)
  logic        ff_pending_q;
  logic [7:0]  ff_code_q;
  logic [7:0]  ff_reqid_q;
  logic [63:0] ff_addr_q;
  logic [31:0] ff_syndrome_q;
  logic [15:0] ff_event_epoch_q;

  always_ff @(posedge scan_clk_functional_i or negedge scan_clk_functional_rst_n) begin : proc_m18_ff
    if (!scan_clk_functional_rst_n) begin
      ff_pending_q     <= 1'b0;
      ff_code_q        <= 8'h00;
      ff_reqid_q       <= 8'h00;
      ff_addr_q        <= 64'h0;
      ff_syndrome_q    <= 32'h0;
      ff_event_epoch_q <= 16'h0;
    end else if (!ff_pending_q && fpp_framing_error_rise) begin
      // Capture on rising edge (first-event-wins; hold until ack)
      ff_pending_q     <= 1'b1;
      ff_code_q        <= FF_CODE_DFT_FPP_FRAMING;                       // [119:112]
      ff_reqid_q       <= FF_REQID_DFT;                                  // [111:104]
      ff_addr_q        <= 64'h0;                                         // [103:40] non-transactional
      ff_syndrome_q    <= {fpp_fail_cause_i, fpp_fail_data_i, LEG_DFT_M18_ID, 5'h0}; // [39:8]
      ff_event_epoch_q <= event_epoch_i;                                 // [167:152]
    end else if (ff_pending_q && m18_first_fault_ack_i) begin
      // Clear on ack from aggregator
      ff_pending_q <= 1'b0;
    end
  end

  assign m18_first_fault_valid_o       = ff_pending_q;
  assign m18_first_fault_code_o        = ff_code_q;
  assign m18_first_fault_reqid_o       = ff_reqid_q;
  assign m18_first_fault_addr_o        = ff_addr_q;
  assign m18_first_fault_syndrome_o    = ff_syndrome_q;
  assign m18_first_fault_event_epoch_o = ff_event_epoch_q;

endmodule : multidie_stack_test_wrapper
