// tb_dft_lifecycle.sv -- WP-CTRL directed testbench for dft_scan_mbist_controller (M17)
//                       + multidie_stack_test_wrapper (M18) co-sim.
// Profile: system-gpgpu-no-uvm. Directed + SVA + coverage, no UVM.
// Scope: TEST-lifecycle entry to scan/memory/stack modes; DEV/LOCKED deny entry;
//   illegal multi-mode latches test_fault_sticky; functional_clamp during any test;
//   test_epoch increments on test-mode exit; topology consistency check (M18).
`default_nettype none
`timescale 1ns/1ps

module tb_dft_lifecycle;
  // -------------------- M17 DUT --------------------
  logic         clk, rst_n;
  logic         scan_clk, scan_rst_n;
  logic [2:0]   test_mode;
  logic         quiesce_done;
  logic [1:0]   lifecycle_state;
  // scan/mbist widths all =1 (DFT_PROFILE_EVIDENCE_VALID=0)
  logic         scan_in;
  wire          scan_out;
  logic         scan_clk_drv;
  wire          scan_enable;
  wire          occ_sys, occ_gpgpu, occ_mem, occ_hipi;
  wire [3:0]    occ_capture_pulse;
  wire          mbist_start;
  logic         mbist_done, mbist_fail, mbist_multiple_fail;
  logic         mbist_first_fail_addr, mbist_first_fail_data;
  wire          test_mode_active;
  wire          functional_clamp;
  wire [7:0]    test_epoch;
  wire          test_fault_sticky;
  logic         instrument_tdr_in;
  wire          instrument_tdr_out;
  logic         instrument_sel;

  dft_scan_mbist_controller #(
    .DFT_PROFILE_EVIDENCE_VALID(0)
  ) m17 (
    .clk, .rst_n,
    .scan_clk, .scan_rst_n,
    .scan_enable,
    .scan_in(scan_in), .scan_out,
    .occ_clk_sys_bypass(occ_sys), .occ_clk_gpgpu_bypass(occ_gpgpu),
    .occ_clk_mem_bypass(occ_mem), .occ_clk_hipi_bypass(occ_hipi),
    .occ_capture_pulse,
    .mbist_start, .mbist_done, .mbist_fail,
    .mbist_first_fail_addr, .mbist_first_fail_data, .mbist_multiple_fail,
    .test_mode, .test_mode_active, .functional_clamp,
    .instrument_tdr_in, .instrument_tdr_out, .instrument_sel,
    .lifecycle_state, .quiesce_done,
    .test_epoch, .test_fault_sticky
  );

  // -------------------- M18 DUT --------------------
  wire          tsv_loopback_en_p, tsv_loopback_en_m, tsv_loopback_en_c, tsv_loopback_en_s;
  logic         tsv_loopback_result, tsv_stuck_at_detected;
  wire  [5:0]   wrapper_bypass;
  wire          wrapper_sel;
  wire          wrapper_shift_en;
  logic [7:0]   assembly_topology_id = 8'h06;
  logic [5:0]   present_die_bitmap    = 6'b111111;
  wire          stack_test_active;
  wire [3:0]    stack_test_epoch;
  logic         stack_tdi = 1'b0;
  wire          stack_tdo, stack_tdo_oe;

  multidie_stack_test_wrapper #(
    .DFT_PROFILE_EVIDENCE_VALID(0)
  ) m18 (
    .clk, .rst_n,
    .stack_tdi, .stack_tdo, .stack_tdo_oe,
    .fpp_tx(), .fpp_rx(1'b0), .fpp_clk(),
    .tsv_payload_loopback_en(tsv_loopback_en_p),
    .tsv_mask_loopback_en(tsv_loopback_en_m),
    .tsv_check_loopback_en(tsv_loopback_en_c),
    .tsv_ctrl_loopback_en(tsv_loopback_en_s),
    .tsv_loopback_result, .tsv_stuck_at_detected,
    .wrapper_bypass, .wrapper_sel, .wrapper_shift_en,
    .assembly_topology_id, .present_die_bitmap,
    .instrument_tdr_in(instrument_tdr_out),
    .instrument_tdr_out(),
    .instrument_sel(instrument_sel),
    .lifecycle_state,
    .stack_test_active, .stack_test_epoch
  );

  // ---------------------- clocks ----------------------
  localparam CLK_PERIOD_NS = 2.0;
  initial clk = 1'b0;
  always #(CLK_PERIOD_NS/2.0) clk = ~clk;

  initial scan_clk = 1'b0;
  always #(CLK_PERIOD_NS) scan_clk = ~scan_clk;   // 250 MHz scan shift (<=50 MHz contract not enforced here)

  initial begin
    #(CLK_PERIOD_NS * 200_000);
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

  // SVA: functional_clamp asserted whenever test_mode_active
  default disable iff (!rst_n);
  clamp_when_active: assert property (
    @(posedge clk) test_mode_active |-> functional_clamp
  ) else begin $display("BB_CHECK name=SVA_CLAMP_ACTIVE status=FAIL count=1"); errors=errors+1; end

  // SVA: non-TEST lifecycle cannot have test_mode_active
  only_test_active: assert property (
    @(posedge clk) (lifecycle_state != 2'b00) |-> !test_mode_active
  ) else begin $display("BB_CHECK name=SVA_NONTEST_NO_TEST status=FAIL count=1"); errors=errors+1; end

  // SVA: test_fault_sticky is sticky once set
  sticky_persistent: assert property (
    @(posedge clk)
    (test_fault_sticky === 1'b1) |=> (test_fault_sticky === 1'b1)
  ) else begin $display("BB_CHECK name=SVA_FAULT_STICKY status=FAIL count=1"); errors=errors+1; end

  task automatic do_reset(input logic [1:0] lc, input logic [2:0] tm);
    begin
      scan_rst_n = 1'b0;
      rst_n      = 1'b0;
      test_mode  = tm;
      lifecycle_state = lc;
      quiesce_done = 1'b0;
      instrument_tdr_in = 1'b0;
      instrument_sel    = 1'b0;
      scan_in           = 1'b0;
      mbist_done        = 1'b1;  // all-done idle
      mbist_fail        = 1'b0;
      mbist_multiple_fail = 1'b0;
      mbist_first_fail_addr = 1'b0;
      mbist_first_fail_data = 1'b0;
      tsv_loopback_result = 1'b0;
      tsv_stuck_at_detected = 1'b0;
      repeat (10) @(posedge clk);
      rst_n      = 1'b1;
      scan_rst_n = 1'b1;
      repeat (4) @(posedge clk);
    end
  endtask

  logic [7:0] epoch_before;

  initial begin
    // ---------- TEST + scan mode ----------
    do_reset(2'b00, 3'b010);  // SCAN_SHIFT
    quiesce_done = 1'b1;
    repeat (5) @(posedge clk);
    emit_check("SCAN_ENTERED",   (m17.state_q == m17.ST_SCAN_SHIFT));
    emit_check("FUNCTIONAL_CLAMP", (functional_clamp === 1'b1));
    emit_check("SCAN_ENABLE_HI", (scan_enable === 1'b1));
    epoch_before = test_epoch;
    // exit: deassert quiesce / change lifecycle
    lifecycle_state = 2'b01;  // DEV -> entry_guard_ok falls
    repeat (5) @(posedge clk);
    emit_check("SCAN_EXIT_TO_MISSION", (m17.state_q == m17.ST_MISSION));
    // test_epoch should have incremented on exit
    emit_check("EPOCH_INCREMENTED", (test_epoch == (epoch_before + 8'h01)));

    // ---------- TEST + memory test ----------
    do_reset(2'b00, 3'b100);  // MEMORY_TEST
    quiesce_done = 1'b1;
    repeat (5) @(posedge clk);
    emit_check("MEMTEST_ENTERED", (m17.state_q == m17.ST_MEMORY_TEST));
    // mbist_start held low because DFT_PROFILE_EVIDENCE_VALID=0
    emit_check("MBIST_START_EVIDENCE_GATED", (mbist_start === 1'b0));
    // Force done-all -> MISSION
    mbist_done = 1'b1;
    repeat (5) @(posedge clk);
    emit_check("MEMTEST_DONE_EXIT", (m17.state_q == m17.ST_MISSION));

    // ---------- illegal multi-mode latches fault ----------
    do_reset(2'b00, 3'b011);  // 2 bits set -> illegal
    quiesce_done = 1'b1;
    repeat (5) @(posedge clk);
    emit_check("ILLEGAL_FAULT_STICKY", (test_fault_sticky === 1'b1));
    // state held at MISSION
    emit_check("ILLEGAL_MISSION_HOLD", (m17.state_q == m17.ST_MISSION));

    // ---------- DEV blocks entry ----------
    do_reset(2'b01, 3'b001);
    quiesce_done = 1'b1;
    instrument_sel = 1'b1;
    repeat (5) @(posedge clk);
    emit_check("DEV_NO_TEST_ENTRY", (m17.state_q == m17.ST_MISSION));

    // ---------- LOCKED blocks entry ----------
    do_reset(2'b10, 3'b001);
    quiesce_done = 1'b1;
    repeat (5) @(posedge clk);
    emit_check("LOCKED_NO_TEST_ENTRY", (m17.state_q == m17.ST_MISSION));

    // ---------- M18 topology error path ----------
    do_reset(2'b00, 3'b001);
    quiesce_done = 1'b1;
    instrument_sel = 1'b1;
    assembly_topology_id = 8'h03;   // mismatch with present_die_bitmap=0x3F (6)
    repeat (5) @(posedge clk);
    emit_check("M18_TOPOLOGY_MISMATCH", (m18.state_q == m18.SS_ERROR));
    assembly_topology_id = 8'h06;   // restore

    // ---------- M18 happy-path serial access + tsv loopback ----------
    do_reset(2'b00, 3'b001);
    quiesce_done = 1'b1;
    instrument_sel = 1'b1;
    repeat (3) @(posedge clk);
    instrument_tdr_in = 1'b1;
    repeat (2) @(posedge clk);
    emit_check("M18_TOPOLOGY_OK",  (m18.state_q == m18.SS_TOPOLOGY_CHECK) ||
                                   (m18.state_q == m18.SS_SERIAL_ACCESS)   ||
                                   (m18.state_q == m18.SS_TSV_LOOPBACK)    ||
                                   (m18.state_q == m18.SS_RESULT_COLLECT));
    instrument_tdr_in = 1'b0;

    repeat (5) @(posedge clk);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime);
    if (errors > 0) $finish(1); else $finish(0);
  end

  covergroup cg_dft @(posedge clk);
    cp_state: coverpoint m17.state_q {
      bins mission = {m17.ST_MISSION};
      bins jtag_b  = {m17.ST_JTAG_BOUNDARY};
      bins scan_s  = {m17.ST_SCAN_SHIFT};
      bins scan_c  = {m17.ST_SCAN_CAPTURE};
      bins mem_t   = {m17.ST_MEMORY_TEST};
    }
    cp_lc:   coverpoint lifecycle_state;
    cp_clamp: coverpoint functional_clamp;
    cp_sticky: coverpoint test_fault_sticky;
  endgroup
  cg_dft u_cg_dft = new();
endmodule
`default_nettype wire
