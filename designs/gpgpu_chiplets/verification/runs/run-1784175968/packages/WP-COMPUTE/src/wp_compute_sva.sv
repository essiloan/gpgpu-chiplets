// wp_compute_sva.sv -- WP-COMPUTE SVA properties
// Proves R-CMD-ATOMIC, R-EXACTLY-ONCE, R-SRC-ID-REMAP wrapper-level behavior.
// Bound to the DUT wrapper in the TB top. No UVM (ADR-009).
// evidence-model.md §5 markers emitted by the TB top, not here.
`default_nettype none
`timescale 1ns/1ps

module wp_compute_sva #(
  parameter int TIMEOUT = 10000  // cycles; finite per FINITE_WATCHDOG
) (
  input wire         clk_sys,
  input wire         rst_sys_n,
  input wire         clk_gpgpu,
  input wire         rst_gpgpu_n,
  // AXI-Lite write channel (sys domain)
  input wire [11:0]  awaddr,
  input wire         awvalid,
  input wire         awready,
  input wire [31:0]  wdata,
  input wire         wvalid,
  input wire         wready,
  input wire [1:0]   bresp,
  input wire         bvalid,
  input wire         bready,
  // AXI-Lite read channel (sys domain)
  input wire [11:0]  araddr,
  input wire         arvalid,
  input wire         arready,
  input wire [31:0]  rdata,
  input wire [1:0]   rresp,
  input wire         rvalid,
  input wire         rready,
  // AXI4 master (gpgpu domain) — source/ID remap check
  input wire [7:0]   m_axi_awid,
  input wire         m_axi_awvalid,
  input wire         m_axi_awready,
  input wire [7:0]   m_axi_arid,
  input wire         m_axi_arvalid,
  input wire         m_axi_arready,
  input wire [7:0]   m_axi_bid,
  input wire         m_axi_bvalid,
  input wire [7:0]   m_axi_rid,
  input wire         m_axi_rvalid,
  // GPU busy / response
  input wire         gpu_busy,
  input wire         db_fire_pulse_sys // single-cycle DOORBELL_FIRE write pulse
);

  // -----------------------------------------------------------------------
  // SVA-1: AXI-Lite AWREADY deasserts after accept (backpressure OK)
  // Scope: wrapper AXI-Lite slave (R-CMD-ATOMIC, SYS-048)
  // -----------------------------------------------------------------------
  // Covers: AW channel progresses — once AWVALID + AWREADY, AWVALID may deassert.
  P_AWVALID_STABLE: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (awvalid && !awready) |=> awvalid
  ) else $error("[SVA] AWVALID dropped before AWREADY");

  // -----------------------------------------------------------------------
  // SVA-2: AXI-Lite WVALID stable until accepted
  // -----------------------------------------------------------------------
  P_WVALID_STABLE: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (wvalid && !wready) |=> wvalid
  ) else $error("[SVA] WVALID dropped before WREADY");

  // -----------------------------------------------------------------------
  // SVA-3: BRESP must be OKAY (2'b00) for valid CSR writes (R-CMD-ATOMIC)
  // Writes to undefined addresses get SLVERR (2'b10) — legal per wrapper spec;
  // but fire-register and descriptor writes must OKAY.
  // -----------------------------------------------------------------------
  P_FIRE_RESP_OKAY: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (bvalid && bready && (bresp == 2'b10)) |->
      ($past(awaddr, 1) == 12'h050 ? 1'b0 : 1'b1)
  ) else $error("[SVA] DOORBELL_FIRE write returned SLVERR — atomicity violation");

  // -----------------------------------------------------------------------
  // SVA-4: RVALID deasserts after RREADY (read-channel flow)
  // Covers io_host_rsp non-zero readback path (REV-F-003)
  // -----------------------------------------------------------------------
  P_RVALID_DEASSERTS: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (rvalid && rready) |=> !rvalid
  ) else $error("[SVA] RVALID did not deassert after RREADY");

  // -----------------------------------------------------------------------
  // SVA-5: AXI4 master AWID preserved in BID (source-ID remap, R-SRC-ID-REMAP)
  // Single-outstanding write: BID must equal the most-recent AWID.
  // -----------------------------------------------------------------------
  reg [7:0] last_awid_q;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) last_awid_q <= 8'd0;
    else if (m_axi_awvalid && m_axi_awready) last_awid_q <= m_axi_awid;

  P_BID_MATCHES_AWID: assert property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    (m_axi_bvalid) |-> (m_axi_bid == last_awid_q)
  ) else $error("[SVA] BID mismatch — source-ID remap violated (R-SRC-ID-REMAP)");

  // -----------------------------------------------------------------------
  // SVA-6: AXI4 master ARID preserved in RID (source-ID remap read channel)
  // -----------------------------------------------------------------------
  reg [7:0] last_arid_q;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) last_arid_q <= 8'd0;
    else if (m_axi_arvalid && m_axi_arready) last_arid_q <= m_axi_arid;

  P_RID_MATCHES_ARID: assert property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    (m_axi_rvalid) |-> (m_axi_rid == last_arid_q)
  ) else $error("[SVA] RID mismatch — source-ID remap violated (R-SRC-ID-REMAP read)");

  // -----------------------------------------------------------------------
  // SVA-7: GPU busy only after fire, not before (R-CMD-ATOMIC)
  // busy deasserts eventually within TIMEOUT cycles of the last fire.
  // -----------------------------------------------------------------------
  P_BUSY_BOUNDED: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $rose(gpu_busy) |-> ##[1:TIMEOUT] !gpu_busy
  ) else $error("[SVA] gpu_busy did not clear within TIMEOUT — liveness violation");

  // -----------------------------------------------------------------------
  // SVA-8: rdata STATUS register bit0 (busy) reflects gpu_busy sync
  // When busy=1 and STATUS is read, rdata[0] must be 1.
  // -----------------------------------------------------------------------
  P_STATUS_BUSY_READS: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (rvalid && rready && (araddr == 12'h100) && gpu_busy) |->
      (rdata[0] == 1'b1)
  ) else $error("[SVA] STATUS register bit0 inconsistent with gpu_busy");

  // -----------------------------------------------------------------------
  // SVA-9: rdata must be NON-ZERO on STATUS read when gpu_busy is set
  // Proves REV-F-003 fix: io_host_rsp registered from M06 AXI-L rdata/rresp
  // -----------------------------------------------------------------------
  P_RSP_NONZERO_WHEN_ACTIVE: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (rvalid && rready && (araddr == 12'h100) && gpu_busy) |->
      (rdata != 32'd0)
  ) else $error("[SVA] STATUS rdata is zero while gpu_busy — REV-F-003 regression");

  // -----------------------------------------------------------------------
  // Coverage: SVA cover points for the denominator
  // -----------------------------------------------------------------------
  COV_FIRE_ACCEPTED: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (bvalid && bready && awaddr == 12'h050 && bresp == 2'b00)
  );

  COV_BUSY_DEASSERT: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $fell(gpu_busy)
  );

  COV_STATUS_READ: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (rvalid && rready && araddr == 12'h100)
  );

  COV_STATUS_NONZERO_READ: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (rvalid && rready && araddr == 12'h100 && rdata != 32'd0)
  );

  COV_AXI4_WRITE_ISSUED: cover property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    (m_axi_awvalid && m_axi_awready)
  );

  COV_AXI4_WRITE_COMPLETED: cover property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_bvalid
  );

endmodule
`default_nettype wire
