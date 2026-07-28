// tb_security_policy.sv  --  WP-CTRL directed testbench
// DUT: security_policy_agent (M04)
// Tests: T-SEC-001..T-SEC-006 (lifecycle gating, DFT enable, alert, audit)
// CRITICAL: T-SEC-003 proves LC_LOCKED blocks DFT (scan/test_mode) -- REV-F-001/002
// verif_candidate_id: VER-C-7B25057F1306  run_tag: run-1784175968  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

module tb_security_policy;

  localparam real CLK_PERIOD = 2.0;
  localparam int  WATCHDOG_CYCLES = 5000;

  logic clk, rst_n;
  int   watchdog_cnt;

  initial clk = 0;
  always #(CLK_PERIOD/2.0) clk = ~clk;

  // DUT ports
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

  // Reset helper: applies reset with given strap, releases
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

  initial begin : test_main
    int local_err;
    err_cnt = 0;
    total_chk = 0;

    // ==================================================================
    // T-SEC-001: LC_TEST lifecycle -- dft_enable=1, debug always ok
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-SEC-001 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    do_reset(2'b00); // LC_TEST strap
    bb_check("SEC001_LC_STATE_TEST",   lifecycle_state == 2'b00, 1);
    bb_check("SEC001_DFT_ENABLED",     dft_enable == 1'b1, 1);
    bb_check("SEC001_JTAG_GRANT",      jtag_bus_grant == 1'b1, 1);
    bb_check("SEC001_DEBUG_AUTH",      debug_auth_ok == 1'b1, 1);
    bb_check("SEC001_FW_DENY",         firewall_default_deny == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-SEC-002: LC_DEV -- dft_enable=0, jtag requires auth
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-SEC-002 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    do_reset(2'b01); // LC_DEV
    bb_check("SEC002_LC_STATE_DEV",    lifecycle_state == 2'b01, 1);
    bb_check("SEC002_DFT_DISABLED",    dft_enable == 1'b0, 1);
    // No auth: jtag_bus_grant must be 0
    bb_check("SEC002_JTAG_NO_AUTH",    jtag_bus_grant == 1'b0, 1);
    // Inject auth
    auth_result_inject = 1'b1;
    @(posedge clk); @(posedge clk);
    bb_check("SEC002_JTAG_WITH_AUTH",  jtag_bus_grant == 1'b1, 1);
    auth_result_inject = 1'b0;
    @(posedge clk); @(posedge clk);
    bb_check("SEC002_JTAG_AUTH_REVOKE",jtag_bus_grant == 1'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-SEC-003: LC_LOCKED blocks DFT (REV-F-001/002 regression check)
    //   CRITICAL: scan/test_mode access MUST be blocked; auth inject MUST NOT
    //   enable DFT even if asserted.
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-SEC-003 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    do_reset(2'b10); // LC_LOCKED
    bb_check("SEC003_LC_STATE_LOCKED",   lifecycle_state == 2'b10, 1);
    // DFT MUST be blocked in LOCKED state
    bb_check("SEC003_DFT_BLOCKED_LOCKED", dft_enable == 1'b0, 1);
    // JTAG MUST be blocked in LOCKED state
    bb_check("SEC003_JTAG_BLOCKED_LOCKED", jtag_bus_grant == 1'b0, 1);
    // SysDBG MUST be blocked in LOCKED state
    bb_check("SEC003_SYSDBG_BLOCKED_LOCKED", sysdbg_access_grant == 1'b0, 1);
    // Debug auth inject in LOCKED must NOT grant access
    auth_result_inject = 1'b1;
    @(posedge clk); @(posedge clk); @(posedge clk);
    bb_check("SEC003_NO_JTAG_INJECT_LOCKED",  jtag_bus_grant == 1'b0, 1);
    bb_check("SEC003_NO_DFT_INJECT_LOCKED",   dft_enable == 1'b0, 1);
    bb_check("SEC003_DEBUG_AUTH_LOCKED_ZERO", debug_auth_ok == 1'b0, 1);
    // Alert must fire when LOCKED + auth inject
    @(posedge clk);
    bb_check("SEC003_ALERT_FIRES_LOCKED",     alert_escalation == 1'b1, 1);
    auth_result_inject = 1'b0;
    @(posedge clk);
    // Aperture must be zero in LOCKED
    bb_check("SEC003_APERTURE_ZERO_LOCKED",   firewall_aperture_enable == 6'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-SEC-004: Manifest compat pass opens aperture (LC_TEST)
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-SEC-004 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    do_reset(2'b00); // LC_TEST
    // Before compat: aperture closed
    bb_check("SEC004_APERTURE_BEFORE",  firewall_aperture_enable == 6'b0, 1);
    manifest_version_match = 1'b1;
    manifest_build_match   = 1'b1;
    @(posedge clk); @(posedge clk);
    bb_check("SEC004_APERTURE_OPEN",    firewall_aperture_enable == 6'b111111, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-SEC-005: Audit log fires on rising-edge of auth_result_inject
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-SEC-005 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    do_reset(2'b01); // LC_DEV
    // pulse inject
    auth_result_inject = 1'b1;
    @(posedge clk);
    auth_result_inject = 1'b0;
    @(posedge clk);
    bb_check("SEC005_AUDIT_VALID",  audit_log_valid == 1'b1, 1);
    // audit_data carries attempt count = 1 (first attempt)
    bb_check("SEC005_AUDIT_COUNT",  audit_log_data[7:0] == 8'd0, 1); // prev count before increment
    @(posedge clk);
    bb_check("SEC005_AUDIT_PULSE",  audit_log_valid == 1'b0, 1); // single-cycle pulse
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ==================================================================
    // T-SEC-006: firewall_default_deny is always 1 (hardwired)
    // ==================================================================
    $display("BB_TEST_BEGIN test_id=T-SEC-006 seed=0 candidate=VER-C-7B25057F1306");
    local_err = err_cnt;
    do_reset(2'b00);
    bb_check("SEC006_FW_DENY_TEST",  firewall_default_deny == 1'b1, 1);
    do_reset(2'b01);
    bb_check("SEC006_FW_DENY_DEV",   firewall_default_deny == 1'b1, 1);
    do_reset(2'b10);
    bb_check("SEC006_FW_DENY_LOCKED",firewall_default_deny == 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL",
             err_cnt - local_err, $realtime);

    // ---- Final suite check ----
    if (err_cnt == 0)
      $display("BB_CHECK name=WP_CTRL_SEC_SUITE status=PASS count=%0d", total_chk);
    else
      $display("BB_CHECK name=WP_CTRL_SEC_SUITE status=FAIL count=%0d", total_chk);
    $finish;
  end

endmodule
`default_nettype wire
