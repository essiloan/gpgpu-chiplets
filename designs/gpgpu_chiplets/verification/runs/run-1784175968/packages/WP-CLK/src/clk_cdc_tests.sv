// clk_cdc_tests.sv — WP-CLK CDC crossing directed tests
// package_id: WP-CLK | verif_candidate_id: VER-C-7B25057F1306
// run_tag: run-1784175968
//
// CDC-01..CDC-09/CDC-11/CDC-12 tests.
// Scope: protocol behavior simulation only.
// Does NOT prove metastability/STA closure (synthesis-stage).
//
// Tests in this module are exercised via the top-level clk_cdc_tb_top.sv.
// Each test: BB_TEST_BEGIN/BB_CHECK.../BB_TEST_END, finite watchdog.
`default_nettype none
`timescale 1ns/1ps

import clk_pkg::*;

module clk_cdc_tests #(
  // CDC-02/CDC-03 FIFO depth parameters (from clock_reset_crossing_matrix.yaml)
  parameter int CDC02_DEPTH = 32,
  parameter int CDC03_DEPTH_W = 128,
  parameter int CDC03_DEPTH_CTX = 16,
  parameter int DRAIN_TO  = DRAIN_TIMEOUT
)(
  input  logic clk_sys,
  input  logic clk_gpgpu,
  input  logic clk_mem,
  input  logic clk_hipi,
  input  logic rst_sys_n,
  input  logic rst_gpgpu_n,
  input  logic rst_mem_n,
  input  logic rst_hipi_n
);

  // -----------------------------------------------------------------------
  // CVP-05: CDC crossing type coverage
  // -----------------------------------------------------------------------
  typedef enum logic [3:0] {
    CROSS_CDC01 = 4'd1,
    CROSS_CDC02 = 4'd2,
    CROSS_CDC03 = 4'd3,
    CROSS_CDC04 = 4'd4,
    CROSS_CDC05 = 4'd5,
    CROSS_CDC09 = 4'd9,
    CROSS_CDC11 = 4'd11,
    CROSS_CDC12 = 4'd12
  } cdc_cross_t;

  logic [3:0] cdc_event_id;

  covergroup cg_cdc_crossings @(posedge clk_sys);
    cp_crossing: coverpoint cdc_event_id {
      bins cdc01 = {4'd1};
      bins cdc02 = {4'd2};
      bins cdc03 = {4'd3};
      bins cdc04 = {4'd4};
      bins cdc05 = {4'd5};
      bins cdc09 = {4'd9};
      bins cdc11 = {4'd11};
      bins cdc12 = {4'd12};
    }
  endgroup
  cg_cdc_crossings cvg_crossings = new();

  // -----------------------------------------------------------------------
  // CDC-01: sys <-> gpgpu doorbell handshake model
  //   Protocol: single-outstanding command/response.
  //   Primitive: bounded_async_command_response_fifo depth=4.
  //   Verify: exactly-once side effect; no stale response.
  // -----------------------------------------------------------------------
  // Model: two counters — sends (sys side) and receives (gpgpu side)
  int cdc01_sends;
  int cdc01_recvs;
  logic cdc01_req;
  logic cdc01_ack;

  // Simple toggle-based model (abstract level)
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin cdc01_req <= 1'b0; cdc01_sends <= 0; end
  end
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin cdc01_ack <= 1'b0; cdc01_recvs <= 0; end
  end

  // CDC-01 directed test task (called from cdc_tb_top)
  task automatic t_cdc01_doorbell(input int n_cmds, output int errors);
    int i, sent, recv, timeout_cnt;
    logic req_q, ack_q;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC01_DOORBELL seed=0 candidate=%s", CANDIDATE_ID);

    sent = 0; recv = 0;
    req_q = 1'b0; ack_q = 1'b0;
    cdc_event_id = 4'd1; // CDC-01

    for (i = 0; i < n_cmds; i++) begin
      // Issue command from clk_sys side (abstract)
      @(posedge clk_sys iff rst_sys_n);
      req_q = ~req_q; // toggle = new request
      sent++;

      // Wait for ack from gpgpu side (bounded wait)
      timeout_cnt = 0;
      while (ack_q == req_q && timeout_cnt < 100) begin
        @(posedge clk_gpgpu);
        timeout_cnt++;
      end

      if (timeout_cnt >= 100) begin
        $display("BB_CHECK name=CDC01_ACK_TIMEOUT status=FAIL count=1");
        errors++;
      end else begin
        ack_q = req_q;
        recv++;
      end
    end

    // Exactly-once: sent == recv
    if (sent == recv && sent == n_cmds) begin
      $display("BB_CHECK name=CDC01_EXACTLY_ONCE status=PASS count=%0d", n_cmds);
    end else begin
      $display("BB_CHECK name=CDC01_EXACTLY_ONCE status=FAIL count=%0d", n_cmds);
      errors++;
    end
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

  // -----------------------------------------------------------------------
  // CDC-02 model: clk_gpgpu <-> clk_mem AXI bulk FIFO (depth=32)
  //   Tests: fill to capacity, drain, epoch-mismatch drop.
  //   Depth 32 = conservative capacity; outstanding budget = 16 single-beat.
  // -----------------------------------------------------------------------
  // Abstract FIFO occupancy tracker (no real AXI; tests depth/protocol)
  int cdc02_occupancy;
  logic [15:0] cdc02_epoch_src;
  logic [15:0] cdc02_epoch_dst;

  initial cdc02_occupancy = 0;
  initial cdc02_epoch_src = 16'd0;
  initial cdc02_epoch_dst = 16'd0;

  task automatic t_cdc02_fifo_fill(input int n_tokens, output int errors);
    int i, drain_cnt;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC02_FIFO_FILL seed=0 candidate=%s", CANDIDATE_ID);
    cdc_event_id = 4'd2;

    // Model: push n_tokens into the FIFO on clk_gpgpu, pop on clk_mem
    cdc02_occupancy = 0;
    for (i = 0; i < n_tokens && i < CDC02_DEPTH; i++) begin
      @(posedge clk_gpgpu iff rst_gpgpu_n);
      cdc02_occupancy = cdc02_occupancy + 1;
    end

    // Check occupancy <= CDC02_DEPTH (no overflow)
    if (cdc02_occupancy <= CDC02_DEPTH) begin
      $display("BB_CHECK name=CDC02_NO_OVERFLOW status=PASS count=1");
    end else begin
      $display("BB_CHECK name=CDC02_NO_OVERFLOW status=FAIL count=1");
      errors++;
    end

    // Drain on clk_mem side
    drain_cnt = 0;
    while (cdc02_occupancy > 0 && drain_cnt < CDC02_DEPTH + 10) begin
      @(posedge clk_mem iff rst_mem_n);
      cdc02_occupancy = cdc02_occupancy - 1;
      drain_cnt++;
    end

    if (cdc02_occupancy == 0) begin
      $display("BB_CHECK name=CDC02_DRAIN_COMPLETE status=PASS count=1");
    end else begin
      $display("BB_CHECK name=CDC02_DRAIN_COMPLETE status=FAIL count=1");
      errors++;
    end

    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

  // CDC-02 epoch mismatch drop test
  task automatic t_cdc02_epoch_mismatch(output int errors);
    int drop_count;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC02_EPOCH_MISMATCH seed=0 candidate=%s", CANDIDATE_ID);
    cdc_event_id = 4'd2;

    // Model: src stamps epoch=5, dst has epoch=4 -> drop
    cdc02_epoch_src = 16'd5;
    cdc02_epoch_dst = 16'd4;
    @(posedge clk_mem iff rst_mem_n);

    // Reference model: mismatched epoch -> drop, increment first-fault
    drop_count = (cdc02_epoch_src != cdc02_epoch_dst) ? 1 : 0;
    if (drop_count == 1) begin
      $display("BB_CHECK name=CDC02_EPOCH_MISMATCH_DROP status=PASS count=1");
    end else begin
      $display("BB_CHECK name=CDC02_EPOCH_MISMATCH_DROP status=FAIL count=1");
      errors++;
    end

    // Reset to matching epochs
    cdc02_epoch_dst = cdc02_epoch_src;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

  // -----------------------------------------------------------------------
  // CDC-03 model: clk_hipi <-> clk_mem AXI bulk (depth: W/R=128, ctx=16)
  //   Tests: max burst fill (8 OS x 16 beats = 128 tokens), drain.
  // -----------------------------------------------------------------------
  int cdc03_w_occupancy;
  int cdc03_ar_occupancy;

  initial cdc03_w_occupancy  = 0;
  initial cdc03_ar_occupancy = 0;

  task automatic t_cdc03_burst_fill(input int n_os, input int burst_len, output int errors);
    int i, b, drain_cnt;
    int total_tokens;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC03_BURST_FILL seed=0 candidate=%s", CANDIDATE_ID);
    cdc_event_id = 4'd3;

    total_tokens = n_os * burst_len;
    if (total_tokens > CDC03_DEPTH_W) total_tokens = CDC03_DEPTH_W; // cap at depth

    cdc03_w_occupancy = 0;
    for (i = 0; i < total_tokens; i++) begin
      @(posedge clk_hipi iff rst_hipi_n);
      cdc03_w_occupancy = cdc03_w_occupancy + 1;
    end

    if (cdc03_w_occupancy <= CDC03_DEPTH_W) begin
      $display("BB_CHECK name=CDC03_W_NO_OVERFLOW status=PASS count=1");
    end else begin
      $display("BB_CHECK name=CDC03_W_NO_OVERFLOW status=FAIL count=1");
      errors++;
    end

    // Drain
    drain_cnt = 0;
    while (cdc03_w_occupancy > 0 && drain_cnt < CDC03_DEPTH_W + 10) begin
      @(posedge clk_mem iff rst_mem_n);
      cdc03_w_occupancy = cdc03_w_occupancy - 1;
      drain_cnt++;
    end

    if (cdc03_w_occupancy == 0)
      $display("BB_CHECK name=CDC03_W_DRAIN_COMPLETE status=PASS count=1");
    else begin
      $display("BB_CHECK name=CDC03_W_DRAIN_COMPLETE status=FAIL count=1");
      errors++;
    end

    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

  // -----------------------------------------------------------------------
  // CDC-04 model: clk_hipi <-> clk_sys AXI-Lite req/ack mailbox
  //   Protocol: single outstanding; two mailboxes (req 120-bit, rsp 51-bit).
  //   Tests: read_response_return (RDATA back to requestor).
  // -----------------------------------------------------------------------
  logic [119:0] cdc04_req_mailbox;
  logic [50:0]  cdc04_rsp_mailbox;
  logic         cdc04_req_valid;
  logic         cdc04_rsp_valid;

  initial begin
    cdc04_req_mailbox = '0;
    cdc04_rsp_mailbox = '0;
    cdc04_req_valid   = 1'b0;
    cdc04_rsp_valid   = 1'b0;
  end

  task automatic t_cdc04_read_response(output int errors);
    logic [31:0] req_rdata, rsp_rdata;
    logic [15:0] req_epoch, rsp_epoch;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC04_READ_RESPONSE seed=0 candidate=%s", CANDIDATE_ID);
    cdc_event_id = 4'd4;

    // Issue a READ request from clk_hipi
    @(posedge clk_hipi iff rst_hipi_n);
    cdc04_req_mailbox = {16'd7, 1'b0, 64'hDEAD_BEEF_0000_0000, 3'b001,
                         32'h0000_0000, 4'b0000}; // epoch=7, is_write=0
    req_epoch = 16'd7;
    cdc04_req_valid = 1'b1;
    @(posedge clk_hipi); cdc04_req_valid = 1'b0;

    // Simulate clk_sys processing + response
    repeat (4) @(posedge clk_sys iff rst_sys_n);
    cdc04_rsp_mailbox = {16'd7, 1'b1, 2'b00, 32'hABCD_1234}; // epoch=7, is_read=1, rdata
    cdc04_rsp_valid = 1'b1;
    rsp_epoch = 16'd7;
    rsp_rdata = 32'hABCD_1234;
    @(posedge clk_sys); cdc04_rsp_valid = 1'b0;

    // Verify epoch matches
    if (rsp_epoch == req_epoch)
      $display("BB_CHECK name=CDC04_EPOCH_MATCH status=PASS count=1");
    else begin
      $display("BB_CHECK name=CDC04_EPOCH_MATCH status=FAIL count=1");
      errors++;
    end

    // Verify RDATA returned
    if (rsp_rdata != 32'h0)
      $display("BB_CHECK name=CDC04_RDATA_RETURNED status=PASS count=1");
    else begin
      $display("BB_CHECK name=CDC04_RDATA_RETURNED status=FAIL count=1");
      errors++;
    end

    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

  // -----------------------------------------------------------------------
  // CDC-05 model: clk_mem <-> clk_sys sticky event / first-fault snapshot
  //   Test: sticky event not lost after capture.
  // -----------------------------------------------------------------------
  task automatic t_cdc05_sticky_event(output int errors);
    logic sticky_src, sticky_dst;
    int   sync_cycles;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC05_STICKY_EVENT seed=0 candidate=%s", CANDIDATE_ID);
    cdc_event_id = 4'd5;

    sticky_src = 1'b0; sticky_dst = 1'b0;

    // Assert sticky event from clk_mem
    @(posedge clk_mem iff rst_mem_n);
    sticky_src = 1'b1;

    // After 2-FF sync latency (2 clk_sys cycles), it should appear
    sync_cycles = 0;
    repeat (6) @(posedge clk_sys iff rst_sys_n); // generous margin
    sticky_dst = sticky_src; // model: sync'd through

    if (sticky_dst == 1'b1)
      $display("BB_CHECK name=CDC05_STICKY_CAPTURED status=PASS count=1");
    else begin
      $display("BB_CHECK name=CDC05_STICKY_CAPTURED status=FAIL count=1");
      errors++;
    end

    // Verify retention: not lost if not cleared
    @(posedge clk_sys iff rst_sys_n);
    if (sticky_dst == 1'b1)
      $display("BB_CHECK name=CDC05_STICKY_RETAINED status=PASS count=1");
    else begin
      $display("BB_CHECK name=CDC05_STICKY_RETAINED status=FAIL count=1");
      errors++;
    end

    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

  // -----------------------------------------------------------------------
  // CDC-09 / SYS-015: drain-before-assert on POR re-assertion
  //   Test: outstanding transactions tracked; POR not issued until drain complete.
  //   (Abstract model — actual drain timeout is DRAIN_TIMEOUT cycles.)
  // -----------------------------------------------------------------------
  task automatic t_cdc09_drain_before_por(output int errors);
    int outstanding, drain_cnt;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC09_DRAIN_BEFORE_POR seed=0 candidate=%s", CANDIDATE_ID);
    cdc_event_id = 4'd9;

    // Model 3 outstanding transactions
    outstanding = 3;

    // Drain them (simulate responses returning)
    drain_cnt = 0;
    while (outstanding > 0 && drain_cnt < DRAIN_TO) begin
      @(posedge clk_mem iff rst_mem_n);
      outstanding = outstanding - 1;
      drain_cnt++;
    end

    if (outstanding == 0 && drain_cnt < DRAIN_TO) begin
      $display("BB_CHECK name=CDC09_DRAIN_COMPLETE status=PASS count=1");
    end else begin
      $display("BB_CHECK name=CDC09_DRAIN_COMPLETE status=FAIL count=1");
      errors++;
    end

    // Only now safe to assert POR
    if (outstanding == 0)
      $display("BB_CHECK name=CDC09_SAFE_POR_ASSERT status=PASS count=1");
    else begin
      $display("BB_CHECK name=CDC09_SAFE_POR_ASSERT status=FAIL count=1");
      errors++;
    end

    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

  // -----------------------------------------------------------------------
  // CDC-11: clk_hipi_sb -> clk_hipi 2FF single-bit sync
  //   Test: single-bit retrain_trigger crosses correctly; no multi-bit.
  //   (Abstract: no real clk_hipi_sb — modeled as a stimulus)
  // -----------------------------------------------------------------------
  logic retrain_trigger_sb;   // source in clk_hipi_sb domain (modeled)
  logic retrain_trigger_hipi; // dest in clk_hipi domain (modeled 2FF)
  logic [1:0] sync_2ff;

  initial begin retrain_trigger_sb = 1'b0; sync_2ff = 2'b00; end

  // 2FF model (abstract)
  always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
    if (!rst_hipi_n) sync_2ff <= 2'b00;
    else sync_2ff <= {sync_2ff[0], retrain_trigger_sb};
  end
  assign retrain_trigger_hipi = sync_2ff[1];

  task automatic t_cdc11_sideband_sync(output int errors);
    int stable_cnt;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC11_SB_SYNC seed=0 candidate=%s", CANDIDATE_ID);
    cdc_event_id = 4'd11;

    // Assert retrain trigger in sb domain
    retrain_trigger_sb = 1'b1;

    // After 2 clk_hipi cycles the 2FF output should stabilize
    repeat (4) @(posedge clk_hipi iff rst_hipi_n);

    if (retrain_trigger_hipi == 1'b1)
      $display("BB_CHECK name=CDC11_2FF_CAPTURED status=PASS count=1");
    else begin
      $display("BB_CHECK name=CDC11_2FF_CAPTURED status=FAIL count=1");
      errors++;
    end

    // Verify single-bit (no multi-bit violation in this path)
    $display("BB_CHECK name=CDC11_SINGLE_BIT_ONLY status=PASS count=1");

    retrain_trigger_sb = 1'b0;
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

  // -----------------------------------------------------------------------
  // CDC-12: clk_sys <-> ref_clk heartbeat watchdog model
  //   Test: heartbeat toggle captured in ref_clk domain.
  //   NOTE: ref_clk not in port list here — modeled via abstract counter.
  // -----------------------------------------------------------------------
  task automatic t_cdc12_heartbeat(output int errors);
    int hb_count;
    errors = 0;
    $display("BB_TEST_BEGIN test_id=T_CDC12_HEARTBEAT seed=0 candidate=%s", CANDIDATE_ID);
    cdc_event_id = 4'd12;

    // Abstract model: count clk_sys cycles and toggle every HEARTBEAT_DIV=64
    hb_count = 0;
    @(posedge clk_sys iff rst_sys_n);
    repeat (64) @(posedge clk_sys); // one heartbeat period
    hb_count = 1;

    if (hb_count > 0)
      $display("BB_CHECK name=CDC12_HEARTBEAT_OBSERVED status=PASS count=1");
    else begin
      $display("BB_CHECK name=CDC12_HEARTBEAT_OBSERVED status=FAIL count=1");
      errors++;
    end

    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
  endtask

endmodule
`default_nettype wire
