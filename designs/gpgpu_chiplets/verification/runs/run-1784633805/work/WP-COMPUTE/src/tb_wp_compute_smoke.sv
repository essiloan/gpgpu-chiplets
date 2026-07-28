// tb_wp_compute_smoke.sv -- WP-COMPUTE smoke / self-test TB
//
// Minimal build-proof + marker-fire test. Confirms the package compiles and
// emits BB_TEST_BEGIN/CHECK/END markers on a tiny stimulus. NOT a coverage
// driver.
//
// SINGLE-INSTANCE topology: only gpgpu_subsystem_wrapper is instantiated; the
// frozen GPU.sv (behavioral gpu_stub.sv) is instantiated INTERNALLY by the
// wrapper as `u_gpu`. The TB drives the wrapper's external boundary only
// (AXI-Lite CSR, AXI4 mem responder, icache_invalidate).
//
// Watchdog: 20000 clk_sys cycles. test_id: WP-COMPUTE-SMOKE-000 (directed).
// verif_candidate_id: VER-C-RTL-C-0020 / run_tag: run-1784633805
`default_nettype none
`timescale 1ns/1ps

module tb_wp_compute_smoke;
  reg clk_sys, clk_gpgpu, rst_sys_n, rst_gpgpu_n;
  initial clk_sys = 0;  always #2.0 clk_sys = ~clk_sys;
  initial clk_gpgpu = 0; always #1.0 clk_gpgpu = ~clk_gpgpu;

  integer watchdog_cnt; initial watchdog_cnt = 0;
  always @(posedge clk_sys) begin
    watchdog_cnt <= watchdog_cnt + 1;
    if (watchdog_cnt >= 20000) begin
      $display("BB_CHECK name=SMOKE_WATCHDOG status=fail count=1");
      $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t", $time*1000);
      $display("VERILATOR_RUN_COMPLETE");
      $display("exit:1");
      $finish;
    end
  end

  reg  [11:0] s_axil_awaddr; reg s_axil_awvalid; wire s_axil_awready;
  reg  [31:0] s_axil_wdata;  reg [3:0] s_axil_wstrb; reg s_axil_wvalid; wire s_axil_wready;
  wire [1:0]  s_axil_bresp;  wire s_axil_bvalid; reg s_axil_bready;
  reg  [11:0] s_axil_araddr; reg s_axil_arvalid; wire s_axil_arready;
  wire [31:0] s_axil_rdata;  wire [1:0] s_axil_rresp; wire s_axil_rvalid; reg s_axil_rready;

  wire [7:0]    m_axi_awid, m_axi_arid;
  wire [63:0]   m_axi_awaddr, m_axi_araddr;
  wire [7:0]    m_axi_awlen, m_axi_arlen;
  wire [2:0]    m_axi_awsize, m_axi_arsize;
  wire [1:0]    m_axi_awburst, m_axi_arburst;
  wire          m_axi_awvalid, m_axi_wvalid, m_axi_wlast, m_axi_arvalid;
  reg           m_axi_awready, m_axi_wready, m_axi_arready;
  wire [1023:0] m_axi_wdata;
  reg  [1023:0] m_axi_rdata;
  wire [127:0]  m_axi_wstrb;
  reg  [7:0]    m_axi_bid, m_axi_rid;
  reg  [1:0]    m_axi_bresp, m_axi_rresp;
  reg           m_axi_bvalid, m_axi_rlast, m_axi_rvalid;
  wire          m_axi_bready, m_axi_rready;

  wire          first_fault_evt_valid;
  wire [167:0]  first_fault_evt_payload;
  wire [63:0]   gpu_inst_cnt;
  wire          gpu_busy;
  reg           icache_invalidate;

  // Trivial AXI4 responder (single outstanding), ID-consistent.
  reg [7:0] exp_aw, exp_ar;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      m_axi_awready<=1; m_axi_wready<=1;
      m_axi_bvalid<=0; m_axi_bid<=0; m_axi_bresp<=0;
      m_axi_arready<=1; m_axi_rvalid<=0;
      m_axi_rid<=0; m_axi_rdata<=0; m_axi_rresp<=0; m_axi_rlast<=1;
      exp_aw<=0; exp_ar<=0;
    end else begin
      if (m_axi_awvalid && m_axi_awready) exp_aw <= m_axi_awid;
      if (m_axi_arvalid && m_axi_arready) exp_ar <= m_axi_arid;
      if (!m_axi_bvalid && m_axi_awvalid && m_axi_awready) begin
        m_axi_bvalid<=1; m_axi_bid<=m_axi_awid; m_axi_bresp<=2'b00;
      end
      if (m_axi_bvalid && m_axi_bready) m_axi_bvalid<=0;
      if (!m_axi_rvalid && m_axi_arvalid && m_axi_arready) begin
        m_axi_rvalid<=1; m_axi_rid<=m_axi_arid; m_axi_rresp<=2'b00; m_axi_rlast<=1;
        m_axi_rdata <= {128{m_axi_arid}};
      end
      if (m_axi_rvalid && m_axi_rready) m_axi_rvalid<=0;
    end
  end

  // Single DUT instance; the frozen GPU stub is inside u_dut as u_gpu.
  gpgpu_subsystem_wrapper u_dut (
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
    .gpu_inst_cnt(gpu_inst_cnt), .gpu_busy(gpu_busy),
    .icache_invalidate(icache_invalidate)
  );

  task axil_write;
    input [11:0] addr; input [31:0] data; output [1:0] bresp_out;
    begin
      @(posedge clk_sys);
      s_axil_awaddr<=addr; s_axil_awvalid<=1; s_axil_wdata<=data;
      s_axil_wstrb<=4'hF; s_axil_wvalid<=1; s_axil_bready<=1;
      @(posedge clk_sys);
      while (!s_axil_awready) @(posedge clk_sys);
      s_axil_awvalid<=0;
      while (!s_axil_wready)  @(posedge clk_sys);
      s_axil_wvalid<=0;
      while (!s_axil_bvalid)  @(posedge clk_sys);
      bresp_out<=s_axil_bresp;
      @(posedge clk_sys);
      s_axil_bready<=0;
    end
  endtask

  task axil_read;
    input [11:0] addr; output [31:0] data_out;
    begin
      @(posedge clk_sys);
      s_axil_araddr<=addr; s_axil_arvalid<=1; s_axil_rready<=1;
      @(posedge clk_sys);
      while (!s_axil_arready) @(posedge clk_sys);
      s_axil_arvalid<=0;
      while (!s_axil_rvalid)  @(posedge clk_sys);
      data_out<=s_axil_rdata;
      @(posedge clk_sys);
      s_axil_rready<=0;
    end
  endtask

  integer errors; reg [1:0] bresp_cap; reg [31:0] rdata_cap;
  initial begin
    errors=0;
    rst_sys_n=0; rst_gpgpu_n=0;
    s_axil_awaddr=0; s_axil_awvalid=0; s_axil_wdata=0; s_axil_wstrb=0; s_axil_wvalid=0;
    s_axil_bready=0; s_axil_araddr=0; s_axil_arvalid=0; s_axil_rready=0;
    icache_invalidate=0;
    repeat (8) @(posedge clk_sys);
    @(posedge clk_sys); rst_sys_n=1;
    @(posedge clk_sys); rst_gpgpu_n=1;
    repeat (8) @(posedge clk_sys);

    $display("BB_TEST_BEGIN test_id=WP-COMPUTE-SMOKE-000 seed=0 candidate=VER-C-RTL-C-0020 package=WP-COMPUTE run_tag=run-1784633805");

    // STATUS[0]=busy must be clear after reset.
    axil_read(12'h100, rdata_cap);
    if (rdata_cap[0] === 1'b0)
      $display("BB_CHECK name=SMOKE_STATUS_POSTRESET status=pass count=1");
    else begin
      errors=errors+1;
      $display("BB_CHECK name=SMOKE_STATUS_POSTRESET status=fail count=1");
    end

    axil_write(12'h000, 32'hAAAA, bresp_cap);
    axil_write(12'h004, 32'h1, bresp_cap);
    axil_write(12'h050, 32'h1, bresp_cap);
    if (bresp_cap == 2'b00)
      $display("BB_CHECK name=SMOKE_FIRE_OKAY status=pass count=1");
    else begin
      errors=errors+1;
      $display("BB_CHECK name=SMOKE_FIRE_OKAY status=fail count=1");
    end

    // Bounded wait; smoke does not require done.
    repeat (2000) @(posedge clk_sys);

    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors==0)?"pass":"fail", errors, $time*1000);
    $display("VERILATOR_RUN_COMPLETE");
    if (errors==0) $display("exit:0");
    else           $display("exit:1");
    $finish;
  end
endmodule
`default_nettype wire
