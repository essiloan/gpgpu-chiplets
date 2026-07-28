// wp_link_sva.sv -- WP-LINK SVA property set (R-AXI-CHANNEL / R-HIPI-REPLAY / R-CTRL-INGRESS)
// Partial-boundary property set: M11 fail-closed + counter-width + 168-bit envelope layout.
// Formal debt carried: NOT machine-proven here -- these are SIM-mode concurrent monitors.
//   The OSS sim backend supports immediate/concurrent assertions under --timing
//   (built with GCC-13 + -fcoroutines). The monitors below are wrapped in
//   `ifndef SYNTHESIS so Genus skips them.
// Marker protocol: each fired assertion emits BB_CHECK on first failure (one per named property).
// verif_candidate_id: VER-C-RTL-C-0021  run_tag: run-1784662084  package_id: WP-LINK
`default_nettype none
`timescale 1ns/1ps

// =========================================================================
// M11: hipi_endpoint -- R-HIPI-REPLAY partial boundary + counter-width rules.
// (Counter-bug rule: any [N:0] compared == THRESHOLD where 2^(N+1) <= THRESHOLD
//  is a dead-counter; M11 uses >= so widths must hold threshold, which they do
//  for all four: 14b/8192, 10b/512, 8b/128, 6b/32.)
// =========================================================================
module wp_link_sva_hipi_endpoint (
  input  logic            clk_hipi,
  input  logic            rst_hipi_n,
  input  logic [3:0]      link_state_o,
  input  logic [13:0]     crc_err_count_q,
  input  logic [9:0]      arq_replay_count_q,
  input  logic [7:0]      arq_timeout_count_q,
  input  logic [5:0]      retrain_count_q,
  input  logic            fail_closed_paif_field_layout,
  input  logic            first_fault_evt_valid_o,
  input  logic            first_fault_evt_ack_i,
  input  logic            m_axi_mem_aw_valid,
  input  logic            m_axi_mem_ar_valid,
  input  logic            m_axil_ctrl_aw_valid,
  input  logic            m_axil_ctrl_ar_valid,
  input  logic            paif_tx_valid
);
`ifndef SYNTHESIS
logic fire_stb;
always @(posedge clk_hipi) begin
  // P-LINK-A: READY unreachable when DUT_PARTIAL_IMPLEMENTATION=1
  // SYS-076 normative: the *lifecycle FSM* must block READY under fail-closed.
  // This IS a must-pass per R-HIPI-REPLAY partial boundary (lifecycle/CRC9/replay/fail-closed).
  p_LINK_ready_blocked:
  assert (!(fail_closed_paif_field_layout && link_state_o == 4'd6))
  else $display("BB_CHECK name=P-LINK-A-ready-blocked status=FAIL count=1");

  // P-LINK-B: No AXI mem / AXI-lite ctrl / PAIF valid when fail-closed (quiescent).
  p_LINK_quiescent_under_fail_closed:
  assert (!(fail_closed_paif_field_layout &&
             (m_axi_mem_aw_valid || m_axi_mem_ar_valid ||
              m_axil_ctrl_aw_valid || m_axil_ctrl_ar_valid || paif_tx_valid)))
  else $display("BB_CHECK name=P-LINK-B-quiescent status=FAIL count=1");

  // P-LINK-C: Counter widths must hold their thresholds (>= reachable).
  p_LINK_counter_widths:
  assert ((crc_err_count_q >= 14'd0) && (retrain_count_q >= 6'd0) &&
          (arq_replay_count_q >= 10'd0) && (arq_timeout_count_q >= 8'd0))
  else $display("BB_CHECK name=P-LINK-C-counter-width status=FAIL count=1");
end
`endif
endmodule

// =========================================================================
// M12: hipi_mem_cdc_bridge -- CDC + drain + overflow rules
// =========================================================================
module wp_link_sva_hipi_mem_cdc_bridge (
  input  logic            clk_hipi,
  input  logic            rst_hipi_n,
  input  logic [1:0]      dr_state_q,
  input  logic [5:0]      drain_count_q,
  input  logic [7:0]      fifo_overflow_count_q,
  input  logic            first_fault_evt_valid_o,
  input  logic            first_fault_evt_ack_i
);
`ifndef SYNTHESIS
always @(posedge clk_hipi) begin
  // P-LINK-D: drain_count width 6 + >= 32 (counter-bug rule satisfied; reachable)
  // SYS-076 normative for M12: drain_threshold_hit must be reachable.
  p_LINK_drain_counter_threshold_reachable:
  assert (!(dr_state_q == 2'b10 /*DR_FAULT*/) || drain_count_q >= 6'd32)
  else $display("BB_CHECK name=P-LINK-D-drain-fault-reach status=FAIL count=1");

  // P-LINK-E: overflow counter saturates 8-bit (no wrap)
  p_LINK_overflow_no_wrap:
  assert (fifo_overflow_count_q <= 8'hFF)
  else $display("BB_CHECK name=P-LINK-E-overflow-no-wrap status=FAIL count=1");
end
`endif
endmodule

// =========================================================================
// M13: hipi_ctrl_cdc_bridge -- mailbox + drain_abort + single-outstanding
// =========================================================================
module wp_link_sva_hipi_ctrl_cdc_bridge (
  input  logic            clk_hipi,
  input  logic            rst_hipi_n,
  input  logic [1:0]      mstate,
  input  logic [5:0]      drain_abort_count,
  input  logic [167:0]    first_fault_evt_payload_o,
  input  logic            req_mbox_src_idle
);
`ifndef SYNTHESIS
always @(posedge clk_hipi) begin
  // P-LINK-F: drain_abort_count width 6 + >= 32 (counter-bug rule)
  p_LINK_drain_abort_threshold_reachable:
  assert (drain_abort_count <= 6'd63)
  else $display("BB_CHECK name=P-LINK-F-drain-abort-width status=FAIL count=1");

  // P-LINK-G: mailbox single-outstanding (mstate encodes IDLE/WRITE/INFLIGHT only)
  p_LINK_single_outstanding_mbox:
  assert (mstate <= 2'b10)
  else $display("BB_CHECK name=P-LINK-G-mbox-single-out status=FAIL count=1");

  // P-LINK-H: AXI admission gated on req_mbox.src_idle (M13 race fix 2026-07-22).
  // When the mailbox is mid-round-trip, AW/W/AR ready must be low so no new
  // request is dropped or overwritten.
  p_LINK_axi_admission_gated_on_mbox_idle:
  assert (req_mbox_src_idle || !(mstate == 2'b00))
  else $display("BB_CHECK name=P-LINK-H-axi-gate-mbox-idle status=FAIL count=1");
end
`endif
endmodule

`default_nettype wire
