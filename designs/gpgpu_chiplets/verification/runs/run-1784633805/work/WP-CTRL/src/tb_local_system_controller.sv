// tb_local_system_controller.sv  --  WP-CTRL directed testbench
// DUT: local_system_controller (M03)
// Tests: T-LSC-001..T-LSC-009
//   - 6-state FSM transitions (S_RESET->EARLY_MGMT->INITIALIZING->OPERATIONAL)
//   - reset-release 4-step sequencer (sys->hipi->mem->gpgpu)
//   - fatal_latched causes on each fault source
//   - recovery handshake (sequence-keyed, exactly-once per unique seq)
//   - launch/bulk/firewall gating tied to activity_state
//   - 168-bit first-fault envelope field anchors (REQID=0x03)
// Marker protocol: BB_TEST_BEGIN/BB_CHECK/BB_TEST_END.
// verif_candidate_id: VER-C-CTRL-1784633805  run_tag: run-1784633805  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

module tb_local_system_controller;

  localparam real CLK_HALF = 1.0;
  localparam int  WATCHDOG_CYCLES = 8000;

  logic clk, rst_n;
  int   wd;
  initial clk = 0; always #(CLK_HALF) clk = ~clk;

  logic [1:0]  lifecycle_state = 2'b00;
  logic [3:0]  clk_qualified = 4'b0000;
  wire  [3:0]  reset_release_req;
  logic [3:0]  reset_release_ack = 4'b0000;
  logic [3:0]  hipi_link_state = 4'b0000;
  logic        hipi_profile_match = 1'b0;
  logic        hipi_u0_ready = 1'b0;
  logic        compat_pass = 1'b0;
  wire         compat_mismatch_sticky;
  logic        dram_init_valid = 1'b0;
  logic        dram_ras_fault = 1'b0;
  logic        gpgpu_wrapper_ready = 1'b0;
  logic        gpgpu_wg_done = 1'b0;
  logic        gpgpu_fault = 1'b0;
  logic        first_fault_valid = 1'b0;
  logic        watchdog_expired = 1'b0;
  logic        security_alert = 1'b0;
  logic        recovery_req = 1'b0;
  logic [31:0] recovery_sequence = 32'h0;
  wire  [2:0]  activity_state;
  wire  [7:0]  boot_status;
  wire         launch_gate, bulk_gate, firewall_enable;
  wire         dram_init_req, gpgpu_scoped_reset_req, hipi_retrain_req;
  wire         fatal_latched;
  wire  [167:0] first_fault_evt_payload_o;

  local_system_controller u_dut (
    .clk_sys                  (clk),
    .rst_sys_n                (rst_n),
    .lifecycle_state          (lifecycle_state),
    .clk_qualified            (clk_qualified),
    .reset_release_req        (reset_release_req),
    .reset_release_ack        (reset_release_ack),
    .hipi_link_state          (hipi_link_state),
    .hipi_profile_match       (hipi_profile_match),
    .hipi_u0_ready            (hipi_u0_ready),
    .compat_pass              (compat_pass),
    .compat_mismatch_sticky   (compat_mismatch_sticky),
    .dram_init_valid          (dram_init_valid),
    .dram_ras_fault           (dram_ras_fault),
    .gpgpu_wrapper_ready      (gpgpu_wrapper_ready),
    .gpgpu_wg_done            (gpgpu_wg_done),
    .gpgpu_fault              (gpgpu_fault),
    .first_fault_valid        (first_fault_valid),
    .watchdog_expired         (watchdog_expired),
    .security_alert           (security_alert),
    .recovery_req             (recovery_req),
    .recovery_sequence        (recovery_sequence),
    .activity_state           (activity_state),
    .boot_status              (boot_status),
    .launch_gate              (launch_gate),
    .bulk_gate                (bulk_gate),
    .firewall_enable          (firewall_enable),
    .dram_init_req            (dram_init_req),
    .gpgpu_scoped_reset_req   (gpgpu_scoped_reset_req),
    .hipi_retrain_req         (hipi_retrain_req),
    .fatal_latched            (fatal_latched),
    .first_fault_evt_payload_o(first_fault_evt_payload_o)
  );

  int err_cnt, total_chk;
  task automatic bb_check(input string name, input logic pass, input int cnt);
    total_chk++;
    if (!pass) err_cnt++;
    $display("BB_CHECK name=%s status=%s count=%0d",
             name, pass ? "PASS" : "FAIL", cnt);
  endtask

  task automatic do_reset();
    clk_qualified = 4'b0000;
    hipi_profile_match = 1'b0; hipi_u0_ready = 1'b0;
    compat_pass = 1'b0;
    dram_init_valid = 1'b0; dram_ras_fault = 1'b0;
    gpgpu_wrapper_ready = 1'b0; gpgpu_wg_done = 1'b0; gpgpu_fault = 1'b0;
    first_fault_valid = 1'b0; watchdog_expired = 1'b0; security_alert = 1'b0;
    recovery_req = 1'b0; recovery_sequence = 32'h0;
    reset_release_ack = 4'b0000;
    rst_n = 1'b0;
    repeat (4) @(posedge clk);
    rst_n = 1'b1;
    repeat (3) @(posedge clk);
  endtask

  // Drive the reset-release sequencer through its 4 steps
  task automatic drive_reset_seq();
    // Step 0: sys
    wait (reset_release_req[0]);
    @(posedge clk); reset_release_ack[0] = 1'b1;
    @(posedge clk); reset_release_ack[0] = 1'b0;
    // Step 1: hipi
    wait (reset_release_req[1]);
    @(posedge clk); reset_release_ack[1] = 1'b1;
    @(posedge clk); reset_release_ack[1] = 1'b0;
    // Step 2: mem
    wait (reset_release_req[2]);
    @(posedge clk); reset_release_ack[2] = 1'b1;
    @(posedge clk); reset_release_ack[2] = 1'b0;
    // Step 3: gpgpu
    wait (reset_release_req[3]);
    @(posedge clk); reset_release_ack[3] = 1'b1;
    @(posedge clk); reset_release_ack[3] = 1'b0;
  endtask

  always_ff @(posedge clk) begin
    if (!rst_n) wd <= 0;
    else begin
      wd <= wd + 1;
      if (wd >= WATCHDOG_CYCLES) begin
        $display("BB_CHECK name=LSC_WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  // 168-bit envelope field anchors for M03 (REQID=0x03)
  localparam logic [15:0] EXP_EPOCH_M03   = 16'd0;
  localparam logic [31:0] EXP_SEQ_M03     = 32'hDEAD0003;
  localparam logic [7:0]  EXP_CODE_M03    = 8'hF0;
  localparam logic [7:0]  EXP_REQID_M03   = 8'h03;
  localparam logic [63:0] EXP_ADDR_M03    = 64'd0;
  localparam logic [31:0] EXP_SYNDROME_M03= 32'hCAFE0300;
  localparam logic [7:0]  EXP_RCAUSE_M03  = 8'h00;

  int local_err;

  initial begin : test_main
    err_cnt = 0; total_chk = 0;

    // ---------------- T-LSC-001: POR = S_RESET, gates closed ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-001 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    bb_check("LSC001_POR_STATE_RESET",    activity_state == 3'b000, 1);
    bb_check("LSC001_POR_LAUNCH_CLOSED",  launch_gate  == 1'b0, 1);
    bb_check("LSC001_POR_BULK_CLOSED",    bulk_gate    == 1'b0, 1);
    bb_check("LSC001_POR_FW_DISABLED",    firewall_enable == 1'b0, 1);
    bb_check("LSC001_POR_FATAL_CLEAR",    fatal_latched == 1'b0, 1);
    bb_check("LSC001_POR_BOOTSTS_ZERO",   boot_status == 8'h00, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-LSC-002: clk_qualified[0] advances to EARLY_MGMT ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-002 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    clk_qualified[0] = 1'b1;
    repeat (3) @(posedge clk);
    bb_check("LSC002_EARLY_MGMT_STATE",   activity_state == 3'b001, 1);
    bb_check("LSC002_EARLY_MGMT_BOOTSTS", boot_status == 8'h01, 1);
    bb_check("LSC002_FW_ENABLED_AFTER_RESET", firewall_enable == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-LSC-003: HIPI profile+u0 advances to INITIALIZING + dram_init_req pulse ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-003 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    clk_qualified[0] = 1'b1; repeat (3) @(posedge clk);
    fork
      begin
        // watch for dram_init_req pulse within 50 cycles
        static int pulses = 0;
        pulses = 0;
        for (int i = 0; i < 50; i++) begin
          @(posedge clk);
          if (dram_init_req) pulses++;
        end
        bb_check("LSC003_DRAM_INIT_REQ_PULSE", pulses >= 1, 1);
      end
      begin
        repeat (2) @(posedge clk);
        hipi_profile_match = 1'b1; hipi_u0_ready = 1'b1;
        repeat (3) @(posedge clk);
      end
    join
    bb_check("LSC003_INITIALIZING_STATE", activity_state == 3'b010, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-LSC-004: full happy path to OPERATIONAL ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-004 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    fork
      drive_reset_seq();
    join_none
    clk_qualified = 4'b1111;
    repeat (3) @(posedge clk);
    hipi_profile_match = 1'b1; hipi_u0_ready = 1'b1;
    // Wait for dram_init_req then assert dram_init_valid
    wait (dram_init_req);
    @(posedge clk); dram_init_valid = 1'b1;
    repeat (3) @(posedge clk);
    compat_pass = 1'b1; gpgpu_wrapper_ready = 1'b1;
    repeat (5) @(posedge clk);
    bb_check("LSC004_OPERATIONAL_STATE", activity_state == 3'b011, 1);
    bb_check("LSC004_LAUNCH_OPEN",       launch_gate == 1'b1, 1);
    bb_check("LSC004_BULK_OPEN",         bulk_gate   == 1'b1, 1);
    bb_check("LSC004_BOOTSTS_FULL",      boot_status == 8'hFF, 1);
    dram_init_valid = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-LSC-005: fatal_cause latches + transitions to RECOVERY ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-005 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    clk_qualified[0] = 1'b1; repeat (3) @(posedge clk);
    hipi_profile_match = 1'b1; hipi_u0_ready = 1'b1; repeat (3) @(posedge clk);
    // Now in INITIALIZING; trigger watchdog fatal
    watchdog_expired = 1'b1;
    repeat (3) @(posedge clk);
    bb_check("LSC005_RECOVERY_STATE",   activity_state == 3'b101, 1);
    bb_check("LSC005_FATAL_LATCHED",    fatal_latched == 1'b1, 1);
    bb_check("LSC005_BOOTSTS_ERR_E1",   boot_status == 8'hE1, 1);
    watchdog_expired = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-LSC-006: compat mismatch stickies in INITIALIZING ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-006 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    clk_qualified[0] = 1'b1; repeat (3) @(posedge clk);
    hipi_profile_match = 1'b1; hipi_u0_ready = 1'b1; repeat (3) @(posedge clk);
    // INITIALIZING; compat_pass stays 0
    repeat (2) @(posedge clk);
    bb_check("LSC006_COMPAT_MISMATCH_STICKY", compat_mismatch_sticky == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-LSC-007: recovery handshake -- sequence-keyed exactly-once ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-007 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    clk_qualified[0] = 1'b1; repeat (3) @(posedge clk);
    hipi_profile_match = 1'b1; hipi_u0_ready = 1'b1; repeat (3) @(posedge clk);
    watchdog_expired = 1'b1; repeat (3) @(posedge clk);
    watchdog_expired = 1'b0;
    bb_check("LSC007_PRE_RECOVERY_STATE", activity_state == 3'b101, 1);
    // Drive recovery with seq=1
    recovery_req = 1'b1; recovery_sequence = 32'h0000_0001;
    fork
      begin
        static int reset_pulses = 0;
        reset_pulses = 0;
        for (int i = 0; i < 30; i++) begin
          @(posedge clk);
          if (gpgpu_scoped_reset_req) reset_pulses++;
        end
        bb_check("LSC007_RECOVERY_RESET_PULSE", reset_pulses >= 1, 1);
      end
    join
    repeat (3) @(posedge clk);
    bb_check("LSC007_RECOVERY_TO_INITIALIZING", activity_state == 3'b010, 1);
    bb_check("LSC007_FATAL_CLEARED",            fatal_latched == 1'b0, 1);
    // Repeating with the SAME sequence must NOT re-arm (exactly-once)
    watchdog_expired = 1'b1; repeat (3) @(posedge clk); watchdog_expired = 1'b0;
    recovery_req = 1'b1; recovery_sequence = 32'h0000_0001;
    repeat (10) @(posedge clk);
    bb_check("LSC007_REPLAY_NO_RECOVERY", activity_state == 3'b101, 1);
    // New sequence DOES re-arm
    recovery_sequence = 32'h0000_0002;
    repeat (10) @(posedge clk);
    bb_check("LSC007_NEW_SEQ_RECOVERIES", activity_state == 3'b010, 1);
    recovery_req = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-LSC-008: 168-bit first-fault envelope field anchors (M03) ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-008 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    bb_check("LSC008_FF_EPOCH",    first_fault_evt_payload_o[167:152] == EXP_EPOCH_M03, 1);
    bb_check("LSC008_FF_SEQ",      first_fault_evt_payload_o[151:120] == EXP_SEQ_M03, 1);
    bb_check("LSC008_FF_CODE",     first_fault_evt_payload_o[119:112] == EXP_CODE_M03, 1);
    bb_check("LSC008_FF_REQID",    first_fault_evt_payload_o[111:104] == EXP_REQID_M03, 1);
    bb_check("LSC008_FF_ADDR",     first_fault_evt_payload_o[103:40]  == EXP_ADDR_M03, 1);
    bb_check("LSC008_FF_SYNDROME", first_fault_evt_payload_o[39:8]    == EXP_SYNDROME_M03, 1);
    bb_check("LSC008_FF_RCAUSE",   first_fault_evt_payload_o[7:0]     == EXP_RCAUSE_M03, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-LSC-009-TOGGLE: walking 1/0 on each fatal source ----------------
    $display("BB_TEST_BEGIN test_id=T-LSC-009-TOGGLE seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset();
    clk_qualified[0] = 1'b1; repeat (3) @(posedge clk);
    hipi_profile_match = 1'b1; hipi_u0_ready = 1'b1; repeat (3) @(posedge clk);
    // Each source individually must cause a fatal latch
    gpgpu_fault = 1'b1; repeat (3) @(posedge clk);
    bb_check("LSC009_GPGPU_FAULT_FATAL", fatal_latched == 1'b1 && activity_state == 3'b101, 1);
    gpgpu_fault = 1'b0;
    // Reset to come back via recovery for next source
    recovery_req = 1'b1; recovery_sequence = 32'hA000_0001; repeat (8) @(posedge clk);
    recovery_req = 1'b0; repeat (2) @(posedge clk);
    bb_check("LSC009_RECOVERY1", activity_state == 3'b010, 1);
    security_alert = 1'b1; repeat (3) @(posedge clk); security_alert = 1'b0;
    bb_check("LSC009_SEC_ALERT_FATAL", fatal_latched == 1'b1, 1);
    recovery_req = 1'b1; recovery_sequence = 32'hA000_0002; repeat (8) @(posedge clk);
    recovery_req = 1'b0; repeat (2) @(posedge clk);
    dram_ras_fault = 1'b1; repeat (3) @(posedge clk); dram_ras_fault = 1'b0;
    bb_check("LSC009_DRAM_RAS_FATAL", fatal_latched == 1'b1, 1);
    recovery_req = 1'b1; recovery_sequence = 32'hA000_0003; repeat (8) @(posedge clk);
    recovery_req = 1'b0; repeat (2) @(posedge clk);
    first_fault_valid = 1'b1; repeat (3) @(posedge clk); first_fault_valid = 1'b0;
    bb_check("LSC009_FF_FATAL", fatal_latched == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // Summary
    $display("BB_TEST_BEGIN test_id=T-LSC-SUMMARY seed=0 candidate=VER-C-CTRL-1784633805");
    $display("BB_CHECK name=LSC_TOTAL status=%s count=%0d", (err_cnt==0)?"PASS":"FAIL", total_chk);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == 0) ? "PASS" : "FAIL", err_cnt, $realtime);

    $finish;
  end

endmodule
`default_nettype wire
