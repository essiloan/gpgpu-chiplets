// tb_smoke.sv — WP-COMPUTE bounded self-test smoke testbench
// Verifies the marker protocol fires + TB terminates within a small cycle budget.
// This is a build+marker proof, NOT the regression. Bounded to 20000 clk_sys.
`default_nettype none
`timescale 1ns/1ps
module tb_smoke;
  reg clk_sys, clk_gpgpu, rst_sys_n, rst_gpgpu_n;
  initial clk_sys=1'b0;  always #2.0 clk_sys=~clk_sys;
  initial clk_gpgpu=1'b0; always #1.0 clk_gpgpu=~clk_gpgpu;

  integer wdc;
  initial wdc=0;
  always @(posedge clk_sys) begin
    wdc <= wdc+1;
    if (wdc >= 20000) begin
      $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0t smoke_watchdog", $time*1000);
      $display("exit:1"); $finish;
    end
  end

  reg [11:0] s_axil_awaddr; reg s_axil_awvalid; wire s_axil_awready;
  reg [31:0] s_axil_wdata; reg [3:0] s_axil_wstrb; reg s_axil_wvalid; wire s_axil_wready;
  wire [1:0] s_axil_bresp; wire s_axil_bvalid; reg s_axil_bready;
  reg [11:0] s_axil_araddr; reg s_axil_arvalid; wire s_axil_arready;
  wire [31:0] s_axil_rdata; wire [1:0] s_axil_rresp; wire s_axil_rvalid; reg s_axil_rready;
  wire [7:0] m_axi_awid;   wire [63:0] m_axi_awaddr; wire [7:0] m_axi_awlen;
  wire [2:0] m_axi_awsize; wire [1:0] m_axi_awburst; wire m_axi_awvalid; reg m_axi_awready;
  wire [1023:0] m_axi_wdata; wire [127:0] m_axi_wstrb; wire m_axi_wlast; wire m_axi_wvalid; reg m_axi_wready;
  reg [7:0] m_axi_bid; reg [1:0] m_axi_bresp; reg m_axi_bvalid; wire m_axi_bready;
  wire [7:0] m_axi_arid; wire [63:0] m_axi_araddr; wire [7:0] m_axi_arlen;
  wire [2:0] m_axi_arsize; wire [1:0] m_axi_arburst; wire m_axi_arvalid; reg m_axi_arready;
  reg [7:0] m_axi_rid; reg [1023:0] m_axi_rdata; reg [1:0] m_axi_rresp; reg m_axi_rlast; reg m_axi_rvalid; wire m_axi_rready;
  wire first_fault_evt_valid; wire [167:0] first_fault_evt_payload;
  wire [63:0] gpu_inst_cnt; wire gpu_busy; reg icache_invalidate;

  // Minimal AXI slave responder
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      m_axi_awready<=1'b1; m_axi_wready<=1'b1; m_axi_bvalid<=1'b0; m_axi_bid<=8'd0; m_axi_bresp<=2'b00;
      m_axi_arready<=1'b1; m_axi_rvalid<=1'b0; m_axi_rid<=8'd0; m_axi_rdata<=1024'd0; m_axi_rresp<=2'b00; m_axi_rlast<=1'b1;
    end else begin
      if (m_axi_awvalid && m_axi_awready) begin m_axi_bid<=m_axi_awid; m_axi_bvalid<=1'b1; m_axi_awready<=1'b0; end
      else if (m_axi_bvalid && m_axi_bready) m_axi_bvalid<=1'b0;
      else m_axi_awready<=1'b1;
      if (m_axi_arvalid && m_axi_arready) begin m_axi_rid<=m_axi_arid; m_axi_rvalid<=1'b1; m_axi_arready<=1'b0; end
      else if (m_axi_rvalid && m_axi_rready) m_axi_rvalid<=1'b0;
      else m_axi_arready<=1'b1;
    end
  end

  gpgpu_subsystem_wrapper u_dut(
    .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
    .clk_sys(clk_sys),     .rst_sys_n(rst_sys_n),
    .s_axil_awaddr(s_axil_awaddr), .s_axil_awvalid(s_axil_awvalid), .s_axil_awready(s_axil_awready),
    .s_axil_wdata(s_axil_wdata),   .s_axil_wstrb(s_axil_wstrb),
    .s_axil_wvalid(s_axil_wvalid), .s_axil_wready(s_axil_wready),
    .s_axil_bresp(s_axil_bresp),   .s_axil_bvalid(s_axil_bvalid), .s_axil_bready(s_axil_bready),
    .s_axil_araddr(s_axil_araddr), .s_axil_arvalid(s_axil_arvalid), .s_axil_arready(s_axil_arready),
    .s_axil_rdata(s_axil_rdata),   .s_axil_rresp(s_axil_rresp), .s_axil_rvalid(s_axil_rvalid), .s_axil_rready(s_axil_rready),
    .m_axi_awid(m_axi_awid),   .m_axi_awaddr(m_axi_awaddr), .m_axi_awlen(m_axi_awlen),
    .m_axi_awsize(m_axi_awsize), .m_axi_awburst(m_axi_awburst), .m_axi_awvalid(m_axi_awvalid),
    .m_axi_awready(m_axi_awready),
    .m_axi_wdata(m_axi_wdata), .m_axi_wstrb(m_axi_wstrb), .m_axi_wlast(m_axi_wlast),
    .m_axi_wvalid(m_axi_wvalid), .m_axi_wready(m_axi_wready),
    .m_axi_bid(m_axi_bid),   .m_axi_bresp(m_axi_bresp), .m_axi_bvalid(m_axi_bvalid), .m_axi_bready(m_axi_bready),
    .m_axi_arid(m_axi_arid),   .m_axi_araddr(m_axi_araddr), .m_axi_arlen(m_axi_arlen),
    .m_axi_arsize(m_axi_arsize), .m_axi_arburst(m_axi_arburst), .m_axi_arvalid(m_axi_arvalid),
    .m_axi_arready(m_axi_arready),
    .m_axi_rid(m_axi_rid),   .m_axi_rdata(m_axi_rdata), .m_axi_rresp(m_axi_rresp),
    .m_axi_rlast(m_axi_rlast), .m_axi_rvalid(m_axi_rvalid), .m_axi_rready(m_axi_rready),
    .first_fault_evt_valid(first_fault_evt_valid), .first_fault_evt_payload(first_fault_evt_payload),
    .gpu_inst_cnt(gpu_inst_cnt), .gpu_busy(gpu_busy), .icache_invalidate(icache_invalidate));

  task axil_write; input [11:0] a; input [31:0] d; output [1:0] br;
    begin
      @(posedge clk_sys); s_axil_awaddr<=a; s_axil_awvalid<=1'b1;
      s_axil_wdata<=d; s_axil_wstrb<=4'hF; s_axil_wvalid<=1'b1;
      @(posedge clk_sys); while(!s_axil_awready) @(posedge clk_sys);
      s_axil_awvalid<=1'b0; while(!s_axil_wready) @(posedge clk_sys);
      s_axil_wvalid<=1'b0; s_axil_bready<=1'b1;
      while(!s_axil_bvalid) @(posedge clk_sys);
      br=s_axil_bresp; @(posedge clk_sys); s_axil_bready<=1'b0;
    end
  endtask

  integer err;
  reg [1:0] bresp_cap;
  initial begin
    s_axil_awaddr=0; s_axil_awvalid=0; s_axil_wdata=0; s_axil_wstrb=0; s_axil_wvalid=0; s_axil_bready=0;
    s_axil_araddr=0; s_axil_arvalid=0; s_axil_rready=0; icache_invalidate=0;
    err=0;
    rst_sys_n=0; rst_gpgpu_n=0; repeat(10) @(posedge clk_sys);
    rst_sys_n=1; repeat(4) @(posedge clk_sys); rst_gpgpu_n=1; repeat(20) @(posedge clk_sys);
    $display("BB_TEST_BEGIN test_id=WP-COMPUTE-SMOKE seed=0 candidate=RTL-C-0017 run_tag=run-1784532406");
    axil_write(12'h000, 32'h5C0EE001, bresp_cap);
    axil_write(12'h050, 32'h1, bresp_cap);
    if (bresp_cap===2'b00)
      $display("BB_CHECK name=SMOKE_FIRE_OKAY status=PASS count=1");
    else begin
      $display("BB_CHECK name=SMOKE_FIRE_OKAY status=FAIL count=1 bresp=%0h", bresp_cap);
      err=err+1;
    end
    if (err==0)
      $display("BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=%0t", $time*1000);
    else
      $display("BB_TEST_END verdict=fail errors=%0d warnings=0 sim_time_fs=%0t", err, $time*1000);
    $display("exit:%0d", (err==0)?0:1);
    $finish;
  end
endmodule
`default_nettype wire
