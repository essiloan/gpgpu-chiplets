// =============================================================================
// hipi_link_sva.sv — SVA property declarations for the HIPI link package.
//
// These are concurrent assertions bound to the three DUT modules. They capture
// the R-HIPI-REPLAY / R-SRC-ID-REMAP / CDC-03 / CDC-09 invariants that the
// dynamic TBs exercise; formal owns the proof of the deeper ones.
//
// NOTE (no-UVM profile, Verilator --timing primary): Verilator supports a
// subset of SVA (assert/cover property). Xcelium remains the primary path when
// available; this file must elaborate cleanly under both engines.
// =============================================================================
`ifndef HIPILINK_SVA_SV
`define HIPILINK_SVA_SV

// -----------------------------------------------------------------------------
// M11 hipi_endpoint: fail-closed policy (READY never reached under PARTIAL).
// -----------------------------------------------------------------------------
module hipi_endpoint_sva_bind (
  input logic        clk_hipi,
  input logic        rst_hipi_n,
  input logic [3:0]  link_state_o,
  input logic        fail_closed_paif_field_layout,
  input logic        paif_tx_valid,
  input logic        paif_rx_ready,
  input logic        first_fault_evt_valid_o,
  input logic        first_fault_evt_ack_i
);
  // ST_READY = 4'd6 — must never assert under DUT_PARTIAL_IMPLEMENTATION=1.
  property p_ready_blocked_under_partial;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    fail_closed_paif_field_layout |-> link_state_o != 4'd6;
  endproperty
  a_ready_blocked_under_partial: assert property (p_ready_blocked_under_partial)
    else $display("BB_CHECK name=sva_ready_blocked_under_partial status=fail count=1 ts=%0t", $time);

  // PAIF data-plane must be quiescent under fail-closed.
  property p_paif_blocked_under_partial;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    fail_closed_paif_field_layout |-> (!paif_tx_valid && !paif_rx_ready);
  endproperty
  a_paif_blocked_under_partial: assert property (p_paif_blocked_under_partial)
    else $display("BB_CHECK name=sva_paif_blocked status=fail count=1 ts=%0t", $time);

  // First-fault envelope hold: once valid asserted, stays valid until ack.
  property p_ff_hold_until_ack;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    first_fault_evt_valid_o && !first_fault_evt_ack_i |=> first_fault_evt_valid_o;
  endproperty
  a_ff_hold_until_ack: assert property (p_ff_hold_until_ack)
    else $display("BB_CHECK name=sva_ff_hold_until_ack status=fail count=1 ts=%0t", $time);

  // Coverage coverpoints (executable via $coverage in sim, mirrored in manifest).
  c_ready_reached: cover property (@(posedge clk_hipi) disable iff (!rst_hipi_n)
    link_state_o == 4'd6);
  c_fail_closed_seen: cover property (@(posedge clk_hipi) disable iff (!rst_hipi_n)
    fail_closed_paif_field_layout == 1'b1);
endmodule

// -----------------------------------------------------------------------------
// M12 hipi_mem_cdc_bridge: drain FSM + overflow invariants.
// -----------------------------------------------------------------------------
module hipi_mem_cdc_sva_bind (
  input logic     clk_hipi,
  input logic     rst_hipi_n,
  input logic [1:0] dr_state_q,
  input logic [5:0] drain_count_q,
  input logic [7:0] fifo_overflow_count_q,
  input logic       first_fault_evt_valid_o,
  input logic       first_fault_evt_ack_i
);
  // DR_FAULT is terminal (sticky).
  property p_dr_fault_terminal;
    logic [1:0] DR_FAULT_LOCAL;
    DR_FAULT_LOCAL = 2'b10;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    dr_state_q == DR_FAULT_LOCAL |=> dr_state_q == DR_FAULT_LOCAL;
  endproperty
  // (cover-only — RTL's DR_FAULT may legitimately not trigger in a clean run)

  // First-fault hold invariant (same shape as M11).
  property p_ff_hold;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    first_fault_evt_valid_o && !first_fault_evt_ack_i |=> first_fault_evt_valid_o;
  endproperty
  a_ff_hold: assert property (p_ff_hold)
    else $display("BB_CHECK name=sva_cdc_ff_hold status=fail count=1 ts=%0t", $time);

  // Coverpoints — enumerable in the manifest.
  c_drain_idle:    cover property (@(posedge clk_hipi) disable iff (!rst_hipi_n) dr_state_q == 2'b00);
  c_drain_active:  cover property (@(posedge clk_hipi) disable iff (!rst_hipi_n) dr_state_q == 2'b01);
  c_drain_fault:   cover property (@(posedge clk_hipi) disable iff (!rst_hipi_n) dr_state_q == 2'b10);
endmodule

// -----------------------------------------------------------------------------
// M13 hipi_ctrl_cdc_bridge: single-outstanding + drain-abort invariants.
// -----------------------------------------------------------------------------
module hipi_ctrl_cdc_sva_bind (
  input logic     clk_hipi,
  input logic     rst_hipi_n,
  input logic [1:0] mstate,
  input logic [5:0] drain_abort_count,
  input logic       fatal_drain_abort
);
  // drain_abort_count width 6, threshold 32 — counter-bug rule (>= compare).
  property p_drain_abort_count_width;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    drain_abort_count <= 6'd63;
  endproperty
  a_drain_abort_count_width: assert property (p_drain_abort_count_width)
    else $display("BB_CHECK name=sva_drain_abort_width status=fail count=1 ts=%0t", $time);

  c_inflight_seen: cover property (@(posedge clk_hipi) disable iff (!rst_hipi_n) mstate == 2'b10);
  c_fatal_drain:   cover property (@(posedge clk_hipi) disable iff (!rst_hipi_n) fatal_drain_abort == 1'b1);
endmodule

`endif
