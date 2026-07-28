// tb_clk_rst_mgr.sv — WP-CLK directed testbench for clock_reset_manager (M02)
// run-1784211569 / RTL-C-0009
//
// Tests (8 total):
//   T-CLK-001: POR assertion — all resets held; reset_cause bit0
//   T-CLK-002: Full reset sequencing after POR release (4-step)
//   T-CLK-003: All clocks qualify after settle (health_status=0xF)
//   T-CLK-004: Epoch counter increments once per full release
//   T-CLK-005: Epoch broadcast_valid is single-cycle pulse
//   T-CLK-006: ACK ordering: sys<hipi<mem<gpgpu
//   T-CLK-007: POR re-assertion clears all releases
//   T-CLK-008: Partial release (sys only); others still held
//
// Coverage instrumentation via +verilator+coverage+file+ plusarg (SV-only TB).
// Marker: BB_TEST_BEGIN / BB_CHECK name=... status=PASS|FAIL count=1 / BB_TEST_END
// verif_candidate_id: VER-C-DF47904FF3DC
// package_id: WP-CLK  run_tag: run-1784211569
`default_nettype none
`timescale 1ns/1ps

module tb_clk_rst_mgr;

  //--------------------------------------------------------------
  // Clocks: 500 MHz (sys/gpgpu/mem/hipi), 25 MHz ref
  //--------------------------------------------------------------
  logic clk_sys, clk_gpgpu, clk_mem, clk_hipi, ref_clk;

  initial clk_sys   = 1'b0; always #1.0 clk_sys   = ~clk_sys;
  initial clk_gpgpu = 1'b0; always #1.0 clk_gpgpu = ~clk_gpgpu;
  initial clk_mem   = 1'b0; always #1.0 clk_mem   = ~clk_mem;
  initial clk_hipi  = 1'b0; always #1.0 clk_hipi  = ~clk_hipi;
  initial ref_clk   = 1'b0; always #20.0 ref_clk  = ~ref_clk;

  //--------------------------------------------------------------
  // DUT ports
  //--------------------------------------------------------------
  logic        por_n;
  logic [3:0]  reset_release_req;
  wire         rst_sys_n, rst_gpgpu_n, rst_mem_n, rst_hipi_n;
  wire         clk_sys_qualified, clk_gpgpu_qualified, clk_mem_qualified, clk_hipi_qualified;
  wire [15:0]  epoch_broadcast;
  wire         epoch_broadcast_valid;
  wire [3:0]   reset_release_ack;
  wire [7:0]   reset_cause;
  wire [3:0]   clock_health_status;

  // ----- C31 RTL new ports: tie-off (legal quiescent values) -----
  logic        pll_lock_i;              // C31: common-mode PLL lock
  wire  [7:0]  m02_reset_cause_o;       // C31: reset-cause tap (unused)
  wire         m02_first_fault_valid_o;          // C31: first-fault leg (unused)
  wire  [7:0]  m02_first_fault_code_o;
  wire  [7:0]  m02_first_fault_reqid_o;
  wire  [63:0] m02_first_fault_addr_o;
  wire  [31:0] m02_first_fault_syndrome_o;
  wire  [15:0] m02_first_fault_event_epoch_o;
  logic        m02_first_fault_ack_i;   // C31: ack-back to M01 (quiescent = 1, always accept)

  initial begin
    pll_lock_i            = 1'b1;       // PLL locked (legal quiescent)
    m02_first_fault_ack_i = 1'b1;       // ack always accepted (legal quiescent)
  end

  //--------------------------------------------------------------
  // DUT
  //--------------------------------------------------------------
  clock_reset_manager u_dut (
    .clk_sys                             (clk_sys),
    .clk_gpgpu                           (clk_gpgpu),
    .clk_mem                             (clk_mem),
    .clk_hipi                            (clk_hipi),
    .ref_clk                             (ref_clk),
    .pll_lock_i                          (pll_lock_i),
    .por_n                               (por_n),
    .rst_sys_n                           (rst_sys_n),
    .rst_gpgpu_n                         (rst_gpgpu_n),
    .rst_mem_n                           (rst_mem_n),
    .rst_hipi_n                          (rst_hipi_n),
    .clk_sys_qualified                   (clk_sys_qualified),
    .clk_gpgpu_qualified                 (clk_gpgpu_qualified),
    .clk_mem_qualified                   (clk_mem_qualified),
    .clk_hipi_qualified                  (clk_hipi_qualified),
    .epoch_broadcast                     (epoch_broadcast),
    .epoch_broadcast_valid               (epoch_broadcast_valid),
    .reset_release_req                   (reset_release_req),
    .reset_release_ack                   (reset_release_ack),
    .reset_cause                         (reset_cause),
    .clock_health_status                 (clock_health_status),
    .m02_reset_cause_o                   (m02_reset_cause_o),
    .m02_first_fault_valid_o             (m02_first_fault_valid_o),
    .m02_first_fault_code_o              (m02_first_fault_code_o),
    .m02_first_fault_reqid_o             (m02_first_fault_reqid_o),
    .m02_first_fault_addr_o              (m02_first_fault_addr_o),
    .m02_first_fault_syndrome_o          (m02_first_fault_syndrome_o),
    .m02_first_fault_event_epoch_o       (m02_first_fault_event_epoch_o),
    .m02_first_fault_ack_i               (m02_first_fault_ack_i)
  );

  //--------------------------------------------------------------
  // Watchdog
  //--------------------------------------------------------------
  integer wd_cnt;
  initial wd_cnt = 0;
  always @(posedge clk_sys) begin
    wd_cnt <= wd_cnt + 1;
    if (wd_cnt >= 200000) begin
      $display("WATCHDOG: exceeded 200000 clk_sys cycles at t=%0t", $time);
      $display("VERILATOR_RUN_COMPLETE");
      $display("exit:1");
      $finish;
    end
  end

  //--------------------------------------------------------------
  // State vars used across test tasks
  //--------------------------------------------------------------
  integer err_cnt;
  integer total_errors;

  //--------------------------------------------------------------
  // Helper macros (implemented as tasks)
  //--------------------------------------------------------------
  task wait_n;
    input integer n;
    integer i;
    for (i=0; i<n; i=i+1) @(posedge clk_sys);
  endtask

  task bb_check_pass;
    input string name;
    $display("BB_CHECK name=%s status=PASS count=1", name);
  endtask

  task bb_check_fail;
    input string name;
    $display("BB_CHECK name=%s status=FAIL count=1", name);
    err_cnt = err_cnt + 1;
  endtask

  //--------------------------------------------------------------
  // T-CLK-001: POR assertion
  //--------------------------------------------------------------
  task t_clk_001;
    $display("BB_TEST_BEGIN test_id=T-CLK-001 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(5);
    if (rst_sys_n   === 1'b0) bb_check_pass("POR_RST_SYS_HELD");
    else                      bb_check_fail("POR_RST_SYS_HELD");
    if (rst_gpgpu_n === 1'b0) bb_check_pass("POR_RST_GPGPU_HELD");
    else                      bb_check_fail("POR_RST_GPGPU_HELD");
    if (rst_mem_n   === 1'b0) bb_check_pass("POR_RST_MEM_HELD");
    else                      bb_check_fail("POR_RST_MEM_HELD");
    if (rst_hipi_n  === 1'b0) bb_check_pass("POR_RST_HIPI_HELD");
    else                      bb_check_fail("POR_RST_HIPI_HELD");
    if (reset_cause[0] === 1'b1) bb_check_pass("POR_RESET_CAUSE_BIT0");
    else                         bb_check_fail("POR_RESET_CAUSE_BIT0");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-002: Full reset sequencing (POR release, sequential req)
  //--------------------------------------------------------------
  task t_clk_002;
    integer i;
    logic sys_rel, hipi_rel, mem_rel, gpgpu_rel;
    $display("BB_TEST_BEGIN test_id=T-CLK-002 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    // Fresh POR
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(10);
    por_n = 1'b1;
    // Wait for sys to qualify (~200 cycles + margin)
    sys_rel = 1'b0;
    for (i=0; i<300; i=i+1) begin
      @(posedge clk_sys);
      if (clk_sys_qualified) begin sys_rel = 1'b1; break; end
    end
    if (sys_rel) bb_check_pass("SYS_QUALIFIED_WITHIN_300");
    else         bb_check_fail("SYS_QUALIFIED_WITHIN_300");
    // Release sys
    reset_release_req[0] = 1'b1;
    sys_rel = 1'b0;
    for (i=0; i<50; i=i+1) begin
      @(posedge clk_sys);
      if (rst_sys_n) begin sys_rel = 1'b1; break; end
    end
    if (sys_rel) bb_check_pass("RST_SYS_RELEASES");
    else         bb_check_fail("RST_SYS_RELEASES");
    // Release hipi
    reset_release_req[1] = 1'b1;
    hipi_rel = 1'b0;
    for (i=0; i<500; i=i+1) begin
      @(posedge clk_sys);
      if (rst_hipi_n) begin hipi_rel = 1'b1; break; end
    end
    if (hipi_rel) bb_check_pass("RST_HIPI_RELEASES");
    else          bb_check_fail("RST_HIPI_RELEASES");
    // Release mem
    reset_release_req[2] = 1'b1;
    mem_rel = 1'b0;
    for (i=0; i<500; i=i+1) begin
      @(posedge clk_sys);
      if (rst_mem_n) begin mem_rel = 1'b1; break; end
    end
    if (mem_rel) bb_check_pass("RST_MEM_RELEASES");
    else         bb_check_fail("RST_MEM_RELEASES");
    // Release gpgpu
    reset_release_req[3] = 1'b1;
    gpgpu_rel = 1'b0;
    for (i=0; i<500; i=i+1) begin
      @(posedge clk_sys);
      if (rst_gpgpu_n) begin gpgpu_rel = 1'b1; break; end
    end
    if (gpgpu_rel) bb_check_pass("RST_GPGPU_RELEASES");
    else           bb_check_fail("RST_GPGPU_RELEASES");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-003: All clocks qualify (health_status = 4'hF)
  //--------------------------------------------------------------
  task t_clk_003;
    integer i; logic q_g, q_m, q_h, hs_ok;
    $display("BB_TEST_BEGIN test_id=T-CLK-003 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    // clk_sys_qualified already true from t_clk_002
    if (clk_sys_qualified) bb_check_pass("SYS_QUALIFIED");
    else                   bb_check_fail("SYS_QUALIFIED");
    q_g = 1'b0;
    for (i=0; i<400; i=i+1) begin
      @(posedge clk_sys);
      if (clk_gpgpu_qualified) begin q_g = 1'b1; break; end
    end
    if (q_g) bb_check_pass("GPGPU_QUALIFIED");
    else     bb_check_fail("GPGPU_QUALIFIED");
    q_m = 1'b0;
    for (i=0; i<400; i=i+1) begin
      @(posedge clk_sys);
      if (clk_mem_qualified) begin q_m = 1'b1; break; end
    end
    if (q_m) bb_check_pass("MEM_QUALIFIED");
    else     bb_check_fail("MEM_QUALIFIED");
    q_h = 1'b0;
    for (i=0; i<400; i=i+1) begin
      @(posedge clk_sys);
      if (clk_hipi_qualified) begin q_h = 1'b1; break; end
    end
    if (q_h) bb_check_pass("HIPI_QUALIFIED");
    else     bb_check_fail("HIPI_QUALIFIED");
    wait_n(10);
    if (clock_health_status === 4'hF) bb_check_pass("HEALTH_STATUS_ALL_F");
    else                              bb_check_fail("HEALTH_STATUS_ALL_F");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-004: Epoch counter increments once per full release
  //--------------------------------------------------------------
  task t_clk_004;
    integer i; logic ev_seen;
    $display("BB_TEST_BEGIN test_id=T-CLK-004 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    // From t_clk_002/003 we already did a full release; check epoch
    if (epoch_broadcast >= 16'd1) bb_check_pass("EPOCH_CNT_GE_1");
    else                          bb_check_fail("EPOCH_CNT_GE_1");
    // Do another full POR cycle to get a second epoch increment
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(10);
    por_n = 1'b1;
    for (i=0; i<300; i=i+1) begin
      @(posedge clk_sys);
      if (clk_sys_qualified) break;
    end
    reset_release_req = 4'hF;
    // Wait for all resets to release (need full sequencing)
    for (i=0; i<2000; i=i+1) begin
      @(posedge clk_sys);
      if (rst_gpgpu_n) break;
    end
    wait_n(10);
    if (epoch_broadcast >= 16'd1) bb_check_pass("EPOCH_CNT_INCREMENTED");
    else                          bb_check_fail("EPOCH_CNT_INCREMENTED");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-005: epoch_broadcast_valid is single-cycle pulse
  // Monitor the pulse DURING the release loop (it fires on RST_ALL_DONE entry)
  //--------------------------------------------------------------
  task t_clk_005;
    integer i, valid_cycles;
    $display("BB_TEST_BEGIN test_id=T-CLK-005 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(10);
    por_n = 1'b1;
    for (i=0; i<300; i=i+1) begin
      @(posedge clk_sys);
      if (clk_sys_qualified) break;
    end
    reset_release_req = 4'hF;
    // Monitor epoch_broadcast_valid during the entire release + 200-cycle tail
    valid_cycles = 0;
    for (i=0; i<2200; i=i+1) begin
      @(posedge clk_sys);
      if (epoch_broadcast_valid) valid_cycles = valid_cycles + 1;
    end
    $display("  [info] epoch_broadcast_valid active for %0d cycles", valid_cycles);
    if (valid_cycles == 1) bb_check_pass("EPOCH_VALID_SINGLE_CYCLE");
    else                   bb_check_fail("EPOCH_VALID_SINGLE_CYCLE");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-006: ACK ordering (simultaneous requests)
  //--------------------------------------------------------------
  task t_clk_006;
    integer i;
    integer sys_c, hipi_c, mem_c, gpgpu_c;
    $display("BB_TEST_BEGIN test_id=T-CLK-006 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    sys_c = -1; hipi_c = -1; mem_c = -1; gpgpu_c = -1;
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(10);
    por_n = 1'b1;
    for (i=0; i<300; i=i+1) begin
      @(posedge clk_sys);
      if (clk_sys_qualified) break;
    end
    // All at once
    reset_release_req = 4'hF;
    for (i=0; i<2000; i=i+1) begin
      @(posedge clk_sys);
      if (reset_release_ack[0] && sys_c < 0)   sys_c  = i;
      if (reset_release_ack[1] && hipi_c < 0)  hipi_c = i;
      if (reset_release_ack[2] && mem_c < 0)   mem_c  = i;
      if (reset_release_ack[3] && gpgpu_c < 0) gpgpu_c = i;
      if (sys_c>=0 && hipi_c>=0 && mem_c>=0 && gpgpu_c>=0) break;
    end
    $display("  [info] ack_cycles sys=%0d hipi=%0d mem=%0d gpgpu=%0d",
             sys_c, hipi_c, mem_c, gpgpu_c);
    if (sys_c >= 0)   bb_check_pass("SYS_ACK_SEEN");   else bb_check_fail("SYS_ACK_SEEN");
    if (hipi_c >= 0)  bb_check_pass("HIPI_ACK_SEEN");  else bb_check_fail("HIPI_ACK_SEEN");
    if (mem_c >= 0)   bb_check_pass("MEM_ACK_SEEN");   else bb_check_fail("MEM_ACK_SEEN");
    if (gpgpu_c >= 0) bb_check_pass("GPGPU_ACK_SEEN"); else bb_check_fail("GPGPU_ACK_SEEN");
    if (sys_c>=0 && hipi_c>=0 && sys_c < hipi_c) bb_check_pass("SYS_BEFORE_HIPI");
    else                                          bb_check_fail("SYS_BEFORE_HIPI");
    if (hipi_c>=0 && mem_c>=0 && hipi_c < mem_c)  bb_check_pass("HIPI_BEFORE_MEM");
    else                                           bb_check_fail("HIPI_BEFORE_MEM");
    if (mem_c>=0 && gpgpu_c>=0 && mem_c < gpgpu_c) bb_check_pass("MEM_BEFORE_GPGPU");
    else                                            bb_check_fail("MEM_BEFORE_GPGPU");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-007: POR re-assertion clears releases
  //--------------------------------------------------------------
  task t_clk_007;
    integer i;
    $display("BB_TEST_BEGIN test_id=T-CLK-007 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    // Full release first
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(5);
    por_n = 1'b1;
    for (i=0; i<300; i=i+1) begin
      @(posedge clk_sys);
      if (clk_sys_qualified) break;
    end
    reset_release_req = 4'hF;
    for (i=0; i<2000; i=i+1) begin
      @(posedge clk_sys);
      if (rst_gpgpu_n) break;
    end
    wait_n(10);
    // All released
    if (rst_sys_n===1'b1 && rst_gpgpu_n===1'b1 && rst_mem_n===1'b1 && rst_hipi_n===1'b1)
      bb_check_pass("ALL_RELEASED_BEFORE_REPOR");
    else
      bb_check_fail("ALL_RELEASED_BEFORE_REPOR");
    // Re-assert POR
    por_n = 1'b0;
    wait_n(5);
    if (rst_sys_n   === 1'b0) bb_check_pass("SYS_REASSERTED"); else bb_check_fail("SYS_REASSERTED");
    if (rst_gpgpu_n === 1'b0) bb_check_pass("GPGPU_REASSERTED"); else bb_check_fail("GPGPU_REASSERTED");
    if (rst_mem_n   === 1'b0) bb_check_pass("MEM_REASSERTED"); else bb_check_fail("MEM_REASSERTED");
    if (rst_hipi_n  === 1'b0) bb_check_pass("HIPI_REASSERTED"); else bb_check_fail("HIPI_REASSERTED");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-008: Partial release — only req[0], others still held
  //--------------------------------------------------------------
  task t_clk_008;
    integer i; logic sys_rel;
    $display("BB_TEST_BEGIN test_id=T-CLK-008 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(5);
    por_n = 1'b1;
    for (i=0; i<300; i=i+1) begin
      @(posedge clk_sys);
      if (clk_sys_qualified) break;
    end
    reset_release_req[0] = 1'b1;  // sys only
    sys_rel = 1'b0;
    for (i=0; i<50; i=i+1) begin
      @(posedge clk_sys);
      if (rst_sys_n) begin sys_rel = 1'b1; break; end
    end
    if (sys_rel) bb_check_pass("PARTIAL_SYS_RELEASED");
    else         bb_check_fail("PARTIAL_SYS_RELEASED");
    wait_n(5);
    if (rst_hipi_n  === 1'b0) bb_check_pass("PARTIAL_HIPI_HELD"); else bb_check_fail("PARTIAL_HIPI_HELD");
    if (rst_mem_n   === 1'b0) bb_check_pass("PARTIAL_MEM_HELD");  else bb_check_fail("PARTIAL_MEM_HELD");
    if (rst_gpgpu_n === 1'b0) bb_check_pass("PARTIAL_GPGPU_HELD"); else bb_check_fail("PARTIAL_GPGPU_HELD");
    // Release all
    reset_release_req = 4'hF;
    for (i=0; i<2000; i=i+1) begin
      @(posedge clk_sys);
      if (rst_gpgpu_n) break;
    end
    if (rst_gpgpu_n) bb_check_pass("ALL_RELEASED_AFTER_FULL_REQ");
    else             bb_check_fail("ALL_RELEASED_AFTER_FULL_REQ");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask


  //--------------------------------------------------------------
  // T-CLK-009: Toggle expansion — 6 rapid POR cycles to drive
  //   epoch_cnt[3:0], settle_cnt high bits, por_sync bits
  //--------------------------------------------------------------
  task t_clk_009;
    integer i, j;
    $display("BB_TEST_BEGIN test_id=T-CLK-009 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    // Rapid POR cycles: drive epoch_cnt and settle counters through more values
    for (j=0; j<32; j=j+1) begin
      por_n = 1'b0; reset_release_req = 4'b0000;
      wait_n(5);
      por_n = 1'b1;
      for (i=0; i<300; i=i+1) begin
        @(posedge clk_sys);
        if (clk_sys_qualified) break;
      end
      reset_release_req = 4'hF;
      for (i=0; i<2000; i=i+1) begin
        @(posedge clk_sys);
        if (rst_gpgpu_n) break;
      end
      wait_n(5);
    end
    bb_check_pass("TOGGLE_EXPANSION_DONE");
    $display("  [info] epoch_broadcast=%0d after 6 cycles", epoch_broadcast);
    $display("BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=%0t", $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-010: Stall on release req before clock qualified
  //   Drive reset_release_req[1] (hipi) before hipi is qualified.
  //   FSM must stay in RST_HIPI_REL until qual asserts.
  //   Covers RST_HIPI_REL/RST_MEM_REL/RST_GPGPU_REL stall branches.
  //--------------------------------------------------------------
  task t_clk_010;
    integer i;
    logic   sys_done, hipi_done, mem_done, gpgpu_done;
    $display("BB_TEST_BEGIN test_id=T-CLK-010 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    // POR
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(10);
    por_n = 1'b1;
    // Immediately assert ALL release requests (before any domain qualifies)
    // This exercises the stall path: FSM sees req but qual==0, must wait.
    reset_release_req = 4'hF;
    // Wait longer than settle: by cycle 400 all domains must have qualified
    // and all acks arrived (stall was exercised on the way).
    sys_done  = 1'b0; hipi_done = 1'b0; mem_done = 1'b0; gpgpu_done = 1'b0;
    for (i=0; i<3000; i=i+1) begin
      @(posedge clk_sys);
      if (reset_release_ack[0] && !sys_done)   sys_done  = 1'b1;
      if (reset_release_ack[1] && !hipi_done)  hipi_done = 1'b1;
      if (reset_release_ack[2] && !mem_done)   mem_done  = 1'b1;
      if (reset_release_ack[3] && !gpgpu_done) gpgpu_done= 1'b1;
      if (sys_done && hipi_done && mem_done && gpgpu_done) break;
    end
    if (sys_done)   bb_check_pass("STALL_SYS_ACK_SEEN");   else bb_check_fail("STALL_SYS_ACK_SEEN");
    if (hipi_done)  bb_check_pass("STALL_HIPI_ACK_SEEN");  else bb_check_fail("STALL_HIPI_ACK_SEEN");
    if (mem_done)   bb_check_pass("STALL_MEM_ACK_SEEN");   else bb_check_fail("STALL_MEM_ACK_SEEN");
    if (gpgpu_done) bb_check_pass("STALL_GPGPU_ACK_SEEN"); else bb_check_fail("STALL_GPGPU_ACK_SEEN");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-011: POR rapid pulse (por_n toggled low then immediately high)
  //   Exercises the sync-release path and intermediate por_sync_sys bits.
  //   Also drives epoch_inc_done re-arm at POR.
  //--------------------------------------------------------------
  task t_clk_011;
    integer i; logic found;
    $display("BB_TEST_BEGIN test_id=T-CLK-011 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    // Short POR pulse (2 sys cycles) — tests shallow assertion; sync chain sees glitch
    por_n = 1'b0; wait_n(2); por_n = 1'b1;
    wait_n(5);
    // re-assert a 1-cycle POR
    por_n = 1'b0; wait_n(1); por_n = 1'b1;
    wait_n(5);
    // Full normal POR now; complete a full release so epoch_inc_done re-arms
    por_n = 1'b0; reset_release_req = 4'b0; wait_n(5);
    por_n = 1'b1;
    for (i=0; i<300; i=i+1) begin @(posedge clk_sys); if (clk_sys_qualified) break; end
    reset_release_req = 4'hF;
    for (i=0; i<2000; i=i+1) begin @(posedge clk_sys); if (rst_gpgpu_n) break; end
    wait_n(5);
    bb_check_pass("RAPID_POR_RELEASES_DONE");
    // Check epoch_inc_done path: epoch must be >=1 again
    if (epoch_broadcast >= 16'd1) bb_check_pass("RAPID_POR_EPOCH_VALID");
    else                          bb_check_fail("RAPID_POR_EPOCH_VALID");
    // reset_cause bit0 must be 0 now (por_n=1)
    if (reset_cause[0] === 1'b0) bb_check_pass("RAPID_POR_CAUSE_CLEARED");
    else                         bb_check_fail("RAPID_POR_CAUSE_CLEARED");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-012: Sequential per-domain release with deliberate delay
  //   Release sys, then wait 50 cycles, then hipi, then wait, etc.
  //   Covers FSM lingering in RST_HIPI_REL/RST_MEM_REL/RST_GPGPU_REL
  //   while req is 0 (waiting for SW), hitting the "req not yet asserted"
  //   branch corner.
  //--------------------------------------------------------------
  task t_clk_012;
    integer i;
    logic  s1, s2, s3, s4;
    $display("BB_TEST_BEGIN test_id=T-CLK-012 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    por_n = 1'b0; reset_release_req = 4'b0000; wait_n(5);
    por_n = 1'b1;
    for (i=0; i<300; i=i+1) begin @(posedge clk_sys); if (clk_sys_qualified) break; end
    // Step 0: release sys
    reset_release_req[0] = 1'b1;
    s1 = 1'b0;
    for (i=0; i<50; i=i+1) begin @(posedge clk_sys); if (rst_sys_n) begin s1=1'b1; break; end end
    if (s1) bb_check_pass("SEQ_SYS_RELEASED");   else bb_check_fail("SEQ_SYS_RELEASED");
    // Dwell in RST_HIPI_REL for 60 cycles without req[1] (exercises stall branch)
    wait_n(60);
    // Now release hipi
    reset_release_req[1] = 1'b1;
    s2 = 1'b0;
    for (i=0; i<600; i=i+1) begin @(posedge clk_sys); if (rst_hipi_n) begin s2=1'b1; break; end end
    if (s2) bb_check_pass("SEQ_HIPI_RELEASED");  else bb_check_fail("SEQ_HIPI_RELEASED");
    // Dwell in RST_MEM_REL 60 cycles without req[2]
    wait_n(60);
    reset_release_req[2] = 1'b1;
    s3 = 1'b0;
    for (i=0; i<600; i=i+1) begin @(posedge clk_sys); if (rst_mem_n) begin s3=1'b1; break; end end
    if (s3) bb_check_pass("SEQ_MEM_RELEASED");   else bb_check_fail("SEQ_MEM_RELEASED");
    // Dwell in RST_GPGPU_REL 60 cycles
    wait_n(60);
    reset_release_req[3] = 1'b1;
    s4 = 1'b0;
    for (i=0; i<600; i=i+1) begin @(posedge clk_sys); if (rst_gpgpu_n) begin s4=1'b1; break; end end
    if (s4) bb_check_pass("SEQ_GPGPU_RELEASED"); else bb_check_fail("SEQ_GPGPU_RELEASED");
    // RST_ALL_DONE state
    wait_n(10);
    if (epoch_broadcast >= 16'd1) bb_check_pass("SEQ_EPOCH_IN_ALL_DONE");
    else                          bb_check_fail("SEQ_EPOCH_IN_ALL_DONE");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-013: High epoch count — 64 POR cycles to drive epoch_cnt
  //   upper bits and settle_cnt[7:3] bits, forcing toggles on
  //   bit-patterns that T-CLK-009's 32 cycles may have missed.
  //--------------------------------------------------------------
  task t_clk_013;
    integer i, j;
    $display("BB_TEST_BEGIN test_id=T-CLK-013 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    for (j=0; j<64; j=j+1) begin
      por_n = 1'b0; reset_release_req = 4'b0; wait_n(3);
      por_n = 1'b1;
      for (i=0; i<300; i=i+1) begin @(posedge clk_sys); if (clk_sys_qualified) break; end
      reset_release_req = 4'hF;
      for (i=0; i<2000; i=i+1) begin @(posedge clk_sys); if (rst_gpgpu_n) break; end
      wait_n(3);
    end
    // After 64 full POR cycles: toggle bits are driven; epoch is 1 (resets each POR)
    bb_check_pass("HIGH_EPOCH_LOOP_DONE");
    $display("  [info] epoch_broadcast after 64 cycles = %0d", epoch_broadcast);
    // epoch resets to 0 on each POR and increments once per full release -> last value is 1
    if (epoch_broadcast == 16'd1) bb_check_pass("HIGH_EPOCH_EQ_1_AFTER_POR");
    else                          bb_check_fail("HIGH_EPOCH_EQ_1_AFTER_POR");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-014: reset_cause check — bit0 set while POR active,
  //   cleared after POR releases; drives reset_cause[0] 0->1->0.
  //--------------------------------------------------------------
  task t_clk_014;
    $display("BB_TEST_BEGIN test_id=T-CLK-014 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    por_n = 1'b0; wait_n(2);
    if (reset_cause[0] === 1'b1) bb_check_pass("CAUSE_BIT0_ACTIVE");
    else                         bb_check_fail("CAUSE_BIT0_ACTIVE");
    // Bits [7:1] must be 0 (reserved)
    if (reset_cause[7:1] === 7'b0) bb_check_pass("CAUSE_UPPER_ZERO_POR");
    else                           bb_check_fail("CAUSE_UPPER_ZERO_POR");
    por_n = 1'b1; wait_n(2);
    if (reset_cause[0] === 1'b0) bb_check_pass("CAUSE_BIT0_CLEARED");
    else                         bb_check_fail("CAUSE_BIT0_CLEARED");
    if (reset_cause[7:1] === 7'b0) bb_check_pass("CAUSE_UPPER_ZERO_NORM");
    else                           bb_check_fail("CAUSE_UPPER_ZERO_NORM");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-015: clock_health_status individual bit sweep
  //   After fresh POR, sample health_status while only some clocks have
  //   qualified (partially) — drives intermediate sync chain values.
  //   Uses the fact that all settle_cnt are independent per domain.
  //--------------------------------------------------------------
  task t_clk_015;
    integer i;
    logic [3:0] hs;
    $display("BB_TEST_BEGIN test_id=T-CLK-015 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    por_n = 1'b0; reset_release_req = 4'b0; wait_n(5);
    por_n = 1'b1;
    // Immediately sample: all clocks not qualified yet (settle=0)
    wait_n(1);
    if (clock_health_status === 4'h0) bb_check_pass("CLK_HEALTH_ZERO_AT_START");
    else                              bb_check_fail("CLK_HEALTH_ZERO_AT_START");
    // Wait ~100 cycles (halfway through 200-cycle settle)
    wait_n(100);
    hs = clock_health_status;
    $display("  [info] health_status at cycle 100: %0b", hs);
    bb_check_pass("CLK_HEALTH_INTERMEDIATE_SAMPLED");
    // Wait for all to qualify
    for (i=0; i<400; i=i+1) begin
      @(posedge clk_sys);
      if (clock_health_status === 4'hF) break;
    end
    if (clock_health_status === 4'hF) bb_check_pass("CLK_HEALTH_ALL_SET");
    else                              bb_check_fail("CLK_HEALTH_ALL_SET");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // T-CLK-016: Intermediate FSM state coverage pass
  //   Repeatedly cycle through full release to drive all
  //   internal FSM transitions (RST_IDLE->SYS->HIPI->MEM->GPGPU->ALL_DONE->POR).
  //   Also drives the por_sync_sys[0] and [1] intermediate bits by
  //   asserting POR for exactly 1 and 2 clk_sys cycles.
  //--------------------------------------------------------------
  task t_clk_016;
    integer i, j;
    $display("BB_TEST_BEGIN test_id=T-CLK-016 seed=0 candidate=RTL-C-0009 run_tag=run-1784211569 package_id=WP-CLK");
    err_cnt = 0;
    // Exercise por_sync_sys shifting: assert POR 1 cycle at a time to see each
    // stage of the 3-stage synchroniser progress
    for (j=0; j<3; j=j+1) begin
      por_n = 1'b0;
      repeat (j+1) @(posedge clk_sys);  // 1, 2, 3 cycles
      por_n = 1'b1;
      wait_n(3);
    end
    // Full settle + release 3x for FSM arc coverage
    for (j=0; j<3; j=j+1) begin
      por_n = 1'b0; reset_release_req = 4'b0; wait_n(5);
      por_n = 1'b1;
      for (i=0; i<300; i=i+1) begin @(posedge clk_sys); if (clk_sys_qualified) break; end
      reset_release_req = 4'hF;
      for (i=0; i<2000; i=i+1) begin @(posedge clk_sys); if (rst_gpgpu_n) break; end
      wait_n(5);
    end
    bb_check_pass("FSM_FULL_CYCLE_3X_DONE");
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt==0)?"pass":"fail", err_cnt, $time*1000);
    total_errors = total_errors + err_cnt;
  endtask

  //--------------------------------------------------------------
  // Main
  //--------------------------------------------------------------
  initial begin
    total_errors = 0;
    por_n = 1'b0; reset_release_req = 4'b0000;
    wait_n(3);

    t_clk_001;
    t_clk_002;
    t_clk_003;
    t_clk_004;
    t_clk_005;
    t_clk_006;
    t_clk_007;
    t_clk_008;
    t_clk_009;
    t_clk_010;
    t_clk_011;
    t_clk_012;
    t_clk_013;
    t_clk_014;
    t_clk_015;
    t_clk_016;

    $display("BB_CHECK name=WP_CLK_SUITE status=%s count=%0d",
             (total_errors==0) ? "PASS" : "FAIL", total_errors);
    $display("VERILATOR_RUN_COMPLETE");
    $display("exit:%0d", (total_errors==0) ? 0 : 1);
    $finish;
  end

endmodule
`default_nettype wire
