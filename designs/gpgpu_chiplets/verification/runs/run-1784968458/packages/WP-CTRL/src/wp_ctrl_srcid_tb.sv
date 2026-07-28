// SPDX-License-Identifier: Apache-2.0
// wp_ctrl_srcid_tb.sv — Directed micro-test for the AXI4 source-ID remap
// (RTL-C-0009 fix-D: AWID/ARID round-trip -> BID/RID conservation).
//
// DUT: real gpgpu_mem_cdc_bridge (M09) — instantiated alone, with its clk_mem
// master port looped back via a minimal AXI4 slave responder that echoes the
// received AWID as BID and ARID as RID. This exercises the real CDC FIFO path
// (clk_gpgpu -> clk_mem for AW/AR, clk_mem -> clk_gpgpu for B/R) that carries
// the IDs, and the scoreboards confirm conservation across the CDC.
//
// The same M09 module is what the production top uses between M08 and M10, so
// a conservation PASS here is a real-DUT observation of the source-ID remap.
//
// RTL-C-0031 (candidate d-463c2bdeef690e42ff2d7719) binding: M09 grew 16 new
// ports (event_epoch_{gpgpu,mem}_i + dual-domain gpgpu/mem first-fault producer
// + ack families). All are bound here (inputs tied inactive, outputs declared
// unused) so the TB compiles cleanly against C31 with no implicit-width or
// unconnected-port warnings.
`default_nettype none
`timescale 1ns/1ps

