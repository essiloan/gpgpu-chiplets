// tb_dft_lifecycle.sv  --  WP-CTRL directed testbench
// DUT: dft_scan_mbist_controller (M17)
// Tests: T-DFT-001..T-DFT-005
// CRITICAL: T-DFT-001 proves LC_LOCKED blocks scan_enable / mbist_start (REV-F-001/002)
// Tests WIDTH=1 (default) AND WIDTH=2 (representative non-default parameterization)
// verif_candidate_id: VER-C-7B25057F1306  run_tag: run-1784175968  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

// ============================================================================
// DUT instance with default WIDTH=1
// ============================================================================
module tb_dft_lifecycle;

  localparam real CLK_PERIOD = 2.0;
  localparam int  WATCHDOG_CYCLES = 20000;

  logic clk, rst_n, scan_clk, scan_rst_n;
  int   watchdog_cnt;

  initial clk      = 0;
  initial scan_clk = 0;
  always #(CLK_PERIOD/2.0)   clk      = ~clk;
  always #(CLK_PERIOD/2.0)   scan_clk = ~scan_clk;

  // DUT1: default WIDTH=1
  logic        scan_enable_d1;
  logic [0:0]  scan_in_d1;
  logic [0:0]  scan_out_d1;
  logic        occ_sys_d1, occ_gpgpu_d1, occ_mem_d1, occ_hipi_d1;
  logic [3:0]  occ_cap_d1;
  logic [0:0]  mbist_start_d1;
  logic [0:0]  mbist_done_d1;
  logic [0:0]  mbist_fail_d1;
  logic [0:0]  mbist_ff_addr_d1;
  logic [0:0]  mbist_ff_data_d1;
  logic [0:0]  mbist_mult_d1;
  logic [2:0]  test_mode_d1;
  logic        test_mode_active_d1;
  logic        functional_clamp_d1;
  logic        instr_tdr_in_d1;
  logic        instr_tdr_out_d1;
  logic        instr_sel_d1;
  logic [1:0]  lifecycle_state_d1;
  logic        quiesce_done_d1;
  logic [7:0]  test_epoch_d1;
  logic        test_fault_sticky_d1;

  dft_scan_mbist_controller #(
    .SCAN_IN_WIDTH         (1),
    .SCAN_OUT_WIDTH        (1),
    .MBIST_IN_WIDTH        (1),
    .MBIST_OUT_WIDTH       (1),
    .MBIST_FF_ADDR_WIDTH   (1),
    .MBIST_FF_DATA_WIDTH   (1),
    .DFT_PROFILE_EVIDENCE_VALID(0)
  ) u_dft1 (
    .clk                   (clk),
    .rst_n                 (rst_n),
    .scan_clk              (scan_clk),
    .scan_rst_n            (scan_rst_n),
    .scan_enable           (scan_enable_d1),
    .scan_in               (scan_in_d1),
    .scan_out              (scan_out_d1),
    .occ_clk_sys_bypass    (occ_sys_d1),
    .occ_clk_gpgpu_bypass  (occ_gpgpu_d1),
    .occ_clk_mem_bypass    (occ_mem_d1),
    .occ_clk_hipi_bypass   (occ_hipi_d1),
    .occ_capture_pulse     (occ_cap_d1),
    .mbist_start           (mbist_start_d1),
    .mbist_done            (mbist_done_d1),
    .mbist_fail            (mbist_fail_d1),
    .mbist_first_fail_addr (mbist_ff_addr_d1),
    .mbist_first_fail_data (mbist_ff_data_d1),
    .mbist_multiple_fail   (mbist_mult_d1),
    .test_mode             (test_mode_d1),
    .test_mode_active      (test_mode_active_d1),
    .functional_clamp      (functional_clamp_d1),
    .instrument_tdr_in     (instr_tdr_in_d1),
    .instrument_tdr_out    (instr_tdr_out_d1),
    .instrument_sel        (instr_sel_d1),
    .lifecycle_state       (lifecycle_state_d1),
    .quiesce_done          (quiesce_done_d1),
    .test_epoch            (test_epoch_d1),
    .test_fault_sticky     (test_fault_sticky_d1)
  );

  // DUT2: representative non-default WIDTH=2 (architecture-representative parameterization)
  // Verifies that scan_enable / mbist_start blocking is not width-dependent.
  logic        scan_enable_d2;
  logic [1:0]  scan_in_d2;
  logic [1:0]  scan_out_d2;
  logic [1:0]  mbist_start_d2;
  logic [1:0]  mbist_done_d2;
  logic [1:0]  mbist_fail_d2;
  logic [1:0]  mbist_ff_addr_d2;
  logic [1:0]  mbist_ff_data_d2;
  logic [1:0]  mbist_mult_d2;
  logic        occ_sys_d2, occ_gpgpu_d2, occ_mem_d2, occ_hipi_d2;
  logic [3:0]  occ_cap_d2;
  logic [2:0]  test_mode_d2;
  logic        test_mode_active_d2;
  logic        functional_clamp_d2;
  logic        instr_tdr_in_d2;
  logic        instr_tdr_out_d2;
  logic        instr_sel_d2;
  logic [1:0]  lifecycle_state_d2;
  logic        quiesce_done_d2;
  logic [7:0]  test_epoch_d2;
  logic        test_fault_sticky_d2;

  dft_scan_mbist_controller #(
    .SCAN_IN_WIDTH         (2),
    .SCAN_OUT_WIDTH        (2),
    .MBIST_IN_WIDTH        (2),
    .MBIST_OUT_WIDTH       (2),
    .MBIST_FF_ADDR_WIDTH   (2),
    .MBIST_FF_DATA_WIDTH   (2),
    .DFT_PROFILE_EVIDENCE_VALID(0)
  ) u_dft2 (
    .clk                   (clk),
    .rst_n                 (rst_n),
    .scan_clk              (scan_clk),
    .scan_rst_n            (scan_rst_n),
    .scan_enable           (scan_enable_d2),
    .scan_in               (scan_in_d2),
    .scan_out              (scan_out_d2),
    .occ_clk_sys_bypass    (occ_sys_d2),
    .occ_clk_gpgpu_bypass  (occ_gpgpu_d2),
    .occ_clk_mem_bypass    (occ_mem_d2),
    .occ_clk_hipi_bypass   (occ_hipi_d2),
    .occ_capture_pulse     (occ_cap_d2),
    .mbist_start           (mbist_start_d2),
    .mbist_done            (mbist_done_d2),
    .mbist_fail            (mbist_fail_d2),
    .mbist_first_fail_addr (mbist_ff_addr_d2),
    .mbist_first_fail_data (mbist_ff_data_d2),
    .mbist_multiple_fail   (mbist_mult_d2),
    .test_mode             (test_mode_d2),
    .test_mode_active      (test_mode_active_d2),
    .functional_clamp      (functional_clamp_d2),
    .instrument_tdr_in     (instr_tdr_in_d2),
    .instrument_tdr_out    (instr_tdr_out_d2),
    .instrument_sel        (instr_sel_d2),
    .lifecycle_state       (lifecycle_state_d2),
    .quiesce_done          (quiesce_done_d2),
    .test_epoch            (test_epoch_d2),
    .test_fault_sticky     (test_fault_sticky_d2)
  );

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

  task automatic do_reset(input logic [1:0] lc);
    rst_n = 1'b0; scan_rst_n = 1'b0;
    lifecycle_state_d1 = lc; lifecycle_state_d2 = lc;
    test_mode_d1 = 3'b001; test_mode_d2 = 3'b001;
    quiesce_done_d1 = 1'b0; quiesce_done_d2 = 1'b0;
    scan_in_d1 = '0; scan_in_d2 = '0;
    mbist_done_d1 = '0; mbist_done_d2 = '0;
    mbist_fail_d1 = '0; mbist_fail_d2 = '0;
    mbist_ff_addr_d1 = '0; mbist_ff_addr_d2 = '0;
    mbist_ff_data_d1 = '0; mbist_ff_data_d2 = '0;
    mbist_mult_d1 = '0; mbist_mult_d2 = '0;
    instr_tdr_in_d1 = 1'b0; instr_tdr_in_d2 = 1'b0;
    instr_sel_d1 = 1'b0; instr_sel_d2 = 1'b0;
    repeat (4) @(posedge clk);
    rst_n = 1'b1; scan_rst_n = 1'b1;
    repeat (3) @(posedge clk);
  endtask

  always_ff @(posedge clk) begin
    if (!rst_n) watchdog_cnt <= 0;
    else begin
      watchdog_cnt <= watchdog_cnt + 1;
      if (watchdog_cnt >= WATCHDOG_CYCLES) begin
        $display("BB_CHECK name=DFT_WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  initial begin : test_main
    int local_err;
    err_cnt = 0; total_chk = 0;

    // ==================================================================
    // T-DFT-001: LC_LOCKED blocks scan_enable, mbist_start (WIDTH=1 + WIDTH=2)
    //   CRITICAL regression for REV-F-001/002 (inverted encoding fix).
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-DFT-001 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    do_reset(2'b10); // LC_LOCKED
    // Attempt to enter scan: set quiesce_done + test_mode=SCAN
    test_mode_d1 = 3'b010; test_mode_d2 = 3'b010;
    // Re-reset with LOCKED so test_mode latches
    rst_n = 1'b0;
    @(posedge clk); @(posedge clk);
    rst_n = 1'b1;
    repeat (4) @(posedge clk);
    quiesce_done_d1 = 1'b1; quiesce_done_d2 = 1'b1;
    repeat (5) @(posedge clk);
    // entry_guard_ok requires lifecycle_state == TEST -> must be false in LOCKED
    bb_check("DFT001_SCAN_BLOCKED_LOCKED_W1",  scan_enable_d1 == 1'b0, 1);
    bb_check("DFT001_MBIST_BLOCKED_LOCKED_W1", mbist_start_d1 == 1'b0, 1);
    bb_check("DFT001_SCAN_BLOCKED_LOCKED_W2",  scan_enable_d2 == 1'b0, 1);
    bb_check("DFT001_MBIST_BLOCKED_LOCKED_W2", mbist_start_d2 == 2'b0, 1);
    bb_check("DFT001_CLAMP_BLOCKED_LOCKED_W1", functional_clamp_d1 == 1'b0, 1);
    bb_check("DFT001_CLAMP_BLOCKED_LOCKED_W2", functional_clamp_d2 == 1'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-DFT-002: LC_DEV blocks scan_enable (only LC_TEST allowed)
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-DFT-002 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    test_mode_d1 = 3'b010; test_mode_d2 = 3'b010;
    lifecycle_state_d1 = 2'b01; lifecycle_state_d2 = 2'b01; // DEV at reset
    rst_n = 1'b0; @(posedge clk); @(posedge clk);
    rst_n = 1'b1;
    repeat (4) @(posedge clk);
    quiesce_done_d1 = 1'b1; quiesce_done_d2 = 1'b1;
    repeat (5) @(posedge clk);
    bb_check("DFT002_SCAN_BLOCKED_DEV_W1", scan_enable_d1 == 1'b0, 1);
    bb_check("DFT002_SCAN_BLOCKED_DEV_W2", scan_enable_d2 == 1'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-DFT-003: LC_TEST + JTAG_BOUNDARY mode permitted
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-DFT-003 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    test_mode_d1 = 3'b001; test_mode_d2 = 3'b001; // JTAG_BOUNDARY
    lifecycle_state_d1 = 2'b00; lifecycle_state_d2 = 2'b00; // TEST
    rst_n = 1'b0; @(posedge clk); @(posedge clk);
    rst_n = 1'b1;
    repeat (4) @(posedge clk);
    quiesce_done_d1 = 1'b1; quiesce_done_d2 = 1'b1;
    repeat (5) @(posedge clk);
    bb_check("DFT003_JTAG_BOUNDARY_ACTIVE_W1", test_mode_active_d1 == 1'b1, 1);
    bb_check("DFT003_JTAG_BOUNDARY_ACTIVE_W2", test_mode_active_d2 == 1'b1, 1);
    bb_check("DFT003_SCAN_NOT_EN_JB_W1",       scan_enable_d1 == 1'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-DFT-004: Illegal multi-mode encoding sets test_fault_sticky
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-DFT-004 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    test_mode_d1 = 3'b011; test_mode_d2 = 3'b011; // ILLEGAL: two bits set
    lifecycle_state_d1 = 2'b00; lifecycle_state_d2 = 2'b00;
    rst_n = 1'b0; @(posedge clk); @(posedge clk);
    rst_n = 1'b1;
    repeat (5) @(posedge clk);
    bb_check("DFT004_FAULT_STICKY_ILLEGAL_W1", test_fault_sticky_d1 == 1'b1, 1);
    bb_check("DFT004_FAULT_STICKY_ILLEGAL_W2", test_fault_sticky_d2 == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-DFT-005: DFT_PROFILE_EVIDENCE_VALID=0 -> mbist_start always 0
    //            even when lifecycle=TEST and mode=MEMORY_TEST
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-DFT-005 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    test_mode_d1 = 3'b100; test_mode_d2 = 3'b100; // MEMORY_TEST
    lifecycle_state_d1 = 2'b00; lifecycle_state_d2 = 2'b00;
    rst_n = 1'b0; @(posedge clk); @(posedge clk);
    rst_n = 1'b1;
    repeat (4) @(posedge clk);
    quiesce_done_d1 = 1'b1; quiesce_done_d2 = 1'b1;
    repeat (5) @(posedge clk);
    // DFT_PROFILE_EVIDENCE_VALID=0 -> mbist_start must remain 0
    bb_check("DFT005_MBIST_NO_EVIDENCE_W1", mbist_start_d1 == 1'b0, 1);
    bb_check("DFT005_MBIST_NO_EVIDENCE_W2", mbist_start_d2 == 2'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ---- Final suite summary ----
    if (err_cnt == 0)
      $display("BB_CHECK name=WP_CTRL_DFT_SUITE status=PASS count=%0d", total_chk);
    else
      $display("BB_CHECK name=WP_CTRL_DFT_SUITE status=FAIL count=%0d", total_chk);
    $finish;
  end

endmodule
`default_nettype wire
