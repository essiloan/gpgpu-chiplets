// tb_ctrl_ingress_mux.sv -- WP-CTRL directed testbench for ctrl_ingress_mux (M06)
// Profile: system-gpgpu-no-uvm. Directed + SVA + coverage, no UVM.
// Scope (R-CTRL-INGRESS): exactly-one active owner (HIPI vs SYSDBG) at any time;
//   quiescent switching; LOCKED -> HIPI is sole possible owner (sysdbg_allowed=0);
//   inactive master ready=0 (no spurious response); registered mux (no comb input→output).
`default_nettype none
`timescale 1ns/1ps

module tb_ctrl_ingress_mux;
  // ---------------------- DUT ----------------------
  logic         clk_sys, rst_sys_n;
  // HIPI side
  logic [63:0]  hipi_awaddr;  logic hipi_awvalid;  wire  hipi_awready;
  logic [31:0]  hipi_wdata;   logic [3:0] hipi_wstrb; logic hipi_wvalid; wire  hipi_wready;
  wire  [1:0]   hipi_bresp;   wire  hipi_bvalid;  logic hipi_bready;
  logic [63:0]  hipi_araddr;  logic hipi_arvalid; wire  hipi_arready;
  wire  [31:0]  hipi_rdata;   wire  [1:0] hipi_rresp; wire hipi_rvalid; logic hipi_rready;
  // SYSDBG side
  logic [63:0]  sysdbg_awaddr; logic sysdbg_awvalid; wire sysdbg_awready;
  logic [31:0]  sysdbg_wdata;  logic [3:0] sysdbg_wstrb; logic sysdbg_wvalid; wire sysdbg_wready;
  wire  [1:0]   sysdbg_bresp;  wire sysdbg_bvalid; logic sysdbg_bready;
  logic [63:0]  sysdbg_araddr; logic sysdbg_arvalid; wire sysdbg_arready;
  wire  [31:0]  sysdbg_rdata;  wire  [1:0] sysdbg_rresp; wire sysdbg_rvalid; logic sysdbg_rready;
  // Downstream M
  wire  [63:0]  m_awaddr; wire m_awvalid; logic m_awready;
  wire  [31:0]  m_wdata;  wire [3:0] m_wstrb; wire m_wvalid; logic m_wready;
  wire  [1:0]   m_bresp;  wire m_bvalid; wire m_bready;
  wire  [63:0]  m_araddr; wire m_arvalid; logic m_arready;
  wire  [31:0]  m_rdata;  wire [1:0] m_rresp; wire m_rvalid; wire m_rready;
  // status
  wire          owner_select, quiescent;
  logic [1:0]   lifecycle_state;
  logic         sysdbg_access_grant;

  ctrl_ingress_mux dut (
    .clk_sys, .rst_sys_n,
    .hipi_ctrl_awaddr(hipi_awaddr), .hipi_ctrl_awvalid(hipi_awvalid), .hipi_ctrl_awready(hipi_awready),
    .hipi_ctrl_wdata(hipi_wdata),   .hipi_ctrl_wstrb(hipi_wstrb),     .hipi_ctrl_wvalid(hipi_wvalid), .hipi_ctrl_wready(hipi_wready),
    .hipi_ctrl_bresp(hipi_bresp),   .hipi_ctrl_bvalid(hipi_bvalid),   .hipi_ctrl_bready(hipi_bready),
    .hipi_ctrl_araddr(hipi_araddr), .hipi_ctrl_arvalid(hipi_arvalid), .hipi_ctrl_arready(hipi_arready),
    .hipi_ctrl_rdata(hipi_rdata),   .hipi_ctrl_rresp(hipi_rresp),     .hipi_ctrl_rvalid(hipi_rvalid), .hipi_ctrl_rready(hipi_rready),
    .sysdbg_awaddr,  .sysdbg_awvalid,  .sysdbg_awready,
    .sysdbg_wdata,   .sysdbg_wstrb,    .sysdbg_wvalid,  .sysdbg_wready,
    .sysdbg_bresp,   .sysdbg_bvalid,   .sysdbg_bready,
    .sysdbg_araddr,  .sysdbg_arvalid,  .sysdbg_arready,
    .sysdbg_rdata,   .sysdbg_rresp,    .sysdbg_rvalid,  .sysdbg_rready,
    .m_axil_awaddr(m_awaddr), .m_axil_awvalid(m_awvalid), .m_axil_awready(m_awready),
    .m_axil_wdata(m_wdata),   .m_axil_wstrb(m_wstrb),     .m_axil_wvalid(m_wvalid),   .m_axil_wready(m_wready),
    .m_axil_bresp(m_bresp),   .m_axil_bvalid(m_bvalid),   .m_axil_bready(m_bready),
    .m_axil_araddr(m_araddr), .m_axil_arvalid(m_arvalid), .m_axil_arready(m_arready),
    .m_axil_rdata(m_rdata),   .m_axil_rresp(m_rresp),     .m_axil_rvalid(m_rvalid),   .m_axil_rready(m_rready),
    .owner_select, .quiescent,
    .lifecycle_state, .sysdbg_access_grant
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

  // SVA: exactly-one owner — both sides never have valid response simultaneously
  default disable iff (!rst_sys_n);
  exactly_one_owner_b: assert property (
    @(posedge clk_sys)
    !(hipi_bvalid && sysdbg_bvalid)
  ) else begin $display("BB_CHECK name=SVA_EXACTLY_ONE_B status=FAIL count=1"); errors=errors+1; end

  exactly_one_owner_r: assert property (
    @(posedge clk_sys)
    !(hipi_rvalid && sysdbg_rvalid)
  ) else begin $display("BB_CHECK name=SVA_EXACTLY_ONE_R status=FAIL count=1"); errors=errors+1; end

  // SVA: inactive master awready=0
  inactive_awready_hipi: assert property (
    @(posedge clk_sys)
    (owner_select === 1'b1) |-> (hipi_awready === 1'b0)
  ) else begin $display("BB_CHECK name=SVA_INACTIVE_HIPI_AWRDY status=FAIL count=1"); errors=errors+1; end

  inactive_awready_sysdbg: assert property (
    @(posedge clk_sys)
    (owner_select === 1'b0) |-> (sysdbg_awready === 1'b0)
  ) else begin $display("BB_CHECK name=SVA_INACTIVE_SYSDBG_AWRDY status=FAIL count=1"); errors=errors+1; end

  // ---------------------- downstream slave model ----------------------
  // Always-accept downstream; echo a fixed OKAY
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      m_awready <= 1'b0; m_wready <= 1'b0; m_arready <= 1'b0;
    end else begin
      m_awready <= m_awvalid;
      m_wready  <= m_wvalid;
      m_arready <= m_arvalid;
    end
  end

  // ---------------------- reset + defaults ----------------------
  task automatic idle_inputs;
    begin
      hipi_awaddr = 0; hipi_awvalid = 0;
      hipi_wdata = 0; hipi_wstrb = 0; hipi_wvalid = 0; hipi_bready = 1;
      hipi_araddr = 0; hipi_arvalid = 0; hipi_rready = 1;
      sysdbg_awaddr = 0; sysdbg_awvalid = 0;
      sysdbg_wdata = 0; sysdbg_wstrb = 0; sysdbg_wvalid = 0; sysdbg_bready = 1;
      sysdbg_araddr = 0; sysdbg_arvalid = 0; sysdbg_rready = 1;
    end
  endtask

  initial begin
    idle_inputs;
    lifecycle_state = 2'b00; sysdbg_access_grant = 1'b1;
    rst_sys_n = 1'b0;
    repeat (10) @(posedge clk_sys);
    rst_sys_n = 1'b1;
    repeat (4) @(posedge clk_sys);

    $display("BB_TEST_BEGIN test_id=T-MUX-001 seed=0 candidate=%s", CAND);

    // ---------- T-MUX-001: default owner HIPI ----------
    emit_check("DEFAULT_OWNER_HIPI", (owner_select === 1'b0));

    // ---------- T-MUX-002: HIPI write goes downstream ----------
    hipi_awaddr  <= 64'h4000_3000;
    hipi_awvalid <= 1'b1;
    hipi_wdata   <= 32'hCAFE_BABE;
    hipi_wstrb   <= 4'hF;
    hipi_wvalid  <= 1'b1;
    @(posedge clk_sys);
    while (!hipi_awready) @(posedge clk_sys);
    hipi_awvalid <= 1'b0; hipi_wvalid <= 1'b0;
    @(posedge clk_sys);
    emit_check("HIPI_WRITE_PATH", (m_awaddr === 64'h4000_3000));
    emit_check("HIPI_WRITE_DATA", (m_wdata  === 32'hCAFE_BABE));
    idle_inputs;
    // drain B (none generated by this stub model — owner just sees aw accepted)
    repeat (5) @(posedge clk_sys);

    // ---------- T-MUX-003: LOCKED forces HIPI owner ----------
    lifecycle_state = 2'b10;
    repeat (3) @(posedge clk_sys);
    emit_check("LOCKED_OWNER_HIPI", (owner_select === 1'b0));
    // SYSDBG ignored
    sysdbg_awvalid <= 1'b1;
    sysdbg_awaddr  <= 64'h4000_3000;
    repeat (5) @(posedge clk_sys);
    emit_check("LOCKED_SYSDBG_AWRDY_0", (sysdbg_awready === 1'b0));
    sysdbg_awvalid <= 1'b0;
    repeat (3) @(posedge clk_sys);

    // ---------- T-MUX-004: DEV+grant allows SYSDBG ownership ----------
    lifecycle_state = 2'b01; sysdbg_access_grant = 1'b1;
    repeat (3) @(posedge clk_sys);
    sysdbg_awvalid <= 1'b1;
    sysdbg_awaddr  <= 64'h4000_4000;
    repeat (5) @(posedge clk_sys);
    emit_check("DEV_SYSDBG_CLAIMS", (owner_select === 1'b1));
    sysdbg_awvalid <= 1'b0;
    repeat (5) @(posedge clk_sys);
    emit_check("DEV_RETURN_TO_HIPI", (owner_select === 1'b0));

    // ---------- T-MUX-005: DEV no-grant blocks SYSDBG ----------
    sysdbg_access_grant = 1'b0;
    repeat (3) @(posedge clk_sys);
    sysdbg_awvalid <= 1'b1;
    repeat (4) @(posedge clk_sys);
    emit_check("DEV_NOGRANT_BLOCKED", (owner_select === 1'b0));
    sysdbg_awvalid <= 1'b0;
    repeat (3) @(posedge clk_sys);

    repeat (5) @(posedge clk_sys);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime);
    if (errors > 0) $finish(1); else $finish(0);
  end

  covergroup cg_mux @(posedge clk_sys);
    cp_owner: coverpoint owner_select;
    cp_lc:    coverpoint lifecycle_state;
    cp_grant: coverpoint sysdbg_access_grant;
    cx_owner_lc: cross cp_owner, cp_lc;
  endgroup
  cg_mux u_cg_mux = new();
endmodule
`default_nettype wire
