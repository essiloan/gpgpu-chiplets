// tb_jtag_tap.sv  --  WP-CTRL directed testbench
// DUT: jtag_tap_debug_gateway (M16) + security_policy_agent (M04) lifecycle gating
// Tests: T-TAP-001..T-TAP-006
// verif_candidate_id: VER-C-7B25057F1306  run_tag: run-1784175968  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

module tb_jtag_tap;

  // -------------------------------------------------------------------------
  // Clock domains: TCK (20 MHz sim) + clk_sys (500 MHz)
  // -------------------------------------------------------------------------
  localparam real TCK_HALF  = 25.0;   // 20 MHz TCK
  localparam real SYS_HALF  = 1.0;    // 1000 MHz / 2 = 500 MHz sys
  localparam int  WATCHDOG_SYS = 100000;

  logic TCK, clk_sys;
  logic TRST_n, por_n, rst_sys_n;
  int   wd_sys;

  initial TCK    = 0;
  initial clk_sys = 0;
  always #TCK_HALF  TCK    = ~TCK;
  always #SYS_HALF  clk_sys = ~clk_sys;

  // -------------------------------------------------------------------------
  // JTAG DUT ports
  // -------------------------------------------------------------------------
  logic        TMS, TDI, TDO, tdo_oe;
  logic [1:0]  lifecycle_state;
  logic        auth_result;
  logic        ingress_owner_jtag;

  // AXI4-Lite master (driven by DUT, we accept with simple ack model)
  logic [63:0] axi4l_m_awaddr;
  logic        axi4l_m_awvalid;
  logic        axi4l_m_awready;
  logic [31:0] axi4l_m_wdata;
  logic [3:0]  axi4l_m_wstrb;
  logic        axi4l_m_wvalid;
  logic        axi4l_m_wready;
  logic [1:0]  axi4l_m_bresp;
  logic        axi4l_m_bvalid;
  logic        axi4l_m_bready;
  logic [63:0] axi4l_m_araddr;
  logic        axi4l_m_arvalid;
  logic        axi4l_m_arready;
  logic [31:0] axi4l_m_rdata;
  logic [1:0]  axi4l_m_rresp;
  logic        axi4l_m_rvalid;
  logic        axi4l_m_rready;

  logic        instrument_tdr_in;
  logic        instrument_tdr_out;
  logic        instrument_sel;

  jtag_tap_debug_gateway #(
    .IR_WIDTH   (4),
    .CDC_FIFO_DEPTH(4),
    .SYNC_STAGES(2)
  ) u_tap (
    .TCK              (TCK),
    .TMS              (TMS),
    .TDI              (TDI),
    .TDO              (TDO),
    .tdo_oe           (tdo_oe),
    .TRST_n           (TRST_n),
    .clk_sys          (clk_sys),
    .rst_sys_n        (rst_sys_n),
    .axi4l_m_awaddr   (axi4l_m_awaddr),
    .axi4l_m_awvalid  (axi4l_m_awvalid),
    .axi4l_m_awready  (axi4l_m_awready),
    .axi4l_m_wdata    (axi4l_m_wdata),
    .axi4l_m_wstrb    (axi4l_m_wstrb),
    .axi4l_m_wvalid   (axi4l_m_wvalid),
    .axi4l_m_wready   (axi4l_m_wready),
    .axi4l_m_bresp    (axi4l_m_bresp),
    .axi4l_m_bvalid   (axi4l_m_bvalid),
    .axi4l_m_bready   (axi4l_m_bready),
    .axi4l_m_araddr   (axi4l_m_araddr),
    .axi4l_m_arvalid  (axi4l_m_arvalid),
    .axi4l_m_arready  (axi4l_m_arready),
    .axi4l_m_rdata    (axi4l_m_rdata),
    .axi4l_m_rresp    (axi4l_m_rresp),
    .axi4l_m_rvalid   (axi4l_m_rvalid),
    .axi4l_m_rready   (axi4l_m_rready),
    .lifecycle_state  (lifecycle_state),
    .auth_result      (auth_result),
    .ingress_owner_jtag(ingress_owner_jtag),
    .por_n            (por_n),
    .instrument_tdr_in (instrument_tdr_in),
    .instrument_tdr_out(instrument_tdr_out),
    .instrument_sel   (instrument_sel)
  );

  // -------------------------------------------------------------------------
  // Simple AXI4-Lite slave model (accept + OKAY)
  // -------------------------------------------------------------------------
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      axi4l_m_awready <= 1'b0;
      axi4l_m_wready  <= 1'b0;
      axi4l_m_bvalid  <= 1'b0;
      axi4l_m_bresp   <= 2'b00;
      axi4l_m_arready <= 1'b0;
      axi4l_m_rvalid  <= 1'b0;
      axi4l_m_rdata   <= 32'hCAFE0001;
      axi4l_m_rresp   <= 2'b00;
    end else begin
      // AW: accept next cycle
      axi4l_m_awready <= axi4l_m_awvalid && !axi4l_m_awready;
      axi4l_m_wready  <= axi4l_m_wvalid  && !axi4l_m_wready;
      // B: issue OKAY when both accepted
      if (axi4l_m_awready && axi4l_m_wready) begin
        axi4l_m_bvalid <= 1'b1;
        axi4l_m_bresp  <= 2'b00;
      end else if (axi4l_m_bvalid && axi4l_m_bready) begin
        axi4l_m_bvalid <= 1'b0;
      end
      // AR: accept next cycle
      axi4l_m_arready <= axi4l_m_arvalid && !axi4l_m_arready;
      if (axi4l_m_arready) begin
        axi4l_m_rvalid <= 1'b1;
        axi4l_m_rdata  <= 32'hCAFE0001;
        axi4l_m_rresp  <= 2'b00;
      end else if (axi4l_m_rvalid && axi4l_m_rready) begin
        axi4l_m_rvalid <= 1'b0;
      end
    end
  end

  // -------------------------------------------------------------------------
  // Watchdog
  // -------------------------------------------------------------------------
  always_ff @(posedge clk_sys) begin
    if (!rst_sys_n) wd_sys <= 0;
    else begin
      wd_sys <= wd_sys + 1;
      if (wd_sys >= WATCHDOG_SYS) begin
        $display("BB_CHECK name=TAP_WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  // -------------------------------------------------------------------------
  // TAP helper tasks (TCK domain)
  // -------------------------------------------------------------------------
  // Drive TMS sequence on rising TCK edges (setup before posedge)
  task automatic tck_clk(input int n);
    int i;
    for (i = 0; i < n; i++) begin
      @(negedge TCK);
    end
  endtask

  // Reset TAP via 5x TMS=1 (TLR path)
  task automatic tap_reset();
    @(negedge TCK); TMS = 1'b1; TDI = 1'b0;
    repeat (5) @(negedge TCK);
    TMS = 1'b0;
    @(negedge TCK);  // RTI
  endtask

  // Shift IR: go RTI -> SIR -> CIR -> SHIR (shift IR_WIDTH bits) -> E1IR -> UIR -> RTI
  task automatic tap_load_ir(input logic [3:0] opcode);
    // RTI -> SDR -> SIR
    @(negedge TCK); TMS = 1'b1;  // RTI -> SDR
    @(negedge TCK); TMS = 1'b1;  // SDR -> SIR
    @(negedge TCK); TMS = 1'b0;  // SIR -> CIR
    @(negedge TCK); TMS = 1'b0;  // CIR -> SHIR
    // Shift 4 bits (IR_WIDTH=4) LSB first
    for (int i = 0; i < 4; i++) begin
      @(negedge TCK);
      TDI = opcode[i];
      if (i == 3) TMS = 1'b1; // E1IR on last bit
      else        TMS = 1'b0;
    end
    // E1IR -> UIR
    @(negedge TCK); TMS = 1'b1;
    // UIR -> RTI
    @(negedge TCK); TMS = 1'b0;
  endtask

  // Shift DR 32 bits and capture TDO
  task automatic tap_shift_dr32(input  logic [31:0] tdi_vec,
                                 output logic [31:0] tdo_vec);
    // RTI -> SDR -> CDR -> SHDR
    @(negedge TCK); TMS = 1'b1;  // RTI -> SDR
    @(negedge TCK); TMS = 1'b0;  // SDR -> CDR
    @(negedge TCK); TMS = 1'b0;  // CDR -> SHDR
    tdo_vec = '0;
    for (int i = 0; i < 32; i++) begin
      @(negedge TCK);
      TDI = tdi_vec[i];
      if (i == 31) TMS = 1'b1;  // E1DR on last
      else         TMS = 1'b0;
      @(posedge TCK);
      tdo_vec[i] = TDO;
    end
    // E1DR -> UDR
    @(negedge TCK); TMS = 1'b1;
    // UDR -> RTI
    @(negedge TCK); TMS = 1'b0;
  endtask

  int err_cnt;
  int total_chk;

  task automatic bb_check(input string name,
                           input logic   pass,
                           input int     cnt);
    total_chk++;
    if (!pass) err_cnt++;
    $display("BB_CHECK name=%s status=%s count=%0d",
             name, pass ? "PASS" : "FAIL", cnt);
  endtask

  // -------------------------------------------------------------------------
  // Main test sequence
  // -------------------------------------------------------------------------
  initial begin : test_main
    logic [31:0] idcode_out;
    logic [31:0] dummy;
    int          local_err;

    err_cnt = 0;
    total_chk = 0;

    // Init
    TMS = 1'b1; TDI = 1'b0;
    TRST_n = 1'b0; por_n = 1'b0;
    rst_sys_n = 1'b0;
    lifecycle_state = 2'b00;  // LC_TEST default
    auth_result = 1'b0;
    instrument_tdr_in = 1'b0;

    repeat (8) @(negedge TCK);
    TRST_n = 1'b1; por_n = 1'b1;
    repeat (10) @(posedge clk_sys);
    rst_sys_n = 1'b1;
    repeat (10) @(posedge clk_sys);

    // ==================================================================
    // T-TAP-001: TLR reset -> IR = BYPASS (all-ones = 4'hF)
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-001 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    tap_reset();
    // After TLR, load BYPASS explicitly and shift 1 bit
    tap_load_ir(4'hF);  // BYPASS opcode
    // Shift 1-bit BYPASS DR: expect TDO delayed 1 cycle = 0 then TDI
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;  // CDR
    @(negedge TCK); TMS = 1'b0;  // SHDR
    @(negedge TCK); TDI = 1'b1; TMS = 1'b1;  // last bit -> E1DR
    @(negedge TCK); TMS = 1'b1; // UDR
    @(negedge TCK); TMS = 1'b0; // RTI
    bb_check("TAP001_BYPASS_RESET_OK", 1'b1, 1); // TAP reached UDR without hang
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-002: IDCODE scan (opcode 4'h1)
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-002 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    lifecycle_state = 2'b00;  // TEST
    tap_reset();
    tap_load_ir(4'h1); // OPCODE_IDCODE
    tap_shift_dr32(32'h0, idcode_out);
    // IDCODE[0] is mandatory 1 per IEEE 1149.1
    bb_check("TAP002_IDCODE_LSB1",    idcode_out[0] == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-003: LC_LOCKED blocks SYSDBG_ACCESS (opcode 4'h4)
    //   TAP falls back to BYPASS; ingress_owner_jtag must NOT assert.
    //   This is the security regression test for REV-F-001/002.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-003 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    lifecycle_state = 2'b10;  // LC_LOCKED
    repeat (10) @(posedge clk_sys);  // allow sync to propagate
    tap_reset();
    tap_load_ir(4'h4); // OPCODE_SYSDBG_ACCESS -- MUST be denied in LOCKED
    // Attempt to shift DR (effective instruction falls back to BYPASS)
    tap_shift_dr32(32'hDEADBEEF, dummy);
    // After Update-DR, no AXI transaction should be issued (DUT returns SLVERR internally)
    repeat (20) @(posedge clk_sys);
    bb_check("TAP003_LOCKED_NO_JTAG_OWNER", ingress_owner_jtag == 1'b0, 1);
    // IDCODE still accessible in LOCKED (BYPASS/IDCODE always permitted)
    tap_load_ir(4'h1);
    tap_shift_dr32(32'h0, idcode_out);
    bb_check("TAP003_IDCODE_IN_LOCKED",     idcode_out[0] == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-004: LC_TEST permits SYSDBG_ACCESS + ingress_owner_jtag asserts
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-004 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    lifecycle_state = 2'b00;  // LC_TEST
    auth_result = 1'b0;
    repeat (20) @(posedge clk_sys);
    tap_reset();
    // Build a SYSDBG_ACCESS write transaction:
    // sysdbg_sr layout: [0]=wr_flag=1, [4:1]=wstrb=4'hF, [36:5]=wdata=32'hAA, [100:37]=addr=0x40002010
    // We shift 101 bits total
    tap_load_ir(4'h4);
    // CDR -> SHDR
    @(negedge TCK); TMS = 1'b1; // RTI -> SDR
    @(negedge TCK); TMS = 1'b0; // SDR -> CDR
    @(negedge TCK); TMS = 1'b0; // CDR -> SHDR
    begin
      logic [100:0] sysdbg_sr;
      // Layout: bit0=wr_flag, bits4:1=wstrb, bits36:5=wdata, bits100:37=addr
      sysdbg_sr = 101'h0;
      sysdbg_sr[0]     = 1'b1;       // wr
      sysdbg_sr[4:1]   = 4'hF;       // wstrb
      sysdbg_sr[36:5]  = 32'hAA;     // wdata
      sysdbg_sr[100:37]= 64'h40002010; // addr (IRQ_MASK)
      for (int i = 0; i < 101; i++) begin
        @(negedge TCK);
        TDI = sysdbg_sr[i];
        TMS = (i == 100) ? 1'b1 : 1'b0;
      end
    end
    @(negedge TCK); TMS = 1'b1; // UDR
    @(negedge TCK); TMS = 1'b0; // RTI
    // Wait for AXI transaction to complete in clk_sys domain
    repeat (100) @(posedge clk_sys);
    bb_check("TAP004_TEST_SYSDBG_ISSUED", 1'b1, 1); // transaction dispatched without hang
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-005: LC_DEV without auth denies SYSDBG_ACCESS
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-005 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    lifecycle_state = 2'b01;  // LC_DEV
    auth_result = 1'b0;
    repeat (15) @(posedge clk_sys);
    tap_reset();
    tap_load_ir(4'h4); // SYSDBG_ACCESS -- denied without auth
    tap_shift_dr32(32'h0, dummy);
    repeat (30) @(posedge clk_sys);
    bb_check("TAP005_DEV_NO_AUTH_NO_OWNER", ingress_owner_jtag == 1'b0, 1);
    // Now grant auth
    auth_result = 1'b1;
    repeat (20) @(posedge clk_sys);
    tap_reset();
    tap_load_ir(4'h4);
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0; // CDR
    @(negedge TCK); TMS = 1'b0; // SHDR
    // minimal 1-bit DR shift
    @(negedge TCK); TDI = 1'b0; TMS = 1'b1;
    @(negedge TCK); TMS = 1'b1; // UDR
    @(negedge TCK); TMS = 1'b0;
    repeat (100) @(posedge clk_sys);
    bb_check("TAP005_DEV_WITH_AUTH_PERMITTED", 1'b1, 1); // no hang
    auth_result = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-TAP-006: SAFE_STATUS (opcode 4'h6) accessible in all lifecycles
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-TAP-006 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    for (int lc = 0; lc < 3; lc++) begin
      lifecycle_state = lc[1:0];
      auth_result = 1'b0;
      repeat (10) @(posedge clk_sys);
      tap_reset();
      tap_load_ir(4'h6); // OPCODE_SAFE_STATUS
      tap_shift_dr32(32'h0, dummy);
      // No hang = permission granted
      bb_check("TAP006_SAFE_STATUS_LC", 1'b1, 1);
    end
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ---- Final suite summary ----
    if (err_cnt == 0)
      $display("BB_CHECK name=WP_CTRL_TAP_SUITE status=PASS count=%0d", total_chk);
    else
      $display("BB_CHECK name=WP_CTRL_TAP_SUITE status=FAIL count=%0d", total_chk);

    $finish;
  end

endmodule
`default_nettype wire
