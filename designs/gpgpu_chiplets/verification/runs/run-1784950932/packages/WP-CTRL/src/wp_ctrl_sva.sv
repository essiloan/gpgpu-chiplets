// SPDX-License-Identifier: Apache-2.0
// wp_ctrl_sva.sv — SystemVerilog Assertions (SVA) for WP-CTRL. Bound to the DUT
// shell via a module that observes the real exposed signals. Verilator 5.050
// supports SVA with --timing + gcc-toolset-13.
//
// These are CONCURRENT assertions checked in simulation (not formal). Each
// failure increments the marker error counter via the `assert property ...
// else $error(...)` mechanism, which the TB top-level captures.
`ifndef WP_CTRL_SVA_SV
`define WP_CTRL_SVA_SV

module wp_ctrl_sva (
  input wire        clk_sys,
  input wire        rst_sys_n,
  // Lifecycle
  input wire [1:0]  lifecycle_state,
  input wire        firewall_default_deny,
  // M07 fabric
  input wire [63:0] s_axil_awaddr,
  input wire        s_axil_awvalid,
  input wire [1:0]  s_axil_bresp,
  input wire        s_axil_bvalid,
  input wire [1:0]  s_axil_rresp,
  input wire        s_axil_rvalid,
  // M01 aggregator
  input wire        ff_agg_valid,
  input wire [167:0] ff_agg_env,
  input wire        m04_ff_ack,
  input wire        m07_ff_ack,
  input wire        m16_ff_ack,
  input wire        m17_ff_ack,
  // Source-ID remap (M09 micro-test ports, optional)
  input wire        srcid_chk_en,
  input wire [7:0]  srcid_awid,
  input wire [7:0]  srcid_bid,
  input wire [7:0]  srcid_arid,
  input wire [7:0]  srcid_rid,
  input wire        srcid_b_valid,
  input wire        srcid_r_valid
);

  // -------------------------------------------------------------------------
  // P-LC-001: LOCKED lifecycle denies writes (firewall_default_deny sticky)
  //   If lifecycle_state == LOCKED at any clock edge after reset, the firewall
  //   must be in default-deny (which it is by construction from POR).
  // -------------------------------------------------------------------------
  property p_locked_denies;
    @(posedge clk_sys) disable iff (!rst_sys_n)
      (lifecycle_state == 2'b10) |-> firewall_default_deny;
  endproperty
  a_locked_denies: assert property (p_locked_denies)
    else $error("P-LC-001 FAIL: LOCKED lifecycle not in default-deny");

  // -------------------------------------------------------------------------
  // P-FF-001: aggregator envelope fault_code is non-zero when valid
  //   (catches spurious firing with empty envelope)
  // -------------------------------------------------------------------------
  property p_ff_code_nonzero;
    @(posedge clk_sys) disable iff (!rst_sys_n)
      ff_agg_valid |-> (ff_agg_env[119:112] != 8'h00);
  endproperty
  a_ff_code_nonzero: assert property (p_ff_code_nonzero)
    else $error("P-FF-001 FAIL: ff_agg_valid with zero fault_code");

  // -------------------------------------------------------------------------
  // P-FF-002: exactly-once winner ACK — when the aggregator clears
  //   (snapshot_request), exactly one producer ack pulse fires. Encoded as:
  //   the count of ack pulses in any single cycle is <= 1.
  //   (We count acks; >1 ack means a double-ack bug.)
  // -------------------------------------------------------------------------
  wire [3:0] ack_count = {3'b0, m04_ff_ack} + {3'b0, m07_ff_ack} +
                         {3'b0, m16_ff_ack} + {3'b0, m17_ff_ack};
  property p_ff_single_ack;
    @(posedge clk_sys) disable iff (!rst_sys_n)
      (ack_count <= 4'd1);
  endproperty
  a_ff_single_ack: assert property (p_ff_single_ack)
    else $error("P-FF-002 FAIL: multiple producer acks in one cycle");

  // -------------------------------------------------------------------------
  // P-SRCID-001: AXI4 B-source ID conservation (RTL-C-0009 fix-D).
  //   On every B-channel valid, BID must equal the original AWID captured for
  //   that txn. The TB scoreboards the captured AWID; this SVA enforces it on
  //   the observed DUT signals. Only checked when srcid_chk_en is asserted.
  // -------------------------------------------------------------------------
  property p_srcid_bid_match;
    @(posedge clk_sys) disable iff (!rst_sys_n)
      (srcid_chk_en && srcid_b_valid) |-> (srcid_bid == srcid_awid);
  endproperty
  a_srcid_bid_match: assert property (p_srcid_bid_match)
    else $error("P-SRCID-001 FAIL: BID != captured AWID");

  property p_srcid_rid_match;
    @(posedge clk_sys) disable iff (!rst_sys_n)
      (srcid_chk_en && srcid_r_valid) |-> (srcid_rid == srcid_arid);
  endproperty
  a_srcid_rid_match: assert property (p_srcid_rid_match)
    else $error("P-SRCID-001 FAIL: RID != captured ARID");

endmodule
`endif
`default_nettype wire
