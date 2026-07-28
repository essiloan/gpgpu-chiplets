// tb_security_policy.sv  --  WP-CTRL directed testbench
// DUT: security_policy_agent (M04)
// Tests: T-SEC-001..T-SEC-008 (lifecycle gating, DFT enable, alert, audit, 168b envelope)
// Marker protocol: BB_TEST_BEGIN/BB_CHECK/BB_TEST_END.
// verif_candidate_id: VER-C-CTRL-1784633805  run_tag: run-1784633805  package_id: WP-CTRL
//
// TB-BUG FIX NOTE (carried from run-1784211569 iter3):
//   audit_log_valid is a single-cycle pulse; check it BEFORE the next posedge
//   that clears it via the unconditional default assignment.
`default_nettype none
`timescale 1ns/1ps

module tb_security_policy;

  localparam real CLK_PERIOD = 2.0;
  localparam int  WATCHDOG_CYCLES = 5000;

  logic clk, rst_n;
  int   watchdog_cnt;

  initial clk = 0;
  always #(CLK_PERIOD/2.0) clk = ~clk;

  logic [1:0]   lifecycle_strap;
  logic         auth_result_inject;
  logic         manifest_version_match;
  logic         manifest_build_match;

  logic [1:0]   lifecycle_state;
  logic         debug_auth_ok;
  logic         jtag_bus_grant;
  logic         sysdbg_access_grant;
  logic         firewall_default_deny;
  logic [5:0]   firewall_aperture_enable;
  logic         dft_enable;
  logic         alert_escalation;
  logic         audit_log_valid;
  logic [31:0]  audit_log_data;
  logic [167:0] first_fault_evt_payload_o;

  security_policy_agent u_dut (
    .clk_sys                  (clk),
    .rst_sys_n                (rst_n),
    .lifecycle_strap          (lifecycle_strap),
    .auth_result_inject       (auth_result_inject),
    .manifest_version_match   (manifest_version_match),
    .manifest_build_match     (manifest_build_match),
    .lifecycle_state          (lifecycle_state),
    .debug_auth_ok            (debug_auth_ok),
    .jtag_bus_grant           (jtag_bus_grant),
    .sysdbg_access_grant      (sysdbg_access_grant),
    .firewall_default_deny    (firewall_default_deny),
    .firewall_aperture_enable (firewall_aperture_enable),
    .dft_enable               (dft_enable),
    .alert_escalation         (alert_escalation),
    .audit_log_valid          (audit_log_valid),
    .audit_log_data           (audit_log_data),
    .first_fault_evt_payload_o(first_fault_evt_payload_o)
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

  task automatic do_reset(input logic [1:0] strap);
    lifecycle_strap       = strap;
    auth_result_inject    = 1'b0;
    manifest_version_match = 1'b0;
    manifest_build_match  = 1'b0;
    rst_n = 1'b0;
    repeat (4) @(posedge clk);
    rst_n = 1'b1;
    repeat (3) @(posedge clk); // allow strap to latch
  endtask

  always_ff @(posedge clk) begin
    if (!rst_n) watchdog_cnt <= 0;
    else begin
      watchdog_cnt <= watchdog_cnt + 1;
      if (watchdog_cnt >= WATCHDOG_CYCLES) begin
        $display("BB_CHECK name=SEC_WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  // 168-bit envelope field anchors (C12-equivalent for SEC): the static layout
  // is checked exactly so any field-width drift is caught.
  // [167:152]=epoch16 [151:120]=seq32 [119:112]=code8 [111:104]=reqid8
  // [103:40]=addr64 [39:8]=syndrome32 [7:0]=reset_cause8
  localparam logic [15:0] EXP_EPOCH_M04   = 16'd0;
  localparam logic [31:0] EXP_SEQ_M04     = 32'hDEAD0004;
  localparam logic [7:0]  EXP_CODE_M04    = 8'hAA;
  localparam logic [7:0]  EXP_REQID_M04   = 8'h04;
  localparam logic [63:0] EXP_ADDR_M04    = 64'd0;
  localparam logic [31:0] EXP_SYNDROME_M04= 32'hCAFE0400;
  localparam logic [7:0]  EXP_RCAUSE_M04  = 8'h00;

  int local_err;

  initial begin : test_main
    err_cnt = 0; total_chk = 0;

    // ---------------- T-SEC-001: LC_TEST ----------------
    $display("BB_TEST_BEGIN test_id=T-SEC-001 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset(2'b00);
    bb_check("SEC001_LC_STATE_TEST",   lifecycle_state == 2'b00, 1);
    bb_check("SEC001_DFT_ENABLED",     dft_enable == 1'b1, 1);
    bb_check("SEC001_JTAG_GRANT",      jtag_bus_grant == 1'b1, 1);
    bb_check("SEC001_DEBUG_AUTH",      debug_auth_ok == 1'b1, 1);
    bb_check("SEC001_FW_DENY",         firewall_default_deny == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-SEC-002: LC_DEV ----------------
    $display("BB_TEST_BEGIN test_id=T-SEC-002 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset(2'b01);
    bb_check("SEC002_LC_STATE_DEV",    lifecycle_state == 2'b01, 1);
    bb_check("SEC002_DFT_DISABLED",    dft_enable == 1'b0, 1);
    bb_check("SEC002_JTAG_NO_AUTH",    jtag_bus_grant == 1'b0, 1);
    auth_result_inject = 1'b1;
    @(posedge clk); @(posedge clk);
    bb_check("SEC002_JTAG_WITH_AUTH",  jtag_bus_grant == 1'b1, 1);
    auth_result_inject = 1'b0;
    @(posedge clk); @(posedge clk);
    bb_check("SEC002_JTAG_AUTH_REVOKE",jtag_bus_grant == 1'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-SEC-003: LC_LOCKED blocks DFT (REV-F regression) ----------------
    $display("BB_TEST_BEGIN test_id=T-SEC-003 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset(2'b10);
    bb_check("SEC003_LC_STATE_LOCKED",   lifecycle_state == 2'b10, 1);
    bb_check("SEC003_DFT_BLOCKED_LOCKED", dft_enable == 1'b0, 1);
    bb_check("SEC003_JTAG_BLOCKED_LOCKED", jtag_bus_grant == 1'b0, 1);
    bb_check("SEC003_SYSDBG_BLOCKED_LOCKED", sysdbg_access_grant == 1'b0, 1);
    auth_result_inject = 1'b1;
    @(posedge clk); @(posedge clk); @(posedge clk);
    bb_check("SEC003_NO_JTAG_INJECT_LOCKED",  jtag_bus_grant == 1'b0, 1);
    bb_check("SEC003_NO_DFT_INJECT_LOCKED",   dft_enable == 1'b0, 1);
    bb_check("SEC003_DEBUG_AUTH_LOCKED_ZERO", debug_auth_ok == 1'b0, 1);
    @(posedge clk);
    bb_check("SEC003_ALERT_FIRES_LOCKED",     alert_escalation == 1'b1, 1);
    auth_result_inject = 1'b0;
    @(posedge clk);
    bb_check("SEC003_APERTURE_ZERO_LOCKED",   firewall_aperture_enable == 6'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-SEC-004: aperture opens on manifest compat (LC_TEST) ----------------
    $display("BB_TEST_BEGIN test_id=T-SEC-004 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset(2'b00);
    bb_check("SEC004_APERTURE_BEFORE",  firewall_aperture_enable == 6'b0, 1);
    manifest_version_match = 1'b1;
    manifest_build_match   = 1'b1;
    @(posedge clk); @(posedge clk);
    bb_check("SEC004_APERTURE_OPEN",    firewall_aperture_enable == 6'b111111, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-SEC-005: audit_log_valid single-cycle pulse ----------------
    $display("BB_TEST_BEGIN test_id=T-SEC-005 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset(2'b01);
    auth_result_inject = 1'b1;
    @(posedge clk);               // CLK-N: RTL detects rise
    auth_result_inject = 1'b0;
    bb_check("SEC005_AUDIT_VALID",  audit_log_valid == 1'b1, 1);
    bb_check("SEC005_AUDIT_COUNT",  audit_log_data[7:0] == 8'd0, 1);
    @(posedge clk);               // CLK-N+1: default resets
    bb_check("SEC005_AUDIT_PULSE",  audit_log_valid == 1'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-SEC-006: firewall_default_deny hardwired always 1 ----------------
    $display("BB_TEST_BEGIN test_id=T-SEC-006 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset(2'b00); bb_check("SEC006_FW_DENY_TEST",  firewall_default_deny == 1'b1, 1);
    do_reset(2'b01); bb_check("SEC006_FW_DENY_DEV",   firewall_default_deny == 1'b1, 1);
    do_reset(2'b10); bb_check("SEC006_FW_DENY_LOCKED",firewall_default_deny == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-SEC-007: audit saturating-attempt counter never rolls below 0xFF ----------------
    $display("BB_TEST_BEGIN test_id=T-SEC-007 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset(2'b01);
    // Fire inject 260 times; counter must saturate at 0xFF and not wrap.
    for (int i = 0; i < 260; i++) begin
      auth_result_inject = 1'b1; @(posedge clk);
      auth_result_inject = 1'b0; @(posedge clk);
    end
    // Now fire once more and inspect audit_data. The RTL saturates
    // debug_unlock_attempt_count at 8'hFF (security_policy_agent.sv:81, no wrap)
    // and audit_data_r latches the pre-increment count, so after >=256 fires
    // the audited attempt value is a stable 8'hFF. (Prior expectation 8'hFE was
    // an off-by-one that contradicted this test's own "saturate at 0xFF" intent.)
    auth_result_inject = 1'b1; @(posedge clk); auth_result_inject = 1'b0;
    bb_check("SEC007_ATTEMPT_SATURATED", audit_log_data[7:0] == 8'hFF, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---------------- T-SEC-008: 168-bit first_fault envelope field anchors ----------------
    // REQID must equal 0x04 (M04 producer id) so M01 aggregator's per-producer
    // epoch table can route the event correctly. This guards against field-width
    // drift if anyone reorders the 168-bit concatenation (gpgpu semantic gate
    // C12/C14 enforces the same widths at the architecture layer).
    $display("BB_TEST_BEGIN test_id=T-SEC-008 seed=0 candidate=VER-C-CTRL-1784633805");
    local_err = err_cnt;
    do_reset(2'b00);
    bb_check("SEC008_FF_EPOCH",    first_fault_evt_payload_o[167:152] == EXP_EPOCH_M04, 1);
    bb_check("SEC008_FF_SEQ",      first_fault_evt_payload_o[151:120] == EXP_SEQ_M04, 1);
    bb_check("SEC008_FF_CODE",     first_fault_evt_payload_o[119:112] == EXP_CODE_M04, 1);
    bb_check("SEC008_FF_REQID",    first_fault_evt_payload_o[111:104] == EXP_REQID_M04, 1);
    bb_check("SEC008_FF_ADDR",     first_fault_evt_payload_o[103:40]  == EXP_ADDR_M04, 1);
    bb_check("SEC008_FF_SYNDROME", first_fault_evt_payload_o[39:8]    == EXP_SYNDROME_M04, 1);
    bb_check("SEC008_FF_RCAUSE",   first_fault_evt_payload_o[7:0]     == EXP_RCAUSE_M04, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // Summary
    $display("BB_TEST_BEGIN test_id=T-SEC-SUMMARY seed=0 candidate=VER-C-CTRL-1784633805");
    $display("BB_CHECK name=SEC_TOTAL status=%s count=%0d", (err_cnt==0)?"PASS":"FAIL", total_chk);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == 0) ? "PASS" : "FAIL", err_cnt, $realtime);

    $finish;
  end

endmodule
`default_nettype wire
