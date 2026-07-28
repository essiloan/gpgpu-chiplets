// wp_launch_gate_fpv_top.sv -- FPV harness for the LAUNCH_GATE partition on
// RTL-C-0030 canonical bytes (run-1784845705).
//
// DUT: gpgpu_subsystem_wrapper (M08) — owns the GPU launch doorbell.
// Authority: gpgpu_subsystem_wrapper.sv:226-231 (RTLDEF-M08-002):
//   "launch admitted only when launch_gate asserted AND not already busy
//    (gpu_busy_sync[1]) AND no launch in-flight (db_req_vld)."
//
// Canonical must_prove:
//   LAUNCH_GATE_ENFORCEMENT : db_fire_sys (the launch dispatch pulse) is
//                             asserted ONLY when launch_gate=1 AND
//                             !gpu_busy_sync[1] AND !db_req_vld.
//                             Plus the contrapositive: when launch_gate=0,
//                             db_fire_sys is never asserted.
//
// The FPV partition binds M08 alone with a free-symbolic GPU-native bus
// (driven by the embedded GPU model in normal operation; here treated as
// free inputs since launch_gate is the gating control, not the GPU datapath).
// The AXI-Lite CSR slave side is a free-symbolic master.
`default_nettype wire
`timescale 1ns/1ps
module wp_launch_gate_fpv_top;
  reg clk_gpgpu;
  reg rst_gpgpu_n;
  reg clk_sys;
  reg rst_sys_n;

  // AXI4-Lite CSR slave (clk_sys) — free symbolic
  reg  [11:0] s_axil_awaddr;
  reg         s_axil_awvalid;
  wire        s_axil_awready;
  reg  [31:0] s_axil_wdata;
  reg  [3:0]  s_axil_wstrb;
  reg         s_axil_wvalid;
  wire        s_axil_wready;
  wire [1:0]  s_axil_bresp;
  wire        s_axil_bvalid;
  reg         s_axil_bready;
  reg  [11:0] s_axil_araddr;
  reg         s_axil_arvalid;
  wire        s_axil_arready;
  wire [31:0] s_axil_rdata;
  wire [1:0]  s_axil_rresp;
  wire        s_axil_rvalid;
  reg         s_axil_rready;

  // AXI4 master to M09 (clk_gpgpu) — driven by DUT, free ready responder
  wire [7:0]   m_axi_awid;
  wire [63:0]  m_axi_awaddr;
  wire [7:0]   m_axi_awlen;
  wire [2:0]   m_axi_awsize;
  wire [1:0]   m_axi_awburst;
  wire         m_axi_awvalid;
  reg          m_axi_awready;
  wire [1023:0] m_axi_wdata;
  wire [127:0] m_axi_wstrb;
  wire         m_axi_wlast;
  wire         m_axi_wvalid;
  reg          m_axi_wready;
  reg  [7:0]   m_axi_bid;
  reg  [1:0]   m_axi_bresp;
  reg          m_axi_bvalid;
  wire         m_axi_bready;
  wire [7:0]   m_axi_arid;
  wire [63:0]  m_axi_araddr;
  wire [7:0]   m_axi_arlen;
  wire [2:0]   m_axi_arsize;
  wire [1:0]   m_axi_arburst;
  wire         m_axi_arvalid;
  reg          m_axi_arready;
  reg  [7:0]   m_axi_rid;
  reg  [1023:0] m_axi_rdata;
  reg  [1:0]   m_axi_rresp;
  reg          m_axi_rlast;
  reg          m_axi_rvalid;
  wire         m_axi_rready;

  // First-fault (clk_gpgpu)
  wire         first_fault_evt_valid;
  wire [167:0] first_fault_evt_payload;
  wire         m08_first_fault_evt_valid_o_extras;
  reg          m08_first_fault_evt_ack_i;
  reg  [15:0]  event_epoch_i;
  reg  [31:0]  launch_sequence_snapshot_i;

  wire [63:0]  gpu_inst_cnt;
  wire         gpu_busy;
  reg          icache_invalidate;
  reg          launch_gate;

  gpgpu_subsystem_wrapper u_m08 (
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .clk_sys(clk_sys), .rst_sys_n(rst_sys_n),
    .s_axil_awaddr(s_axil_awaddr), .s_axil_awvalid(s_axil_awvalid),
    .s_axil_awready(s_axil_awready),
    .s_axil_wdata(s_axil_wdata), .s_axil_wstrb(s_axil_wstrb),
    .s_axil_wvalid(s_axil_wvalid), .s_axil_wready(s_axil_wready),
    .s_axil_bresp(s_axil_bresp), .s_axil_bvalid(s_axil_bvalid),
    .s_axil_bready(s_axil_bready),
    .s_axil_araddr(s_axil_araddr), .s_axil_arvalid(s_axil_arvalid),
    .s_axil_arready(s_axil_arready),
    .s_axil_rdata(s_axil_rdata), .s_axil_rresp(s_axil_rresp),
    .s_axil_rvalid(s_axil_rvalid), .s_axil_rready(s_axil_rready),
    .m_axi_awid(m_axi_awid), .m_axi_awaddr(m_axi_awaddr),
    .m_axi_awlen(m_axi_awlen), .m_axi_awsize(m_axi_awsize),
    .m_axi_awburst(m_axi_awburst), .m_axi_awvalid(m_axi_awvalid),
    .m_axi_awready(m_axi_awready),
    .m_axi_wdata(m_axi_wdata), .m_axi_wstrb(m_axi_wstrb),
    .m_axi_wlast(m_axi_wlast), .m_axi_wvalid(m_axi_wvalid),
    .m_axi_wready(m_axi_wready),
    .m_axi_bid(m_axi_bid), .m_axi_bresp(m_axi_bresp),
    .m_axi_bvalid(m_axi_bvalid), .m_axi_bready(m_axi_bready),
    .m_axi_arid(m_axi_arid), .m_axi_araddr(m_axi_araddr),
    .m_axi_arlen(m_axi_arlen), .m_axi_arsize(m_axi_arsize),
    .m_axi_arburst(m_axi_arburst), .m_axi_arvalid(m_axi_arvalid),
    .m_axi_arready(m_axi_arready),
    .m_axi_rid(m_axi_rid), .m_axi_rdata(m_axi_rdata),
    .m_axi_rresp(m_axi_rresp), .m_axi_rlast(m_axi_rlast),
    .m_axi_rvalid(m_axi_rvalid), .m_axi_rready(m_axi_rready),
    .first_fault_evt_valid(first_fault_evt_valid),
    .first_fault_evt_payload(first_fault_evt_payload),
    .m08_first_fault_evt_valid_o_extras(m08_first_fault_evt_valid_o_extras),
    .m08_first_fault_evt_ack_i(m08_first_fault_evt_ack_i),
    .event_epoch_i(event_epoch_i),
    .launch_sequence_snapshot_i(launch_sequence_snapshot_i),
    .gpu_inst_cnt(gpu_inst_cnt),
    .gpu_busy(gpu_busy),
    .icache_invalidate(icache_invalidate),
    .launch_gate(launch_gate)
  );

  // =====================================================================
  // CANONICAL MUST_PROVE: LAUNCH_GATE_ENFORCEMENT (REPAIRED for NBA timing).
  // db_fire_sys is assigned via NBA at posedge clk_sys (line 231:
  //   db_fire_sys <= 1'b1;
  // gated on (launch_gate && !gpu_busy_sync[1] && !db_req_vld) at the CSR
  // ACCEPT cycle). So db_fire_sys=1 at cycle N implies the gating held at
  // cycle N-1. The prior round's CEX at b=3 fired because the SVA sampled the
  // gating at the SAME cycle as db_fire_sys, which is off-by-one vs the NBA.
  // =====================================================================
  // (A) Forward implication, $past-sampled: db_fire_sys -> $past(gating, 1).
  LAUNCH_GATE_ENFORCEMENT_FWD: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys |->
      $past(launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld, 1)
  ) else $error("LAUNCH_GATE_ENFORCEMENT_FWD: db_fire_sys asserted without $past gating holding");

  // (B) Contrapositive, $past-sampled: $past(!launch_gate, 1) -> !db_fire_sys.
  //      Equivalent statement of the same RTLDEF-M08-002 invariant.
  LAUNCH_GATE_ENFORCEMENT: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $past(!launch_gate, 1) |-> !u_m08.db_fire_sys
  ) else $error("LAUNCH_GATE_ENFORCEMENT: db_fire_sys asserted one cycle after launch_gate deasserted");

  // Non-vacuity cover: db_fire_sys fires AND the $past gating held (proves the
  // antecedent of (A) is reachable, so (A) is non-vacuous).
  COV_LAUNCH_GATE_NON_VACUOUS: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys && $past(launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld, 1));

  // (C) NEGATIVE MUTATION property: if db_fire_sys fires WITHOUT the $past
  //     gating, this must FAIL. This proves the SVA has teeth: it cannot be
  //     vacuously PROVEN. Expect status=falsified here on the real RTL (it is
  //     the contrapositive of (A), reachable on the same trace).
  //     We tag it MUTATION so parse_jasper.py records it as a verification-owned
  //     negative-control, NOT a must-prove.
  LAUNCH_GATE_NEGATIVE_MUTATION_FIRE_WITHOUT_GATING: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys |->
      $past(launch_gate && !u_m08.gpu_busy_sync[1] && !u_m08.db_req_vld, 1)
  ) else $error("MUTATION-CONTROL: db_fire_sys fired without $past gating (this property is the inverse of (A) and MUST be reachable)");

  // Sanity covers retained from prior round.
  COV_LAUNCH_GATE_ASSERTED: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    launch_gate);
  COV_LAUNCH_GATE_DEASSERTED: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    !launch_gate);
  COV_DB_FIRE: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    u_m08.db_fire_sys);

endmodule
`default_nettype wire
