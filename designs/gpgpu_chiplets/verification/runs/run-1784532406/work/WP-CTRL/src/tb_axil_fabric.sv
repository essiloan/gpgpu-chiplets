// tb_axil_fabric.sv -- WP-CTRL directed testbench for axil_ctrl_fabric_1m2s (M07)
// Profile: system-gpgpu-no-uvm. Directed + SVA + coverage, no UVM.
// Scope: 1Mx2S fabric; full 64-bit decode; default-deny DECERR for unmapped;
//   S0 ranges 0x4000_0000..0x4000_0FFF and 0x4000_2000..0x4000_4FFF -> m0;
//   S1 range 0x4000_1000..0x4000_1FFF -> m1.
`default_nettype none
`timescale 1ns/1ps

module tb_axil_fabric;
  logic clk_sys, rst_sys_n;
  // upstream
  logic [63:0]  s_awaddr; logic s_awvalid; wire s_awready;
  logic [31:0]  s_wdata;  logic [3:0] s_wstrb; logic s_wvalid; wire s_wready;
  wire  [1:0]   s_bresp;  wire s_bvalid; logic s_bready;
  logic [63:0]  s_araddr; logic s_arvalid; wire s_arready;
  wire  [31:0]  s_rdata;  wire [1:0] s_rresp; wire s_rvalid; logic s_rready;
  // m0
  wire [63:0]   m0_awaddr; wire m0_awvalid; logic m0_awready;
  wire [31:0]   m0_wdata;  wire [3:0] m0_wstrb; wire m0_wvalid; logic m0_wready;
  wire [1:0]    m0_bresp;  logic m0_bvalid; wire m0_bready;
  wire [63:0]   m0_araddr; wire m0_arvalid; logic m0_arready;
  wire [31:0]   m0_rdata;  logic [1:0] m0_rresp; logic m0_rvalid; wire m0_rready;
  // m1
  wire [63:0]   m1_awaddr; wire m1_awvalid; logic m1_awready;
  wire [31:0]   m1_wdata;  wire [3:0] m1_wstrb; wire m1_wvalid; logic m1_wready;
  wire [1:0]    m1_bresp;  logic m1_bvalid; wire m1_bready;
  wire [63:0]   m1_araddr; wire m1_arvalid; logic m1_arready;
  wire [31:0]   m1_rdata;  logic [1:0] m1_rresp; logic m1_rvalid; wire m1_rready;

  axil_ctrl_fabric_1m2s dut (
    .clk_sys, .rst_sys_n,
    .s_axil_awaddr(s_awaddr), .s_axil_awvalid(s_awvalid), .s_axil_awready(s_awready),
    .s_axil_wdata(s_wdata), .s_axil_wstrb(s_wstrb), .s_axil_wvalid(s_wvalid), .s_axil_wready(s_wready),
    .s_axil_bresp(s_bresp), .s_axil_bvalid(s_bvalid), .s_axil_bready(s_bready),
    .s_axil_araddr(s_araddr), .s_axil_arvalid(s_arvalid), .s_axil_arready(s_arready),
    .s_axil_rdata(s_rdata), .s_axil_rresp(s_rresp), .s_axil_rvalid(s_rvalid), .s_axil_rready(s_rready),
    .m0_axil_awaddr(m0_awaddr), .m0_axil_awvalid(m0_awvalid), .m0_axil_awready(m0_awready),
    .m0_axil_wdata(m0_wdata), .m0_axil_wstrb(m0_wstrb), .m0_axil_wvalid(m0_wvalid), .m0_axil_wready(m0_wready),
    .m0_axil_bresp(m0_bresp), .m0_axil_bvalid(m0_bvalid), .m0_axil_bready(m0_bready),
    .m0_axil_araddr(m0_araddr), .m0_axil_arvalid(m0_arvalid), .m0_axil_arready(m0_arready),
    .m0_axil_rdata(m0_rdata), .m0_axil_rresp(m0_rresp), .m0_axil_rvalid(m0_rvalid), .m0_axil_rready(m0_rready),
    .m1_axil_awaddr(m1_awaddr), .m1_axil_awvalid(m1_awvalid), .m1_axil_awready(m1_awready),
    .m1_axil_wdata(m1_wdata), .m1_axil_wstrb(m1_wstrb), .m1_axil_wvalid(m1_wvalid), .m1_axil_wready(m1_wready),
    .m1_axil_bresp(m1_bresp), .m1_axil_bvalid(m1_bvalid), .m1_axil_bready(m1_bready),
    .m1_axil_araddr(m1_araddr), .m1_axil_arvalid(m1_arvalid), .m1_axil_arready(m1_arready),
    .m1_axil_rdata(m1_rdata), .m1_axil_rresp(m1_rresp), .m1_axil_rvalid(m1_rvalid), .m1_axil_rready(m1_rready)
  );

  localparam CLK_PERIOD_NS = 2.0;
  initial clk_sys = 1'b0;
  always #(CLK_PERIOD_NS/2.0) clk_sys = ~clk_sys;

  initial begin
    #(CLK_PERIOD_NS * 100_000);
    $display("BB_CHECK name=WATCHDOG_EXPIRED status=FAIL count=1");
    $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
    $finish;
  end

  localparam string CAND = "VER-run-1784532406";
  integer errors = 0;
  task automatic emit_check(input string name, input bit ok);
    begin
      $display("BB_CHECK name=%s status=%s count=%0d", name, ok ? "PASS" : "FAIL", 1);
      if (!ok) errors = errors + 1;
    end
  endtask

  // SVA: never both m0 and m1 selected
  default disable iff (!rst_sys_n);
  mutually_exclusive_sel: assert property (
    @(posedge clk_sys) !(m0_awvalid && m1_awvalid)
  ) else begin $display("BB_CHECK name=SVA_M0_M1_MUTEX status=FAIL count=1"); errors=errors+1; end

  // ---------------------- downstream models ----------------------
  // m0: echo fixed data + OKAY, single-cycle delay
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      m0_awready <= 1'b0; m0_wready <= 1'b0; m0_arready <= 1'b0;
      m0_bvalid  <= 1'b0; m0_bresp   <= 2'b00;
      m0_rvalid  <= 1'b0; m0_rdata   <= 32'd0; m0_rresp <= 2'b00;
    end else begin
      m0_awready <= m0_awvalid;
      m0_wready  <= m0_wvalid;
      m0_arready <= m0_arvalid;
      if (m0_arvalid && m0_arready && !m0_rvalid) begin
        m0_rvalid <= 1'b1; m0_rdata <= 32'h0000_A000; m0_rresp <= 2'b00;
      end else if (m0_rvalid && m0_rready) m0_rvalid <= 1'b0;
      if (m0_awvalid && m0_awready && m0_wvalid && m0_wready && !m0_bvalid) begin
        m0_bvalid <= 1'b1; m0_bresp  <= 2'b00;
      end else if (m0_bvalid && m0_bready) m0_bvalid <= 1'b0;
    end
  end

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      m1_awready <= 1'b0; m1_wready <= 1'b0; m1_arready <= 1'b0;
      m1_bvalid  <= 1'b0; m1_bresp   <= 2'b00;
      m1_rvalid  <= 1'b0; m1_rdata   <= 32'd0; m1_rresp <= 2'b00;
    end else begin
      m1_awready <= m1_awvalid;
      m1_wready  <= m1_wvalid;
      m1_arready <= m1_arvalid;
      if (m1_arvalid && m1_arready && !m1_rvalid) begin
        m1_rvalid <= 1'b1; m1_rdata <= 32'h0000_B001; m1_rresp <= 2'b00;
      end else if (m1_rvalid && m1_rready) m1_rvalid <= 1'b0;
      if (m1_awvalid && m1_awready && m1_wvalid && m1_wready && !m1_bvalid) begin
        m1_bvalid <= 1'b1; m1_bresp  <= 2'b00;
      end else if (m1_bvalid && m1_bready) m1_bvalid <= 1'b0;
    end
  end

  task automatic idle_inputs;
    begin
      s_awaddr = 0; s_awvalid = 0;
      s_wdata = 0; s_wstrb = 0; s_wvalid = 0; s_bready = 1;
      s_araddr = 0; s_arvalid = 0; s_rready = 1;
      m0_rready = 1; m1_rready = 1;
    end
  endtask

  task automatic us_read(input logic [63:0] a, output logic [31:0] rd, output logic [1:0] rr);
    integer g;
    begin
      @(posedge clk_sys);
      s_araddr = a; s_arvalid = 1'b1; s_rready = 1'b1;
      g = 0;
      while (!s_rvalid && g < 200) begin @(posedge clk_sys); g = g + 1; end
      rd = s_rdata; rr = s_rresp;
      @(posedge clk_sys);
      s_arvalid = 1'b0;
    end
  endtask

  task automatic us_write(input logic [63:0] a, input logic [31:0] d, input logic [3:0] st, output logic [1:0] br);
    integer g;
    begin
      @(posedge clk_sys);
      s_awaddr = a; s_awvalid = 1'b1;
      s_wdata  = d; s_wstrb = st; s_wvalid = 1'b1;
      s_bready = 1'b1;
      g = 0;
      while (!s_bvalid && g < 200) begin @(posedge clk_sys); g = g + 1; end
      br = s_bresp;
      @(posedge clk_sys);
      s_awvalid = 1'b0; s_wvalid = 1'b0;
    end
  endtask

  logic [31:0] rdata;
  logic [1:0]  rresp, wresp;

  initial begin
    idle_inputs;
    rst_sys_n = 1'b0;
    repeat (10) @(posedge clk_sys);
    rst_sys_n = 1'b1;
    repeat (4) @(posedge clk_sys);

    $display("BB_TEST_BEGIN test_id=T-FAB-001 seed=0 candidate=%s", CAND);

    // ---------- decode to S0 range0 ----------
    us_read(64'h4000_0000, rdata, rresp);
    emit_check("S0_R0_READ_OKAY", (rresp == 2'b00) && (rdata == 32'h0000_A000));

    // ---------- decode to S0 range1 ----------
    us_read(64'h4000_2000, rdata, rresp);
    emit_check("S0_R1_READ_OKAY", (rresp == 2'b00) && (rdata == 32'h0000_A000));

    // ---------- decode to S1 range0 ----------
    us_read(64'h4000_1000, rdata, rresp);
    emit_check("S1_R0_READ_OKAY", (rresp == 2'b00) && (rdata == 32'h0000_B001));

    // ---------- default-deny DECERR ----------
    us_read(64'h4000_5000, rdata, rresp);
    emit_check("UNMAPPED_DECERR", (rresp == 2'b11));

    // ---------- write path to S1 ----------
    us_write(64'h4000_1000, 32'hDEAD_BEEF, 4'hF, wresp);
    emit_check("S1_WRITE_OKAY", (wresp == 2'b00));

    // ---------- write path to default-deny ----------
    us_write(64'h4000_5000, 32'h0000_0000, 4'hF, wresp);
    emit_check("UNMAPPED_WRITE_DECERR", (wresp == 2'b11));

    repeat (5) @(posedge clk_sys);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime);
    if (errors > 0) $finish(1); else $finish(0);
  end

  covergroup cg_fab @(posedge clk_sys);
    cp_ar_sel: coverpoint dut.ar_sel_r;
    cp_aw_sel: coverpoint dut.aw_sel_r;
    cp_rresp: coverpoint s_rresp;
    cp_bresp: coverpoint s_bresp;
    cx_sel_rresp: cross cp_ar_sel, cp_rresp;
  endgroup
  cg_fab u_cg_fab = new();
endmodule
`default_nettype wire
