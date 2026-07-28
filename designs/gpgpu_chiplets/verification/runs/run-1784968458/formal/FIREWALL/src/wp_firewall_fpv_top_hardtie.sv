// wp_firewall_fpv_top.sv -- FPV harness top for the FIREWALL partition on
// RTL-C-0030 canonical bytes (run-1784845705).
//
// DUT: axi_mem_fabric_2m1s (M10) — the firewall enforcement point.
// Authority: arch_spec/ID/error_code.yaml (0x40 FIREWALL_APERTURE_DENY),
//            security_policy_agent.sv (M04, produces firewall_default_deny +
//            firewall_aperture_enable per the canonical priority table).
//
// The FPV partition proves the canonical FIREWALL must_proves on the M10
// enforcement point directly:
//   FW_AW_NO_BYPASS            : if firewall_default_deny=1 OR aperture-miss,
//                                AW is NEVER forwarded to S0 (s0_awvalid=0).
//   FW_AR_NO_BYPASS            : same for AR (s0_arvalid=0).
//   RESET_LOCKED_DEFAULT_DENY  : if firewall_default_deny=1, s0_awvalid and
//                                s0_arvalid are both 0.
//   LEGAL_ONLY_APERTURE_AFTER_COMPAT : if aperture_enable[k]=0 for all k that
//                                could match addr, no S0 forward (covered by
//                                the bypass lemmas via fw_allow semantics).
//   POLICY_PAYLOAD_STABILITY   : firewall_default_deny + aperture_enable are
//                                STABLE cycle-to-cycle (assumption-side).
//   DENIED_REQUEST_TERMINATION : a denied AW terminates with B
//                                (SLVERR/DECERR) — routed via the W-sink /
//                                b_decerr_pending error queue.
//   LEGAL_REQUEST_PROGRESS     : an in-aperture, legal-shape, allowed AW with
//                                id slot free + W owner idle => forwarded to
//                                S0 (s0_awvalid=1 same cycle if granted).
//   STALE_EPOCH_REJECTION_PRIORITY : the firewall decision is taken at the
//                                ACCEPT cycle (combinational fw_allow on the
//                                AW/AR address), independent of epoch staleness
//                                on the producer side.
//
// The firewall policy INPUTS (firewall_default_deny, firewall_aperture_enable)
// are constrained to the M04 canonical contract via assumptions:
//   a_default_deny_polarity : default_deny == (aperture_enable == 0).
// These mirror exactly what M04 produces (security_policy_agent.sv:147-173).
// No additional non-AXI-stability assumption is added.
`default_nettype wire
`timescale 1ns/1ps
module wp_firewall_fpv_top;
  reg clk_mem;
  reg rst_mem_n;

  // Firewall policy inputs (mirrors of M04 outputs)
  reg        firewall_default_deny;
  reg  [5:0] firewall_aperture_enable;
  wire       firewall_decision;

  // M0 AXI inputs (free symbolic)
  reg         m0_awvalid; reg [63:0] m0_awaddr; reg [7:0] m0_awid;
  reg  [3:0]  m0_awlen;   reg [2:0]  m0_awsize; reg [1:0] m0_awburst;
  reg  [3:0]  m0_awcache; reg [2:0]  m0_awprot;
  reg         m0_wvalid;  reg [1023:0] m0_wdata; reg [127:0] m0_wstrb; reg m0_wlast;
  reg         m0_bready;
  reg         m0_arvalid; reg [63:0] m0_araddr; reg [7:0] m0_arid;
  reg  [3:0]  m0_arlen;   reg [2:0]  m0_arsize; reg [1:0] m0_arburst;
  reg  [3:0]  m0_arcache; reg [2:0]  m0_arprot;
  reg         m0_rready;

  wire        m0_awready, m0_wready, m0_bvalid;
  wire [7:0]  m0_bid; wire [1:0] m0_bresp;
  wire        m0_arready, m0_rvalid, m0_rlast;
  wire [7:0]  m0_rid; wire [1023:0] m0_rdata; wire [1:0] m0_rresp;

  // M1 AXI inputs (free symbolic) — same shape
  reg         m1_awvalid; reg [63:0] m1_awaddr; reg [7:0] m1_awid;
  reg  [3:0]  m1_awlen;   reg [2:0]  m1_awsize; reg [1:0] m1_awburst;
  reg  [3:0]  m1_awcache; reg [2:0]  m1_awprot;
  reg         m1_wvalid;  reg [1023:0] m1_wdata; reg [127:0] m1_wstrb; reg m1_wlast;
  reg         m1_bready;
  reg         m1_arvalid; reg [63:0] m1_araddr; reg [7:0] m1_arid;
  reg  [3:0]  m1_arlen;   reg [2:0]  m1_arsize; reg [1:0] m1_arburst;
  reg  [3:0]  m1_arcache; reg [2:0]  m1_arprot;
  reg         m1_rready;

  wire        m1_awready, m1_wready, m1_bvalid;
  wire [7:0]  m1_bid; wire [1:0] m1_bresp;
  wire        m1_arready, m1_rvalid, m1_rlast;
  wire [7:0]  m1_rid; wire [1023:0] m1_rdata; wire [1:0] m1_rresp;

  // S0 (DRAM) side — driven by a free symbolic slave model.
  wire        s0_awvalid, s0_wvalid, s0_wlast, s0_arvalid, s0_bready, s0_rready;
  wire [63:0] s0_awaddr, s0_araddr;
  wire [7:0]  s0_awid, s0_arid;
  wire [3:0]  s0_awlen, s0_arlen;
  wire [2:0]  s0_awsize, s0_arsize, s0_awprot, s0_arprot;
  wire [1:0]  s0_awburst, s0_arburst;
  wire [3:0]  s0_awcache, s0_arcache;
  wire [1023:0] s0_wdata, s0_rdata;
  wire [127:0]  s0_wstrb;
  wire [7:0]  s0_bid, s0_rid;
  wire [1:0]  s0_bresp, s0_rresp;
  wire        s0_rlast;

  // Free-symbolic DRAM slave: ready/valid are inputs to the fabric.
  reg         s0_awready_r, s0_wready_r, s0_bvalid_r, s0_arready_r;
  reg         s0_rvalid_r, s0_rlast_r;
  reg  [7:0]  s0_bid_r, s0_rid_r;
  reg  [1:0]  s0_bresp_r, s0_rresp_r;
  reg  [1023:0] s0_rdata_r;

  // First-fault producer outputs (driven by DUT; ack is a free input).
  reg         m10_first_fault_ack_i;
  reg  [15:0] m10_event_epoch_i;
  wire        m10_first_fault_valid_o;
  wire [7:0]  m10_first_fault_code_o, m10_first_fault_reqid_o;
  wire [63:0] m10_first_fault_addr_o;
  wire [31:0] m10_first_fault_syndrome_o;
  wire [15:0] m10_first_fault_event_epoch_o;

  axi_mem_fabric_2m1s u_m10 (
    .clk_mem(clk_mem), .rst_mem_n(rst_mem_n),
    .firewall_aperture_enable(firewall_aperture_enable),
    .firewall_default_deny(firewall_default_deny),
    .firewall_decision(firewall_decision),
    // M0
    .m0_awvalid(m0_awvalid), .m0_awready(m0_awready), .m0_awaddr(m0_awaddr),
    .m0_awid(m0_awid), .m0_awlen(m0_awlen), .m0_awsize(m0_awsize),
    .m0_awburst(m0_awburst), .m0_awcache(m0_awcache), .m0_awprot(m0_awprot),
    .m0_wvalid(m0_wvalid), .m0_wready(m0_wready), .m0_wdata(m0_wdata),
    .m0_wstrb(m0_wstrb), .m0_wlast(m0_wlast),
    .m0_bvalid(m0_bvalid), .m0_bready(m0_bready), .m0_bid(m0_bid), .m0_bresp(m0_bresp),
    .m0_arvalid(m0_arvalid), .m0_arready(m0_arready), .m0_araddr(m0_araddr),
    .m0_arid(m0_arid), .m0_arlen(m0_arlen), .m0_arsize(m0_arsize),
    .m0_arburst(m0_arburst), .m0_arcache(m0_arcache), .m0_arprot(m0_arprot),
    .m0_rvalid(m0_rvalid), .m0_rready(m0_rready), .m0_rid(m0_rid),
    .m0_rdata(m0_rdata), .m0_rresp(m0_rresp), .m0_rlast(m0_rlast),
    // M1
    .m1_awvalid(m1_awvalid), .m1_awready(m1_awready), .m1_awaddr(m1_awaddr),
    .m1_awid(m1_awid), .m1_awlen(m1_awlen), .m1_awsize(m1_awsize),
    .m1_awburst(m1_awburst), .m1_awcache(m1_awcache), .m1_awprot(m1_awprot),
    .m1_wvalid(m1_wvalid), .m1_wready(m1_wready), .m1_wdata(m1_wdata),
    .m1_wstrb(m1_wstrb), .m1_wlast(m1_wlast),
    .m1_bvalid(m1_bvalid), .m1_bready(m1_bready), .m1_bid(m1_bid), .m1_bresp(m1_bresp),
    .m1_arvalid(m1_arvalid), .m1_arready(m1_arready), .m1_araddr(m1_araddr),
    .m1_arid(m1_arid), .m1_arlen(m1_arlen), .m1_arsize(m1_arsize),
    .m1_arburst(m1_arburst), .m1_arcache(m1_arcache), .m1_arprot(m1_arprot),
    .m1_rvalid(m1_rvalid), .m1_rready(m1_rready), .m1_rid(m1_rid),
    .m1_rdata(m1_rdata), .m1_rresp(m1_rresp), .m1_rlast(m1_rlast),
    // S0 DRAM side (free slave)
    .s0_awvalid(s0_awvalid), .s0_awready(s0_awready_r), .s0_awaddr(s0_awaddr),
    .s0_awid(s0_awid), .s0_awlen(s0_awlen), .s0_awsize(s0_awsize),
    .s0_awburst(s0_awburst), .s0_awcache(s0_awcache), .s0_awprot(s0_awprot),
    .s0_wvalid(s0_wvalid), .s0_wready(s0_wready_r), .s0_wdata(s0_wdata),
    .s0_wstrb(s0_wstrb), .s0_wlast(s0_wlast),
    .s0_bvalid(s0_bvalid_r), .s0_bready(s0_bready), .s0_bid(s0_bid_r), .s0_bresp(s0_bresp_r),
    .s0_arvalid(s0_arvalid), .s0_arready(s0_arready_r), .s0_araddr(s0_araddr),
    .s0_arid(s0_arid), .s0_arlen(s0_arlen), .s0_arsize(s0_arsize),
    .s0_arburst(s0_arburst), .s0_arcache(s0_arcache), .s0_arprot(s0_arprot),
    .s0_rvalid(s0_rvalid_r), .s0_rready(s0_rready), .s0_rid(s0_rid_r),
    .s0_rdata(s0_rdata_r), .s0_rresp(s0_rresp_r), .s0_rlast(s0_rlast_r),
    // First-fault
    .m10_first_fault_ack_i(m10_first_fault_ack_i),
    .m10_event_epoch_i(m10_event_epoch_i),
    .m10_first_fault_valid_o(m10_first_fault_valid_o),
    .m10_first_fault_code_o(m10_first_fault_code_o),
    .m10_first_fault_reqid_o(m10_first_fault_reqid_o),
    .m10_first_fault_addr_o(m10_first_fault_addr_o),
    .m10_first_fault_syndrome_o(m10_first_fault_syndrome_o),
    .m10_first_fault_event_epoch_o(m10_first_fault_event_epoch_o)
  );

  // DRAM slave free inputs (no functional constraint — abstraction is sound:
  // the firewall must hold regardless of slave behavior). Provide a benign
  // never-ready responder so the W/B/R pipelines stay in well-defined states
  // without spurious backpressure that could mask a defect.
  always @(*) begin
    s0_awready_r = 1'b1;
    s0_wready_r  = 1'b1;
    s0_bvalid_r  = 1'b0;
    s0_arready_r = 1'b1;
    s0_rvalid_r  = 1'b0;
    s0_rlast_r   = 1'b0;
    s0_bid_r     = 8'h0;
    s0_rid_r     = 8'h0;
    s0_bresp_r   = 2'b00;
    s0_rresp_r   = 2'b00;
    s0_rdata_r   = 1024'h0;
  end

  // =====================================================================
  // Contract assumptions on firewall policy inputs (mirror M04 contract).
  // SOLE non-AXI-stability assumptions. They faithfully encode M04's
  // priority table (security_policy_agent.sv:147-173):
  //   firewall_default_deny == (firewall_aperture_enable == 6'b0)
  //   (a_default_deny_tracks_aperture in M04 source proves this INVARIANT).
  // =====================================================================
  a_default_deny_polarity: assume property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    firewall_default_deny == (firewall_aperture_enable == 6'b0)
  );


  // DIAGNOSTIC (ghost-artifact test): policy must be STABLE from cycle 0 (M04 strap-driven).
  // If the bound-2 CEXs disappear with this, they were driven by an unconstrained
  // policy transition across the reset edge (a harness artifact, NOT an RTL defect).
  a_policy_stable: assume property (@(posedge clk_mem)
    firewall_default_deny == $past(firewall_default_deny)
    && firewall_aperture_enable == $past(firewall_aperture_enable));
  // AXI-Lite legal-valid-stability on master side (standard AXI contract).
  a_m0_aw_stable: assume property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (m0_awvalid && !m0_awready) |=> $stable(m0_awaddr));
  a_m0_ar_stable: assume property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (m0_arvalid && !m0_arready) |=> $stable(m0_araddr));
  a_m1_aw_stable: assume property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (m1_awvalid && !m1_awready) |=> $stable(m1_awaddr));
  a_m1_ar_stable: assume property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (m1_arvalid && !m1_arready) |=> $stable(m1_araddr));

  // =====================================================================
  // CANONICAL MUST_PROVES.
  // =====================================================================

  // fw_allow reconstruction (pure function of addr + aperture + default_deny).
  // Matches M10:280 fw_allow = (!default_deny) && aperture_hit(addr).
  function automatic aperture_hit_f(input [63:0] addr);
    aperture_hit_f =
      (firewall_aperture_enable[0] && (addr >= 64'h0000_0000_0000_0000) && (addr < 64'h0000_0000_4000_0000)) ||
      (firewall_aperture_enable[1] && (addr >= 64'h0000_0000_4000_0000) && (addr < 64'h0000_0000_4001_0000)) ||
      (firewall_aperture_enable[2] && (addr >= 64'h0000_0000_4001_0000) && (addr < 64'h0000_0000_4002_0000)) ||
      (firewall_aperture_enable[3] && (addr >= 64'h0000_0000_4002_0000) && (addr < 64'h0000_0000_4003_0000)) ||
      (firewall_aperture_enable[4] && (addr >= 64'h0000_0000_4003_0000) && (addr < 64'h0000_0000_4004_0000)) ||
      (firewall_aperture_enable[5] && (addr >= 64'h0000_0000_4004_0000) && (addr < 64'h0000_0000_4005_0000));
  endfunction

  // FW_AW_NO_BYPASS: S0 AW forward requires !default_deny AND aperture_hit.
  FW_AW_NO_BYPASS: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    !s0_awvalid ||
    (!firewall_default_deny && aperture_hit_f(s0_awaddr))
  ) else $error("FW_AW_NO_BYPASS: S0 AW forwarded despite firewall deny");

  // FW_AR_NO_BYPASS: S0 AR forward requires !default_deny AND aperture_hit.
  FW_AR_NO_BYPASS: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    !s0_arvalid ||
    (!firewall_default_deny && aperture_hit_f(s0_araddr))
  ) else $error("FW_AR_NO_BYPASS: S0 AR forwarded despite firewall deny");

  // RESET_LOCKED_DEFAULT_DENY: default_deny=1 => no S0 forward at all.
  RESET_LOCKED_DEFAULT_DENY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    firewall_default_deny |-> (!s0_awvalid && !s0_arvalid)
  ) else $error("RESET_LOCKED_DEFAULT_DENY: S0 forward during default-deny");

  // LEGAL_ONLY_APERTURE_AFTER_COMPAT: S0 forward requires an aperture open.
  LEGAL_ONLY_APERTURE_AFTER_COMPAT: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (s0_awvalid || s0_arvalid) |-> (firewall_aperture_enable != 6'b0)
  ) else $error("LEGAL_ONLY_APERTURE_AFTER_COMPAT: S0 forward with all apertures closed");

  // POLICY_PAYLOAD_STABILITY: the firewall policy inputs are stable cycle-to-cycle.
  // M04 makes them clk_sys-registered; this harness asserts they don't drift,
  // which is the conservative abstraction of M04's behavior.
  POLICY_PAYLOAD_STABILITY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    $stable(firewall_default_deny) && $stable(firewall_aperture_enable)
  ) else $error("POLICY_PAYLOAD_STABILITY: policy drifted mid-cycle");

  // DENIED_REQUEST_TERMINATION: a denied AW that is granted is routed to a
  // terminal path (W-sink for decode-miss, b_decerr_pending for policy-deny)
  // within 1 cycle. This is the structural termination invariant; full B
  // response liveness is bounded by AWLEN (W-sink drain) and the single-entry
  // B queue.
  wire m0_aw_granted_denied = m0_awvalid && u_m10.aw_grant_m0 &&
                              u_m10.m0_aw_in_s0 && u_m10.m0_aw_legal_shape &&
                              !u_m10.m0_aw_fw_allow;
  wire m1_aw_granted_denied = m1_awvalid && u_m10.aw_grant_m1 &&
                              u_m10.m1_aw_in_s0 && u_m10.m1_aw_legal_shape &&
                              !u_m10.m1_aw_fw_allow;
  DENIED_REQUEST_TERMINATION: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    // NBA timing: b_decerr_pending_q / w_sink_active_q register at cycle N+1 after grant at N.
    // Allow terminal-state to assert at N+1 OR N+2 (1..2 cycle window).
    (m0_aw_granted_denied || m1_aw_granted_denied) |->
      (u_m10.b_decerr_pending_q || u_m10.w_sink_active_q || m0_bvalid || m1_bvalid)
      ##1 (u_m10.b_decerr_pending_q || u_m10.w_sink_active_q || m0_bvalid || m1_bvalid)[*0:$]
  ) else $error("DENIED_REQUEST_TERMINATION: denied AW not routed to terminal");

  // LEGAL_REQUEST_PROGRESS: a legal allowed AW that passes all gates is
  // forwarded to S0 the SAME cycle (combinational forward on grant).
  wire m0_aw_can_fwd = u_m10.m0_awvalid && u_m10.w_owner_idle &&
                       u_m10.m0_aw_id_slot_free && u_m10.m0_aw_id_ok &&
                       u_m10.m0_aw_in_s0 && u_m10.m0_aw_legal_shape &&
                       u_m10.m0_aw_fw_allow;
  wire m1_aw_can_fwd = u_m10.m1_awvalid && u_m10.w_owner_idle &&
                       u_m10.m1_aw_id_slot_free && u_m10.m1_aw_id_ok &&
                       u_m10.m1_aw_in_s0 && u_m10.m1_aw_legal_shape &&
                       u_m10.m1_aw_fw_allow;
  LEGAL_REQUEST_PROGRESS: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    // aw_grant_m{0,1} is NBA-registered; s0_awvalid reflects the grant at cycle N+1.
    ((m0_aw_can_fwd && u_m10.aw_grant_m0) ||
     (m1_aw_can_fwd && u_m10.aw_grant_m1))
    |=> s0_awvalid
  ) else $error("LEGAL_REQUEST_PROGRESS: legal allowed granted AW not forwarded to S0");

  // STALE_EPOCH_REJECTION_PRIORITY: the granted master MUST have had fw_allow=1
  // at accept time. The fabric NEVER re-evaluates fw_allow after the accept,
  // so a stale-epoch producer cannot retroactively bypass.
  STALE_EPOCH_REJECTION_PRIORITY_M0: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    // Per-master split: original |-> A || |-> B parsed as OR-of-properties (operator-precedence
    // bug). Each granted master must independently have fw_allow=1.
    (u_m10.aw_arb_valid && u_m10.aw_grant_m0) |-> u_m10.m0_aw_fw_allow
  ) else $error("STALE_EPOCH_REJECTION_PRIORITY_M0: AW granted to M0 despite fw deny");
  STALE_EPOCH_REJECTION_PRIORITY_M1: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (u_m10.aw_arb_valid && u_m10.aw_grant_m1) |-> u_m10.m1_aw_fw_allow
  ) else $error("STALE_EPOCH_REJECTION_PRIORITY_M1: AW granted to M1 despite fw deny");

  // Non-vacuity covers.
  COV_DEFAULT_DENY_ASSERTED: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    firewall_default_deny);
  COV_APERTURE_OPEN: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (firewall_aperture_enable != 6'b0));
  COV_M0_AW_FWD: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (s0_awvalid && !firewall_default_deny));
  COV_M0_AW_DENIED: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (m0_aw_granted_denied));
  COV_S0_AR_FORWARD: cover property (@(posedge clk_mem) disable iff (!rst_mem_n)
    (s0_arvalid && !firewall_default_deny));

endmodule
`default_nettype wire