module wp_ctrl_srcid_tb;
  // Two async clocks for the CDC (500 MHz / 1 GHz, ratio stresses CDC)
  reg clk_gpgpu = 1'b0;
  reg clk_mem   = 1'b0;
  always #1 clk_gpgpu = ~clk_gpgpu;   // 500 MHz
  always #2 clk_mem   = ~clk_mem;     // 250 MHz (different period to stress CDC)

  reg rst_gpgpu_n = 1'b0;
  reg rst_mem_n   = 1'b0;

  initial begin
    #20 rst_gpgpu_n = 1'b1;
    #4  rst_mem_n   = 1'b1;
  end

  // M09 DUT signals
  reg  [7:0]    s_awid;  reg [63:0] s_awaddr; reg [7:0] s_awlen;
  reg  [2:0]    s_awsize; reg [1:0] s_awburst; reg s_awvalid; wire s_awready;
  reg  [1023:0] s_wdata; reg [127:0] s_wstrb; reg s_wlast; reg s_wvalid; wire s_wready;
  wire [7:0]    s_bid; wire [1:0] s_bresp; wire s_bvalid; reg s_bready;
  reg  [7:0]    s_arid; reg [63:0] s_araddr; reg [7:0] s_arlen;
  reg  [2:0]    s_arsize; reg [1:0] s_arburst; reg s_arvalid; wire s_arready;
  wire [7:0]    s_rid; wire [1023:0] s_rdata; wire [1:0] s_rresp; wire s_rlast; wire s_rvalid; reg s_rready;

  wire [7:0]    m_awid; wire [63:0] m_awaddr; wire [7:0] m_awlen;
  wire [2:0]    m_awsize; wire [1:0] m_awburst; wire m_awvalid; reg m_awready;
  wire [1023:0] m_wdata; wire [127:0] m_wstrb; wire m_wlast; wire m_wvalid; reg m_wready;
  reg  [7:0]    m_bid; reg [1:0] m_bresp; reg m_bvalid; wire m_bready;
  wire [7:0]    m_arid; wire [63:0] m_araddr; wire [7:0] m_arlen;
  wire [2:0]    m_arsize; wire [1:0] m_arburst; wire m_arvalid; reg m_arready;
  reg  [7:0]    m_rid; reg [1023:0] m_rdata; reg [1:0] m_rresp; reg m_rlast; reg m_rvalid; wire m_rready;
  wire [7:0]    epoch_id;
  // RTL-C-0031 C31: M09 grew new epoch + dual-domain first-fault producer/ack port
  // families (gpgpu-domain and mem-domain). Declare + bind them explicitly here so
  // the TB compiles against C31 with no implicit-width/unconnected-port warnings.
  // This micro-test only exercises the AXI4 source-ID conservation path; the
  // first-fault families are tied inactive and the dual-domain producer outputs
  // are left unconnected (WP-CTRL's first-fault matrix tests them separately via
  // wp_ctrl_dut_shell). event_epoch_*_i are driven to a small non-zero value so
  // the M09 epoch-ID path is not stuck at POR.
  wire [15:0]  event_epoch_gpgpu = 16'h0001;
  wire [15:0]  event_epoch_mem   = 16'h0001;
  wire         m09_ff_valid_gpgpu;  wire [7:0]  m09_ff_code_gpgpu;
  wire [7:0]   m09_ff_reqid_gpgpu;  wire [63:0] m09_ff_addr_gpgpu;
  wire [31:0]  m09_ff_syndrome_gpgpu; wire [15:0] m09_ff_event_epoch_gpgpu;
  wire         m09_ff_valid_mem;  wire [7:0]  m09_ff_code_mem;
  wire [7:0]   m09_ff_reqid_mem;  wire [63:0] m09_ff_addr_mem;
  wire [31:0]  m09_ff_syndrome_mem; wire [15:0] m09_ff_event_epoch_mem;

  // Initialize all TB-driven inputs to safe quiescent values
  initial begin
    s_awid=0; s_awaddr=0; s_awlen=0; s_awsize=0; s_awburst=0; s_awvalid=0;
    s_wdata=0; s_wstrb=0; s_wlast=0; s_wvalid=0; s_bready=1;
    s_arid=0; s_araddr=0; s_arlen=0; s_arsize=0; s_arburst=0; s_arvalid=0;
    s_rready=1;
    m_awready=1; m_wready=1; m_bvalid=0; m_bid=0; m_bresp=0;
    m_arready=1; m_rvalid=0; m_rid=0; m_rdata=0; m_rresp=0; m_rlast=0;
  end

  // The DUT
  gpgpu_mem_cdc_bridge u_dut (
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .clk_mem(clk_mem),     .rst_mem_n(rst_mem_n),
    .s_axi_awid(s_awid), .s_axi_awaddr(s_awaddr), .s_axi_awlen(s_awlen),
    .s_axi_awsize(s_awsize), .s_axi_awburst(s_awburst), .s_axi_awvalid(s_awvalid),
    .s_axi_awready(s_awready),
    .s_axi_wdata(s_wdata), .s_axi_wstrb(s_wstrb), .s_axi_wlast(s_wlast),
    .s_axi_wvalid(s_wvalid), .s_axi_wready(s_wready),
    .s_axi_bid(s_bid), .s_axi_bresp(s_bresp), .s_axi_bvalid(s_bvalid), .s_axi_bready(s_bready),
    .s_axi_arid(s_arid), .s_axi_araddr(s_araddr), .s_axi_arlen(s_arlen),
    .s_axi_arsize(s_arsize), .s_axi_arburst(s_arburst), .s_axi_arvalid(s_arvalid),
    .s_axi_arready(s_arready),
    .s_axi_rid(s_rid), .s_axi_rdata(s_rdata), .s_axi_rresp(s_rresp),
    .s_axi_rlast(s_rlast), .s_axi_rvalid(s_rvalid), .s_axi_rready(s_rready),
    .m_axi_awid(m_awid), .m_axi_awaddr(m_awaddr), .m_axi_awlen(m_awlen),
    .m_axi_awsize(m_awsize), .m_axi_awburst(m_awburst), .m_axi_awvalid(m_awvalid),
    .m_axi_awready(m_awready),
    .m_axi_wdata(m_wdata), .m_axi_wstrb(m_wstrb), .m_axi_wlast(m_wlast),
    .m_axi_wvalid(m_wvalid), .m_axi_wready(m_wready),
    .m_axi_bid(m_bid), .m_axi_bresp(m_bresp), .m_axi_bvalid(m_bvalid), .m_axi_bready(m_bready),
    .m_axi_arid(m_arid), .m_axi_araddr(m_araddr), .m_axi_arlen(m_arlen),
    .m_axi_arsize(m_arsize), .m_axi_arburst(m_arburst), .m_axi_arvalid(m_arvalid),
    .m_axi_arready(m_arready),
    .m_axi_rid(m_rid), .m_axi_rdata(m_rdata), .m_axi_rresp(m_rresp),
    .m_axi_rlast(m_rlast), .m_axi_rvalid(m_rvalid), .m_axi_rready(m_rready),
    .first_fault_evt_valid_i(1'b0),
    .first_fault_evt_payload_i(168'd0),
    .epoch_reset(1'b0),
    .epoch_id(epoch_id),
    // C31 new ports: epoch + dual-domain first-fault producer/ack families.
    .event_epoch_gpgpu_i(event_epoch_gpgpu),
    .event_epoch_mem_i(event_epoch_mem),
    .m09_first_fault_valid_gpgpu_o          (m09_ff_valid_gpgpu),
    .m09_first_fault_code_gpgpu_o           (m09_ff_code_gpgpu),
    .m09_first_fault_reqid_gpgpu_o          (m09_ff_reqid_gpgpu),
    .m09_first_fault_addr_gpgpu_o           (m09_ff_addr_gpgpu),
    .m09_first_fault_syndrome_gpgpu_o       (m09_ff_syndrome_gpgpu),
    .m09_first_fault_event_epoch_gpgpu_o    (m09_ff_event_epoch_gpgpu),
    .m09_first_fault_ack_gpgpu_i            (1'b0),
    .m09_first_fault_valid_mem_o            (m09_ff_valid_mem),
    .m09_first_fault_code_mem_o             (m09_ff_code_mem),
    .m09_first_fault_reqid_mem_o            (m09_ff_reqid_mem),
    .m09_first_fault_addr_mem_o             (m09_ff_addr_mem),
    .m09_first_fault_syndrome_mem_o         (m09_ff_syndrome_mem),
    .m09_first_fault_event_epoch_mem_o      (m09_ff_event_epoch_mem),
    .m09_first_fault_ack_mem_i              (1'b0)
  );

  // M09 dual-domain first-fault producer outputs are intentionally unused in this
  // source-ID conservation micro-test (they belong to WP-CTRL's first-fault matrix,
  // exercised separately via wp_ctrl_dut_shell). Quiet Verilator's unused-signal
  // lint without altering behavior.
  // lint_off Unused

  // Slave-responder process: when m_axi_awvalid+m_axi_wvalid seen, capture AWID
  // and echo it back on m_bid; same for ARID -> RID. Single outstanding.
  reg [7:0] cap_awid; reg [7:0] cap_arid;
  reg m_seen_aw; reg m_seen_w; reg m_b_pending;
  reg m_seen_ar; reg m_r_pending;
  always @(posedge clk_mem) begin
    if (!rst_mem_n) begin
      m_seen_aw <= 0; m_seen_w <= 0; m_b_pending <= 0;
      m_seen_ar <= 0; m_r_pending <= 0;
    end else begin
      if (m_awvalid && m_awready && !m_seen_aw) begin
        m_seen_aw <= 1; cap_awid <= m_awid;
      end
      if (m_wvalid && m_wready && !m_seen_w) m_seen_w <= 1;
      if (m_seen_aw && m_seen_w && !m_b_pending) begin
        m_b_pending <= 1; m_bid <= cap_awid; m_bresp <= 2'b00; m_bvalid <= 1;
      end
      if (m_bvalid && m_bready) begin
        m_b_pending <= 0; m_bvalid <= 0; m_seen_aw <= 0; m_seen_w <= 0;
      end
      if (m_arvalid && m_arready && !m_seen_ar) begin
        m_seen_ar <= 1; cap_arid <= m_arid;
      end
      if (m_seen_ar && !m_r_pending) begin
        m_r_pending <= 1; m_rid <= cap_arid; m_rdata <= 1024'hCAFEBABE;
        m_rresp <= 2'b00; m_rlast <= 1; m_rvalid <= 1;
      end
      if (m_rvalid && m_rready) begin
        m_r_pending <= 0; m_rvalid <= 0; m_seen_ar <= 0;
      end
    end
  end

  // Test driver: do a write with AWID=0x5A then a read with ARID=0xA5, then
  // check the s_bid/s_rid conservation. Finite watchdog.
  integer errors; integer warnings;
  integer sim_cycles;
  reg [7:0] observed_bid; reg [7:0] observed_rid;
  reg bid_done; reg rid_done; reg w_done; reg r_done;
  initial begin
    errors = 0; warnings = 0; sim_cycles = 0;
    bid_done = 0; rid_done = 0; w_done = 0; r_done = 0;
    observed_bid = 8'hxx; observed_rid = 8'hxx;
    // Wait for both resets to deassert
    wait (rst_gpgpu_n === 1'b1 && rst_mem_n === 1'b1);
    @(posedge clk_gpgpu);
    $display("BB_TEST_BEGIN test_id=WP-CTRL-SRCID-01 seed=0 candidate=RTL-C-0031 run_tag=run-1784968458 package=WP-CTRL");

    // --- Write txn: AWID=0x5A, len=0 (1 beat), W with WSTRB=full ---
    @(posedge clk_gpgpu);
    s_awid <= 8'h5A; s_awaddr <= 64'h4000_0000; s_awlen <= 8'd0;
    s_awsize <= 3'd6; s_awburst <= 2'b01; s_awvalid <= 1'b1;
    s_wdata <= 1024'hDEAD_BEEF; s_wstrb <= 128'hFFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF_FFFF;
    s_wlast <= 1'b1; s_wvalid <= 1'b1;
    s_bready <= 1'b1;
    // Wait for AW+W accept
    while (!(s_awvalid && s_awready)) @(posedge clk_gpgpu);
    s_awvalid <= 1'b0;
    while (!(s_wvalid && s_wready)) @(posedge clk_gpgpu);
    s_wvalid <= 1'b0;
    // Wait for B
    srcid_write_block: begin
      while (!s_bvalid) begin
        @(posedge clk_gpgpu);
        sim_cycles = sim_cycles + 1;
        if (sim_cycles > 200) begin
          $display("BB_CHECK name=write_completion status=FAIL count=0 (B-channel timeout)");
          errors = errors + 1;
          w_done = 1;
          disable srcid_write_block;
        end
      end
      if (!w_done) begin
        observed_bid = s_bid;
        bid_done = 1;
        w_done = 1;
      end
    end

    // --- Read txn: ARID=0xA5 ---
    sim_cycles = 0;
    @(posedge clk_gpgpu);
    s_arid <= 8'hA5; s_araddr <= 64'h4000_0000; s_arlen <= 8'd0;
    s_arsize <= 3'd6; s_arburst <= 2'b01; s_arvalid <= 1'b1;
    s_rready <= 1'b1;
    while (!(s_arvalid && s_arready)) @(posedge clk_gpgpu);
    s_arvalid <= 1'b0;
    srcid_read_block: begin
      while (!s_rvalid) begin
        @(posedge clk_gpgpu);
        sim_cycles = sim_cycles + 1;
        if (sim_cycles > 200) begin
          $display("BB_CHECK name=read_completion status=FAIL count=0 (R-channel timeout)");
          errors = errors + 1;
          r_done = 1;
          disable srcid_read_block;
        end
      end
      if (!r_done) begin
        observed_rid = s_rid;
        rid_done = 1;
        r_done = 1;
      end
    end

    // --- Checks ---
    if (bid_done && observed_bid === 8'h5A)
      $display("BB_CHECK name=bid_conservation status=PASS count=1 (BID=0x%02X == AWID=0x5A)", observed_bid);
    else begin
      $display("BB_CHECK name=bid_conservation status=FAIL count=1 (BID=0x%02X != AWID=0x5A)", observed_bid);
      errors = errors + 1;
    end
    if (rid_done && observed_rid === 8'hA5)
      $display("BB_CHECK name=rid_conservation status=PASS count=1 (RID=0x%02X == ARID=0xA5)", observed_rid);
    else begin
      $display("BB_CHECK name=rid_conservation status=FAIL count=1 (RID=0x%02X != ARID=0xA5)", observed_rid);
      errors = errors + 1;
    end

    if (errors == 0)
      $display("BB_TEST_END verdict=PASS errors=0 warnings=0 sim_time_fs=%0d", $time*1000000);
    else
      $display("BB_TEST_END verdict=FAIL errors=%0d warnings=%0d sim_time_fs=%0d", errors, warnings, $time*1000000);
    $finish;
  end

  // Hard watchdog: never let the sim run unbounded (FINITE_WATCHDOG policy).
  initial begin
    #10000;
    $display("BB_CHECK name=watchdog status=FAIL count=0 (sim exceeded 10000ns)");
    $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0d", 10000*1000000);
    $finish;
  end

endmodule
`default_nettype wire
