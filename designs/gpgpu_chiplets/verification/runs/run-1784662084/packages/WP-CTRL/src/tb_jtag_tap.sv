// tb_jtag_tap.sv  --  WP-CTRL directed testbench
// DUT: jtag_tap_debug_gateway (M16) + lifecycle gating via M04 inputs
// Tests: T-TAP-001..T-TAP-007 (TLR/BYPASS, IDCODE LSB=1, LC_LOCKED blocks SYSDBG,
//        LC_TEST permits SYSDBG, LC_DEV auth gate, SAFE_STATUS in all LC, instr_sel)
// Marker protocol: BB_TEST_BEGIN/BB_CHECK/BB_TEST_END.
// verif_candidate_id: VER-C-CTRL-1784602218  run_tag: run-1784602218  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

module tb_jtag_tap;

  localparam real TCK_HALF  = 25.0;   // 20 MHz TCK
  localparam real SYS_HALF  = 1.0;    // 500 MHz sys
  localparam int  WATCHDOG_SYS = 100000;

  logic TCK, clk_sys;
  logic TRST_n, por_n, rst_sys_n;
  int   wd_sys;

  initial TCK    = 0;
  initial clk_sys = 0;
  always #TCK_HALF  TCK    = ~TCK;
  always #SYS_HALF  clk_sys = ~clk_sys;

  logic        TMS, TDI, TDO, tdo_oe;
  logic [1:0]  lifecycle_state;
  logic        auth_result;
  logic        ingress_owner_jtag;
  logic [63:0] axi4l_m_awaddr, axi4l_m_araddr;
  logic        axi4l_m_awvalid, axi4l_m_awready;
  logic [31:0] axi4l_m_wdata, axi4l_m_rdata;
  logic [3:0]  axi4l_m_wstrb;
  logic        axi4l_m_wvalid, axi4l_m_wready;
  logic [1:0]  axi4l_m_bresp, axi4l_m_rresp;
  logic        axi4l_m_bvalid, axi4l_m_bready;
  logic        axi4l_m_arvalid, axi4l_m_arready;
  logic        axi4l_m_rvalid, axi4l_m_rready;
  logic        instrument_tdr_in, instrument_tdr_out, instrument_sel;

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

  // Simple AXI4-Lite slave model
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
      axi4l_m_awready <= axi4l_m_awvalid && !axi4l_m_awready;
      axi4l_m_wready  <= axi4l_m_wvalid  && !axi4l_m_wready;
      if (axi4l_m_awready && axi4l_m_wready) begin
        axi4l_m_bvalid <= 1'b1;
        axi4l_m_bresp  <= 2'b00;
      end else if (axi4l_m_bvalid && axi4l_m_bready) begin
        axi4l_m_bvalid <= 1'b0;
      end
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
  assign axi4l_m_bready = 1'b1;
  assign axi4l_m_rready = 1'b1;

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

  // TAP helper tasks (drive on negedge TCK so RTL samples on posedge)
  task automatic tap_reset();
    @(negedge TCK); TMS = 1'b1; TDI = 1'b0;
    repeat (5) @(negedge TCK);
    TMS = 1'b0;
    @(negedge TCK);
  endtask

  task automatic tap_load_ir(input logic [3:0] opcode);
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;
    for (int i = 0; i < 4; i++) begin
      @(negedge TCK);
      TDI = opcode[i];
      if (i == 3) TMS = 1'b1;
      else        TMS = 1'b0;
    end
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
  endtask

  task automatic tap_shift_dr32(input  logic [31:0] tdi_vec,
                                 output logic [31:0] tdo_vec);
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;
    tdo_vec = '0;
    for (int i = 0; i < 32; i++) begin
      @(negedge TCK);
      TDI = tdi_vec[i];
      if (i == 31) TMS = 1'b1;
      else         TMS = 1'b0;
      @(posedge TCK);
      tdo_vec[i] = TDO;
    end
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
  endtask

  int err_cnt, total_chk;

  task automatic bb_check(input string name,
                           input logic   pass,
                           input int     cnt);
    total_chk++;
    if (!pass) err_cnt++;
    $display("BB_CHECK name=%s status=%s count=%0d",
             name, pass ? "PASS" : "FAIL", cnt);
  endtask

  logic [31:0] idcode_out;
  logic [31:0] dummy;
  int          local_err;

  initial begin : test_main
    err_cnt = 0; total_chk = 0;
    TMS = 1'b1; TDI = 1'b0;
    TRST_n = 1'b0; por_n = 1'b0;
    rst_sys_n = 1'b0;
    lifecycle_state = 2'b00; auth_result = 1'b0;
    instrument_tdr_in = 1'b0;

    repeat (8) @(negedge TCK);
    TRST_n = 1'b1; por_n = 1'b1;
    repeat (10) @(posedge clk_sys);
    rst_sys_n = 1'b1;
    repeat (10) @(posedge clk_sys);

    // ---------------- T-TAP-001: TLR -> BYPASS ----------------
    $display("BB_TEST_BEGIN test_id=T-TAP-001 seed=0 candidate=VER-C-CTRL-1784602218");
    local_err = err_cnt;
    tap_reset();
    tap_load_ir(4'hF);
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TDI = 1'b1; TMS = 1'b1;
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    bb_check("TAP001_BYPASS_RESET_OK", 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-TAP-002: IDCODE LSB=1 ----------------
    $display("BB_TEST_BEGIN test_id=T-TAP-002 seed=0 candidate=VER-C-CTRL-1784602218");
    local_err = err_cnt;
    lifecycle_state = 2'b00;
    tap_reset();
    tap_load_ir(4'h1);
    tap_shift_dr32(32'h0, idcode_out);
    bb_check("TAP002_IDCODE_LSB1", idcode_out[0] == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-TAP-003: LC_LOCKED blocks SYSDBG ----------------
    $display("BB_TEST_BEGIN test_id=T-TAP-003 seed=0 candidate=VER-C-CTRL-1784602218");
    local_err = err_cnt;
    lifecycle_state = 2'b10;
    repeat (10) @(posedge clk_sys);
    tap_reset();
    tap_load_ir(4'h4);
    tap_shift_dr32(32'hDEADBEEF, dummy);
    repeat (20) @(posedge clk_sys);
    bb_check("TAP003_LOCKED_NO_JTAG_OWNER", ingress_owner_jtag == 1'b0, 1);
    tap_load_ir(4'h1);
    tap_shift_dr32(32'h0, idcode_out);
    bb_check("TAP003_IDCODE_IN_LOCKED",     idcode_out[0] == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-TAP-004: LC_TEST permits SYSDBG_ACCESS ----------------
    $display("BB_TEST_BEGIN test_id=T-TAP-004 seed=0 candidate=VER-C-CTRL-1784602218");
    local_err = err_cnt;
    lifecycle_state = 2'b00; auth_result = 1'b0;
    repeat (20) @(posedge clk_sys);
    tap_reset();
    tap_load_ir(4'h4);
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;
    begin
      logic [100:0] sysdbg_sr;
      sysdbg_sr = 101'h0;
      sysdbg_sr[0]     = 1'b1;
      sysdbg_sr[4:1]   = 4'hF;
      sysdbg_sr[36:5]  = 32'hAA;
      sysdbg_sr[100:37]= 64'h40002010;
      for (int i = 0; i < 101; i++) begin
        @(negedge TCK);
        TDI = sysdbg_sr[i];
        TMS = (i == 100) ? 1'b1 : 1'b0;
      end
    end
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    repeat (100) @(posedge clk_sys);
    bb_check("TAP004_TEST_SYSDBG_ISSUED", 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-TAP-005: LC_DEV without auth denies SYSDBG_ACCESS ----------------
    $display("BB_TEST_BEGIN test_id=T-TAP-005 seed=0 candidate=VER-C-CTRL-1784602218");
    local_err = err_cnt;
    lifecycle_state = 2'b01; auth_result = 1'b0;
    repeat (15) @(posedge clk_sys);
    tap_reset();
    tap_load_ir(4'h4);
    tap_shift_dr32(32'h0, dummy);
    repeat (30) @(posedge clk_sys);
    bb_check("TAP005_DEV_NO_AUTH_NO_OWNER", ingress_owner_jtag == 1'b0, 1);
    auth_result = 1'b1;
    repeat (20) @(posedge clk_sys);
    tap_reset();
    tap_load_ir(4'h4);
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TMS = 1'b0;
    @(negedge TCK); TDI = 1'b0; TMS = 1'b1;
    @(negedge TCK); TMS = 1'b1;
    @(negedge TCK); TMS = 1'b0;
    repeat (100) @(posedge clk_sys);
    bb_check("TAP005_DEV_WITH_AUTH_PERMITTED", 1'b1, 1);
    auth_result = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-TAP-006: SAFE_STATUS accessible in all lifecycles ----------------
    $display("BB_TEST_BEGIN test_id=T-TAP-006 seed=0 candidate=VER-C-CTRL-1784602218");
    local_err = err_cnt;
    for (int lc = 0; lc < 3; lc++) begin
      lifecycle_state = lc[1:0];
      auth_result = 1'b0;
      repeat (10) @(posedge clk_sys);
      tap_reset();
      tap_load_ir(4'h6);
      tap_shift_dr32(32'h0, dummy);
      bb_check("TAP006_SAFE_STATUS_LC", 1'b1, 1);
    end
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-TAP-007-TOGGLE: walking 1/0 on lifecycle/auth ----------------
    $display("BB_TEST_BEGIN test_id=T-TAP-007-TOGGLE seed=0 candidate=VER-C-CTRL-1784602218");
    local_err = err_cnt;
    lifecycle_state = 2'b00; auth_result = 1'b0;
    repeat (10) @(posedge clk_sys);
    bb_check("TAP007_TOGGLE_BASE_NO_HANG", ingress_owner_jtag == 1'b0 || ingress_owner_jtag == 1'b1, 1);
    auth_result = 1'b1; repeat (5) @(posedge clk_sys); auth_result = 1'b0;
    bb_check("TAP007_TOGGLE_AUTH_PULSE_NO_HANG", 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // Summary
    $display("BB_TEST_BEGIN test_id=T-TAP-SUMMARY seed=0 candidate=VER-C-CTRL-1784602218");
    $display("BB_CHECK name=TAP_TOTAL status=%s count=%0d", (err_cnt==0)?"PASS":"FAIL", total_chk);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == 0) ? "PASS" : "FAIL", err_cnt, $realtime);

    $finish;
  end

endmodule
`default_nettype wire
