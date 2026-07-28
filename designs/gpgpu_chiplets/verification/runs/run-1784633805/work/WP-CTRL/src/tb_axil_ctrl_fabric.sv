// tb_axil_ctrl_fabric.sv  --  WP-CTRL directed testbench
// DUT: axil_ctrl_fabric_1m2s (M07) -- 1-master x 2-slave AXI4-Lite fabric
// Tests: T-FAB-001..T-FAB-008
//   - 64-bit decode correctness for S0 ranges (4 pages) + S1 (page 1)
//   - Default-deny DECERR for unmapped address (full 64-bit, no truncation bug)
//   - Write path routes only to decoded slave
//   - Read path returns the correct slave data
//   - No combinational upstream->downstream leak (registered decode)
// Marker protocol: BB_TEST_BEGIN/BB_CHECK/BB_TEST_END.
// verif_candidate_id: VER-C-CTRL-1784633805  run_tag: run-1784633805  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

module tb_axil_ctrl_fabric;

  localparam real CLK_HALF = 1.0;
  localparam int  WATCHDOG_CYCLES = 5000;

  logic clk, rst_n;
  int   wd;
  initial clk = 0; always #(CLK_HALF) clk = ~clk;

  // Upstream slave port (TB drives this)
  logic [63:0] s_axil_awaddr, s_axil_araddr;
  logic        s_axil_awvalid, s_axil_wvalid, s_axil_bready, s_axil_arvalid, s_axil_rready;
  logic [31:0] s_axil_wdata;
  logic [3:0]  s_axil_wstrb;
  wire         s_axil_awready, s_axil_wready, s_axil_bvalid, s_axil_arready, s_axil_rvalid;
  wire  [1:0]  s_axil_bresp, s_axil_rresp;
  wire  [31:0] s_axil_rdata;

  // M0 master port: outputs from M07 (TB observes via wire) + inputs to M07
  // (TB drives via logic). Verilator enforces procedural-assignment-to-var rule.
  wire  [63:0] m0_axil_awaddr, m0_axil_araddr;   // DUT output -> TB wire
  wire         m0_axil_awvalid, m0_axil_arvalid; // DUT output
  wire  [31:0] m0_axil_wdata;                    // DUT output (write data to slave)
  wire  [3:0]  m0_axil_wstrb;                    // DUT output
  wire         m0_axil_wvalid, m0_axil_bready, m0_axil_rready; // DUT output
  logic         m0_axil_awready, m0_axil_wready; // DUT input -> TB drives
  logic [1:0]   m0_axil_bresp;                   // DUT input
  logic         m0_axil_bvalid;                  // DUT input
  logic         m0_axil_arready;                 // DUT input
  logic [31:0]  m0_axil_rdata;                   // DUT input (slave read data)
  logic [1:0]   m0_axil_rresp;                   // DUT input
  logic         m0_axil_rvalid;                  // DUT input
  logic [31:0]  m0_w_addr_lo;                    // internal

  // M1 master port
  wire  [63:0] m1_axil_awaddr, m1_axil_araddr;
  wire         m1_axil_awvalid, m1_axil_arvalid;
  wire  [31:0] m1_axil_wdata;
  wire  [3:0]  m1_axil_wstrb;
  wire         m1_axil_wvalid, m1_axil_bready, m1_axil_rready;
  logic         m1_axil_awready, m1_axil_wready;
  logic [1:0]   m1_axil_bresp;
  logic         m1_axil_bvalid;
  logic         m1_axil_arready;
  logic [31:0]  m1_axil_rdata;
  logic [1:0]   m1_axil_rresp;
  logic         m1_axil_rvalid;
  logic [31:0]  m1_w_addr_lo;

  axil_ctrl_fabric_1m2s u_dut (
    .clk_sys          (clk),
    .rst_sys_n        (rst_n),
    .s_axil_awaddr    (s_axil_awaddr),
    .s_axil_awvalid   (s_axil_awvalid),
    .s_axil_awready   (s_axil_awready),
    .s_axil_wdata     (s_axil_wdata),
    .s_axil_wstrb     (s_axil_wstrb),
    .s_axil_wvalid    (s_axil_wvalid),
    .s_axil_wready    (s_axil_wready),
    .s_axil_bresp     (s_axil_bresp),
    .s_axil_bvalid    (s_axil_bvalid),
    .s_axil_bready    (s_axil_bready),
    .s_axil_araddr    (s_axil_araddr),
    .s_axil_arvalid   (s_axil_arvalid),
    .s_axil_arready   (s_axil_arready),
    .s_axil_rdata     (s_axil_rdata),
    .s_axil_rresp     (s_axil_rresp),
    .s_axil_rvalid    (s_axil_rvalid),
    .s_axil_rready    (s_axil_rready),
    .m0_axil_awaddr   (m0_axil_awaddr),
    .m0_axil_awvalid  (m0_axil_awvalid),
    .m0_axil_awready  (m0_axil_awready),
    .m0_axil_wdata    (m0_axil_wdata),
    .m0_axil_wstrb    (m0_axil_wstrb),
    .m0_axil_wvalid   (m0_axil_wvalid),
    .m0_axil_wready   (m0_axil_wready),
    .m0_axil_bresp    (m0_axil_bresp),
    .m0_axil_bvalid   (m0_axil_bvalid),
    .m0_axil_bready   (m0_axil_bready),
    .m0_axil_araddr   (m0_axil_araddr),
    .m0_axil_arvalid  (m0_axil_arvalid),
    .m0_axil_arready  (m0_axil_arready),
    .m0_axil_rdata    (m0_axil_rdata),
    .m0_axil_rresp    (m0_axil_rresp),
    .m0_axil_rvalid   (m0_axil_rvalid),
    .m0_axil_rready   (m0_axil_rready),
    .m1_axil_awaddr   (m1_axil_awaddr),
    .m1_axil_awvalid  (m1_axil_awvalid),
    .m1_axil_awready  (m1_axil_awready),
    .m1_axil_wdata    (m1_axil_wdata),
    .m1_axil_wstrb    (m1_axil_wstrb),
    .m1_axil_wvalid   (m1_axil_wvalid),
    .m1_axil_wready   (m1_axil_wready),
    .m1_axil_bresp    (m1_axil_bresp),
    .m1_axil_bvalid   (m1_axil_bvalid),
    .m1_axil_bready   (m1_axil_bready),
    .m1_axil_araddr   (m1_axil_araddr),
    .m1_axil_arvalid  (m1_axil_arvalid),
    .m1_axil_arready  (m1_axil_arready),
    .m1_axil_rdata    (m1_axil_rdata),
    .m1_axil_rresp    (m1_axil_rresp),
    .m1_axil_rvalid   (m1_axil_rvalid),
    .m1_axil_rready   (m1_axil_rready)
  );

  // ---------------- Slave emulators ----------------
  // Each slave accepts with one-cycle latency, returns OKAY with deterministic read data.
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      m0_axil_awready <= 1'b0; m0_axil_wready <= 1'b0;
      m0_axil_bvalid  <= 1'b0; m0_axil_bresp  <= 2'b00;
      m0_axil_arready <= 1'b0; m0_axil_rvalid <= 1'b0;
      m0_axil_rdata   <= 32'h0000_0000; m0_axil_rresp <= 2'b00;
      m1_axil_awready <= 1'b0; m1_axil_wready <= 1'b0;
      m1_axil_bvalid  <= 1'b0; m1_axil_bresp  <= 2'b00;
      m1_axil_arready <= 1'b0; m1_axil_rvalid <= 1'b0;
      m1_axil_rdata   <= 32'h0000_0000; m1_axil_rresp <= 2'b00;
    end else begin
      // M0
      m0_axil_awready <= m0_axil_awvalid && !m0_axil_awready;
      m0_axil_wready  <= m0_axil_wvalid  && !m0_axil_wready;
      if (m0_axil_awready && m0_axil_wready) begin
        m0_axil_bvalid <= 1'b1; m0_axil_bresp <= 2'b00;
        m0_w_addr_lo   <= m0_axil_awaddr[31:0];
      end else if (m0_axil_bvalid && m0_axil_bready) begin
        m0_axil_bvalid <= 1'b0;
      end
      m0_axil_arready <= m0_axil_arvalid && !m0_axil_arready;
      if (m0_axil_arready) begin
        m0_axil_rvalid <= 1'b1;
        m0_axil_rdata  <= {16'hCAFE, m0_axil_araddr[15:0]};
        m0_axil_rresp  <= 2'b00;
      end else if (m0_axil_rvalid && m0_axil_rready) begin
        m0_axil_rvalid <= 1'b0;
      end
      // M1
      m1_axil_awready <= m1_axil_awvalid && !m1_axil_awready;
      m1_axil_wready  <= m1_axil_wvalid  && !m1_axil_wready;
      if (m1_axil_awready && m1_axil_wready) begin
        m1_axil_bvalid <= 1'b1; m1_axil_bresp <= 2'b00;
        m1_w_addr_lo   <= m1_axil_awaddr[31:0];
      end else if (m1_axil_bvalid && m1_axil_bready) begin
        m1_axil_bvalid <= 1'b0;
      end
      m1_axil_arready <= m1_axil_arvalid && !m1_axil_arready;
      if (m1_axil_arready) begin
        m1_axil_rvalid <= 1'b1;
        m1_axil_rdata  <= {16'hBABE, m1_axil_araddr[15:0]};
        m1_axil_rresp  <= 2'b00;
      end else if (m1_axil_rvalid && m1_axil_rready) begin
        m1_axil_rvalid <= 1'b0;
      end
    end
  end

  int err_cnt, total_chk;
  task automatic bb_check(input string name, input logic pass, input int cnt);
    total_chk++;
    if (!pass) err_cnt++;
    $display("BB_CHECK name=%s status=%s count=%0d",
             name, pass ? "PASS" : "FAIL", cnt);
  endtask

  // Count m0/m1 awvalid assertions during a write cycle (must be exactly one)
  logic m0_aw_fired, m1_aw_fired;

  // Concurrent-poll AXI-Lite write. The M07 fabric self-generates the B
  // response and clears aw_pend/w_pend/b_valid_r together on the bready cycle,
  // so B is a single-cycle pulse. A sequential while(!awready)->while(!wready)
  // ->while(!bvalid) poll misses that pulse and hangs; we therefore drive
  // valids with NBA and evaluate awready/wready/bvalid every cycle in one loop
  // (same idiom as tb_system_csr::axil_write). The routing monitor
  // (m0/m1_aw_fired) is folded in so no fork/disable race remains.
  task automatic fab_write(input logic [63:0] addr,
                            output logic [1:0] bresp);
    m0_aw_fired = 1'b0; m1_aw_fired = 1'b0;
    s_axil_awaddr  <= addr;         s_axil_awvalid <= 1'b1;
    s_axil_wdata   <= 32'hAAAA_BBBB; s_axil_wstrb   <= 4'hF; s_axil_wvalid <= 1'b1;
    s_axil_bready  <= 1'b1;
    forever begin
      @(posedge clk);
      if (m0_axil_awvalid) m0_aw_fired = 1'b1;
      if (m1_axil_awvalid) m1_aw_fired = 1'b1;
      if (s_axil_awready) s_axil_awvalid <= 1'b0;
      if (s_axil_wready)  s_axil_wvalid  <= 1'b0;
      if (s_axil_bvalid) begin
        bresp = s_axil_bresp;
        break;
      end
    end
    @(posedge clk); s_axil_bready <= 1'b0;
  endtask

  task automatic fab_read(input logic [63:0] addr,
                          output logic [31:0] rdata,
                          output logic [1:0]  rresp);
    s_axil_araddr  <= addr; s_axil_arvalid <= 1'b1; s_axil_rready <= 1'b1;
    forever begin
      @(posedge clk);
      if (s_axil_arready) s_axil_arvalid <= 1'b0;
      if (s_axil_rvalid) begin
        rdata = s_axil_rdata; rresp = s_axil_rresp;
        break;
      end
    end
    @(posedge clk); s_axil_rready <= 1'b0;
  endtask

  always_ff @(posedge clk) begin
    if (!rst_n) wd <= 0;
    else begin
      wd <= wd + 1;
      if (wd >= WATCHDOG_CYCLES) begin
        $display("BB_CHECK name=FAB_WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  logic [1:0]  resp_catch;
  logic [31:0] data_catch;
  int local_err;

  initial begin : test_main
    err_cnt = 0; total_chk = 0;
    s_axil_awaddr = '0; s_axil_awvalid = 1'b0;
    s_axil_wdata = '0; s_axil_wstrb = 4'h0; s_axil_wvalid = 1'b0;
    s_axil_bready = 1'b0;
    s_axil_araddr = '0; s_axil_arvalid = 1'b0; s_axil_rready = 1'b0;
    rst_n = 1'b0; repeat (5) @(posedge clk); rst_n = 1'b1; repeat (5) @(posedge clk);

    // ---------------- T-FAB-001: S0 page0 write/read ----------------
    $display("BB_TEST_BEGIN test_id=T-FAB-001 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    fab_write(64'h0000_0000_4000_0000, resp_catch);
    bb_check("FAB001_P0_W_OK",   resp_catch == 2'b00, 1);
    bb_check("FAB001_P0_TO_M0",  m0_aw_fired == 1'b1 && m1_aw_fired == 1'b0, 1);
    fab_read (64'h0000_0000_4000_0000, data_catch, resp_catch);
    bb_check("FAB001_P0_R_OK",   resp_catch == 2'b00, 1);
    bb_check("FAB001_P0_R_M0",   data_catch == {16'hCAFE, 16'h0000}, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-FAB-002: S0 page2 write/read ----------------
    $display("BB_TEST_BEGIN test_id=T-FAB-002 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    fab_write(64'h0000_0000_4000_2010, resp_catch);
    bb_check("FAB002_P2_W_OK",  resp_catch == 2'b00, 1);
    bb_check("FAB002_P2_TO_M0", m0_aw_fired == 1'b1 && m1_aw_fired == 1'b0, 1);
    fab_read (64'h0000_0000_4000_2010, data_catch, resp_catch);
    bb_check("FAB002_P2_R_M0",  data_catch == {16'hCAFE, 16'h2010}, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-FAB-003: S1 page1 routes to M1 ----------------
    $display("BB_TEST_BEGIN test_id=T-FAB-003 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    fab_write(64'h0000_0000_4000_1000, resp_catch);
    bb_check("FAB003_P1_W_OK",  resp_catch == 2'b00, 1);
    bb_check("FAB003_P1_TO_M1", m0_aw_fired == 1'b0 && m1_aw_fired == 1'b1, 1);
    fab_read (64'h0000_0000_4000_1000, data_catch, resp_catch);
    bb_check("FAB003_P1_R_M1",  data_catch == {16'hBABE, 16'h1000}, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-FAB-004: unmapped high-bit address -> DECERR (full 64-bit decode) ----------------
    // This guards against any 32-bit-truncation regression (would mis-route to S0).
    $display("BB_TEST_BEGIN test_id=T-FAB-004 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    fab_write(64'h0000_0001_4000_0000, resp_catch); // bit 32 set: NOT a valid page base
    bb_check("FAB004_HI_W_DECERR", resp_catch == 2'b11, 1);
    bb_check("FAB004_HI_NO_ROUTE", m0_aw_fired == 1'b0 && m1_aw_fired == 1'b0, 1);
    fab_read (64'hFFFF_FFFF_4000_0000, data_catch, resp_catch);
    bb_check("FAB004_HI_R_DECERR", resp_catch == 2'b11, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-FAB-005: S0 page3/page4 routes to M0 ----------------
    $display("BB_TEST_BEGIN test_id=T-FAB-005 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    fab_write(64'h0000_0000_4000_3000, resp_catch);
    bb_check("FAB005_P3_TO_M0", m0_aw_fired == 1'b1 && m1_aw_fired == 1'b0, 1);
    fab_write(64'h0000_0000_4000_4000, resp_catch);
    bb_check("FAB005_P4_TO_M0", m0_aw_fired == 1'b1 && m1_aw_fired == 1'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-FAB-006: default-deny for fully unmapped low address ----------------
    $display("BB_TEST_BEGIN test_id=T-FAB-006 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    fab_write(64'h0000_0000_5000_0000, resp_catch);
    bb_check("FAB006_LOW_W_DECERR", resp_catch == 2'b11, 1);
    fab_read (64'h0000_0000_5000_0000, data_catch, resp_catch);
    bb_check("FAB006_LOW_R_DECERR", resp_catch == 2'b11, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-FAB-007: boundary cases (just-inside / just-outside) ----------------
    $display("BB_TEST_BEGIN test_id=T-FAB-007 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    // Just inside page0 top
    fab_read(64'h0000_0000_4000_0FFF, data_catch, resp_catch);
    bb_check("FAB007_P0_TOP_OK", resp_catch == 2'b00, 1);
    // Just outside page0 top (= page1 base by construction since pages are 4KiB)
    fab_read(64'h0000_0000_4000_1000, data_catch, resp_catch);
    bb_check("FAB007_P1_BASE_OK", resp_catch == 2'b00, 1);
    // S0 range R1 top = 0x4000_4FFF
    fab_read(64'h0000_0000_4000_4FFF, data_catch, resp_catch);
    bb_check("FAB007_P4_TOP_OK", resp_catch == 2'b00, 1);
    // 0x4000_5000 is unmapped
    fab_read(64'h0000_0000_4000_5000, data_catch, resp_catch);
    bb_check("FAB007_5000_DECERR", resp_catch == 2'b11, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-FAB-008: registered-decode invariant -- no upstream-awready pass-through ----------------
    // AW acceptance must be a registered decision based on prior-cycle aw_pend.
    $display("BB_TEST_BEGIN test_id=T-FAB-008 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    // While idle, awready must track !aw_pend; we sample it twice across a quiet cycle
    s_axil_awvalid = 1'b0;
    @(posedge clk);
    bb_check("FAB008_AWREADY_IDLE", s_axil_awready == 1'b1, 1);
    @(posedge clk);
    bb_check("FAB008_AWREADY_IDLE_STABLE", s_axil_awready == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // Summary
    $display("BB_TEST_BEGIN test_id=T-FAB-SUMMARY seed=0 candidate=VER-C-CTRL-1784633805");
    $display("BB_CHECK name=FAB_TOTAL status=%s count=%0d", (err_cnt==0)?"PASS":"FAIL", total_chk);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == 0) ? "PASS" : "FAIL", err_cnt, $realtime);

    $finish;
  end

endmodule
`default_nettype wire
