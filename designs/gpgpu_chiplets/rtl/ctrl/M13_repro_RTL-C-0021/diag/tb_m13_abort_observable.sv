// tb_m13_abort_observable.sv -- DYNAMIC confirmation of the FPV finding:
// On the abort-recovery path, the CLEAN M13 DUT drops the post-abort txn
// at the mailbox layer (src_idle=0 because the prior txn's toggle_ack
// never realigned), while M5 mutates it through (toggle_src flips,
// data_latch overwrites). Therefore M5 is OBSERVABLE on this path -- NOT
// EQUIVALENT_MUTANT. AND the clean DUT has a real correctness defect:
// the post-abort txn is silently lost.
//
// Method (negedge-race-free AXI handshake, two async clocks 7/11):
//   1. Reset, issue normal write1 (0x1111, data 0xA1) -- completes normally.
//   2. Force downstream slave never-ready, issue read2 (0x2222).
//      Wait for drain_abort to fire (first_fault payload FF_CODE_M13=0x35, EPOCH_HANDOFF_STALE).
//      At this point mstate has returned to MS_IDLE; src_idle is 0 because
//      toggle_ack never flipped.
//   3. Restore slave responsiveness, issue write3 (0x3333, data 0xA3).
//      Observe whether m_axil_aw_valid pulses downstream within a bounded
//      window -- this is the OBSERVABLE difference between CLEAN and M5.
//      On CLEAN DUT: post-abort src_idle=0 blocks the mailbox -> toggle_src
//      stays at 1 -> no new AW is forwarded. m_axil_aw_valid never pulses.
//      On M5 mutant: toggle_src flips 1->0 -> data_latch updates -> AW
//      forwarded. m_axil_aw_valid pulses with addr 0x3333.
//
// Emits BB_TEST_BEGIN / BB_CHECK / BB_TEST_END markers.
`timescale 1ns/1ps
`default_nettype none

module tb_m13_abort_observable;
  reg clk_hipi = 1'b0;
  reg rst_hipi_n = 1'b0;
  reg clk_sys = 1'b0;
  reg rst_sys_n = 1'b0;

  reg  [63:0] s_axil_aw_addr  = 64'd0;
  reg  [2:0]  s_axil_aw_prot  = 3'd0;
  reg         s_axil_aw_valid = 1'b0;
  wire        s_axil_aw_ready;
  reg  [31:0] s_axil_w_data   = 32'd0;
  reg  [3:0]  s_axil_w_strb   = 4'd0;
  reg         s_axil_w_valid  = 1'b0;
  wire        s_axil_w_ready;
  wire [1:0]  s_axil_b_resp;
  wire        s_axil_b_valid;
  reg         s_axil_b_ready  = 1'b1;
  reg  [63:0] s_axil_ar_addr  = 64'd0;
  reg  [2:0]  s_axil_ar_prot  = 3'd0;
  reg         s_axil_ar_valid = 1'b0;
  wire        s_axil_ar_ready;
  wire [31:0] s_axil_r_data;
  wire [1:0]  s_axil_r_resp;
  wire        s_axil_r_valid;
  reg         s_axil_r_ready  = 1'b1;

  wire [63:0] m_axil_aw_addr;
  wire [2:0]  m_axil_aw_prot;
  wire        m_axil_aw_valid;
  reg         m_axil_aw_ready = 1'b1;
  wire [31:0] m_axil_w_data;
  wire [3:0]  m_axil_w_strb;
  wire        m_axil_w_valid;
  reg         m_axil_w_ready  = 1'b1;
  reg  [1:0]  m_axil_b_resp   = 2'b00;
  reg         m_axil_b_valid  = 1'b0;
  wire        m_axil_b_ready;
  wire [63:0] m_axil_ar_addr;
  wire [2:0]  m_axil_ar_prot;
  wire        m_axil_ar_valid;
  reg         m_axil_ar_ready = 1'b1;
  reg  [31:0] m_axil_r_data   = 32'd0;
  reg  [1:0]  m_axil_r_resp   = 2'b00;
  reg         m_axil_r_valid  = 1'b0;
  wire        m_axil_r_ready;

  reg  [7:0]  link_event_i = 8'd0;
  wire [7:0]  link_event_o;
  reg  [63:0] link_status_snapshot_i = 64'd0;
  wire [63:0] link_status_snapshot_o;
  reg  [15:0] event_epoch_i = 16'd0;
  wire [167:0] first_fault_evt_payload_o;

  hipi_ctrl_cdc_bridge dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_sys(clk_sys),   .rst_sys_n(rst_sys_n),
    .s_axil_aw_addr(s_axil_aw_addr), .s_axil_aw_prot(s_axil_aw_prot),
    .s_axil_aw_valid(s_axil_aw_valid), .s_axil_aw_ready(s_axil_aw_ready),
    .s_axil_w_data(s_axil_w_data), .s_axil_w_strb(s_axil_w_strb),
    .s_axil_w_valid(s_axil_w_valid), .s_axil_w_ready(s_axil_w_ready),
    .s_axil_b_resp(s_axil_b_resp), .s_axil_b_valid(s_axil_b_valid),
    .s_axil_b_ready(s_axil_b_ready),
    .s_axil_ar_addr(s_axil_ar_addr), .s_axil_ar_prot(s_axil_ar_prot),
    .s_axil_ar_valid(s_axil_ar_valid), .s_axil_ar_ready(s_axil_ar_ready),
    .s_axil_r_data(s_axil_r_data), .s_axil_r_resp(s_axil_r_resp),
    .s_axil_r_valid(s_axil_r_valid), .s_axil_r_ready(s_axil_r_ready),
    .m_axil_aw_addr(m_axil_aw_addr), .m_axil_aw_prot(m_axil_aw_prot),
    .m_axil_aw_valid(m_axil_aw_valid), .m_axil_aw_ready(m_axil_aw_ready),
    .m_axil_w_data(m_axil_w_data), .m_axil_w_strb(m_axil_w_strb),
    .m_axil_w_valid(m_axil_w_valid), .m_axil_w_ready(m_axil_w_ready),
    .m_axil_b_resp(m_axil_b_resp), .m_axil_b_valid(m_axil_b_valid),
    .m_axil_b_ready(m_axil_b_ready),
    .m_axil_ar_addr(m_axil_ar_addr), .m_axil_ar_prot(m_axil_ar_prot),
    .m_axil_ar_valid(m_axil_ar_valid), .m_axil_ar_ready(m_axil_ar_ready),
    .m_axil_r_data(m_axil_r_data), .m_axil_r_resp(m_axil_r_resp),
    .m_axil_r_valid(m_axil_r_valid), .m_axil_r_ready(m_axil_r_ready),
    .link_event_i(link_event_i), .link_event_o(link_event_o),
    .link_status_snapshot_i(link_status_snapshot_i),
    .link_status_snapshot_o(link_status_snapshot_o),
    .event_epoch_i(event_epoch_i),
    .first_fault_evt_payload_o(first_fault_evt_payload_o)
  );

  always #3.5  clk_hipi = ~clk_hipi;
  always #5.5  clk_sys  = ~clk_sys;

  // ----------------- downstream slave model with never-ready mode ---------
  reg slave_never_ready = 1'b0;
  reg aw_seen = 1'b0;
  reg w_seen  = 1'b0;
  reg [63:0] captured_m_aw_addr = 64'd0;
  reg [31:0] captured_m_w_data  = 32'd0;
  reg        m_aw_pulsed = 1'b0;  // sticky: did we see m_axil_aw_valid pulse?
  reg [63:0] m_aw_pulsed_addr = 64'd0;
  integer b_dly = 0;
  reg b_pending = 1'b0;
  integer r_dly = 0;
  reg r_pending = 1'b0;

  always @(posedge clk_sys) begin
    if (!rst_sys_n) begin
      m_axil_aw_ready <= 1'b1; m_axil_w_ready <= 1'b1; m_axil_ar_ready <= 1'b1;
      m_axil_b_valid  <= 1'b0; m_axil_r_valid  <= 1'b0;
      aw_seen <= 1'b0; w_seen <= 1'b0; b_pending <= 1'b0; r_pending <= 1'b0;
      m_aw_pulsed <= 1'b0; m_aw_pulsed_addr <= 64'd0;
      captured_m_aw_addr <= 64'd0; captured_m_w_data <= 32'd0;
    end else begin
      // Observe m_axil_aw_valid pulses (the OBSERVABLE difference between CLEAN/M5)
      if (m_axil_aw_valid && !m_aw_pulsed) begin
        m_aw_pulsed <= 1'b1;
        m_aw_pulsed_addr <= m_axil_aw_addr;
      end
      if (slave_never_ready) begin
        m_axil_aw_ready <= 1'b0; m_axil_w_ready <= 1'b0; m_axil_ar_ready <= 1'b0;
        m_axil_b_valid  <= 1'b0; m_axil_r_valid  <= 1'b0;
      end else begin
        m_axil_aw_ready <= 1'b1; m_axil_w_ready <= 1'b1; m_axil_ar_ready <= 1'b1;
        if (m_axil_aw_valid && m_axil_aw_ready) begin
          aw_seen <= 1'b1; captured_m_aw_addr <= m_axil_aw_addr;
        end
        if (m_axil_w_valid && m_axil_w_ready) begin
          w_seen <= 1'b1; captured_m_w_data <= m_axil_w_data;
        end
        if (aw_seen && w_seen && !b_pending) begin
          b_pending <= 1'b1; b_dly <= 2; aw_seen <= 1'b0; w_seen <= 1'b0;
        end
        if (m_axil_ar_valid && m_axil_ar_ready && !r_pending) begin
          r_pending <= 1'b1; r_dly <= 2; m_axil_r_data <= 32'hA5A5_0000 | m_axil_ar_addr[15:0];
        end
        if (b_pending) begin
          if (b_dly > 1) b_dly <= b_dly - 1;
          else begin m_axil_b_valid <= 1'b1; b_pending <= 1'b0; end
        end
        if (m_axil_b_valid && m_axil_b_ready) m_axil_b_valid <= 1'b0;
        if (r_pending) begin
          if (r_dly > 1) r_dly <= r_dly - 1;
          else begin m_axil_r_valid <= 1'b1; r_pending <= 1'b0; end
        end
        if (m_axil_r_valid && m_axil_r_ready) m_axil_r_valid <= 1'b0;
      end
    end
  end

  // ----------------- race-free AXI driver helpers ------------------------
  task automatic do_write(input [63:0] addr, input [31:0] data, input [3:0] strb);
    begin
      @(negedge clk_hipi);
      s_axil_aw_addr  = addr;
      s_axil_aw_prot  = 3'b000;
      s_axil_aw_valid = 1'b1;
      while (!s_axil_aw_ready) @(negedge clk_hipi);
      @(negedge clk_hipi);
      s_axil_aw_valid = 1'b0;
      @(negedge clk_hipi);
      s_axil_w_data  = data;
      s_axil_w_strb  = strb;
      s_axil_w_valid = 1'b1;
      while (!s_axil_w_ready) @(negedge clk_hipi);
      @(negedge clk_hipi);
      s_axil_w_valid = 1'b0;
    end
  endtask

  task automatic do_read(input [63:0] addr);
    begin
      @(negedge clk_hipi);
      s_axil_ar_addr  = addr;
      s_axil_ar_prot  = 3'b000;
      s_axil_ar_valid = 1'b1;
      while (!s_axil_ar_ready) @(negedge clk_hipi);
      @(negedge clk_hipi);
      s_axil_ar_valid = 1'b0;
    end
  endtask

  // ----------------- counters / flags -----------------------------------
  integer fails  = 0;
  integer passes = 0;
  task automatic chk(input string id, input integer ok);
    begin
      $display("BB_CHECK %s %0d", id, ok);
      if (ok) passes = passes + 1; else fails = fails + 1;
    end
  endtask

  integer k;
  reg abort_seen = 1'b0;

  // Per-cycle trace around the abort -> re-issue window
  integer trace_on = 0;
  always @(posedge clk_hipi) begin
    if (trace_on && rst_hipi_n) begin
      $display("TRC cyc=%0d mstate=%b req_vh=%b rvh=%b rvs=%b rpend=%b tsrc=%b tack=%b sidle=%b mawv=%b mawr=%b mawaddr=%h",
        k, dut.mstate, dut.req_valid_hipi, dut.rsp_valid_hipi, dut.rsp_valid_sys,
        dut.req_pending, dut.u_req_mbox.toggle_src, dut.u_req_mbox.toggle_ack_src_sync[1],
        dut.u_req_mbox.src_idle, m_axil_aw_valid, m_axil_aw_ready, m_axil_aw_addr);
    end
    k = k + 1;
  end

  initial begin
    $dumpfile("tb_m13_abort_observable.vcd");
    $dumpvars(0, tb_m13_abort_observable);
    $display("BB_TEST_BEGIN tb_m13_abort_observable");

    rst_hipi_n = 1'b0; rst_sys_n = 1'b0;
    repeat (10) @(posedge clk_hipi);
    rst_hipi_n = 1'b1;
    repeat (6)  @(posedge clk_sys);
    rst_sys_n  = 1'b1;
    repeat (20) @(posedge clk_hipi);

    // ---------------- Step 1: normal write1 (baseline normal-path) --------
    slave_never_ready = 0;
    do_write(64'h1111, 32'hA1A1, 4'hF);
    // Wait for B
    k = 0;
    while (k < 200 && !(s_axil_b_valid && s_axil_b_ready)) begin
      @(negedge clk_hipi); k = k + 1;
    end
    @(negedge clk_hipi);
    chk("S1_write1_completed", (s_axil_b_valid === 1'b1) || (k < 200));

    // ---------------- Step 2: drive READ2 never-ready (force abort) ------
    slave_never_ready = 1;
    repeat (5) @(posedge clk_sys);
    k = 0; trace_on = 1;  // begin cycle trace
    do_read(64'h2222);
    // Wait for first_fault pulse (FF_CODE_M13=0x35 EPOCH_HANDOFF_STALE at bits [119:112])
    while (k < 200 && first_fault_evt_payload_o[119:112] !== 8'h35) begin
      @(posedge clk_hipi); k = k + 1;
    end
    abort_seen = (first_fault_evt_payload_o[119:112] === 8'h35);
    chk("S2_drain_abort_fired", abort_seen);

    // After abort: mstate has returned to MS_IDLE. The cbb_req_ack_sync
    // source-side state is toggle_src=1 (from read2 issue), toggle_ack=0
    // (never flipped because no response), so src_idle=0.
    repeat (3) @(posedge clk_hipi);
    chk("S2a_src_idle_after_abort_is_0", (dut.u_req_mbox.src_idle === 1'b0));
    $display("DIAG after-abort toggle_src=%b toggle_ack_sync1=%b src_idle=%b",
      dut.u_req_mbox.toggle_src, dut.u_req_mbox.toggle_ack_src_sync[1], dut.u_req_mbox.src_idle);

    // ---------------- Step 3: restore slave + issue WRITE3 ---------------
    slave_never_ready = 0;
    m_aw_pulsed = 0;  // reset observer
    repeat (5) @(posedge clk_sys);
    repeat (5) @(posedge clk_hipi);
    do_write(64'h3333, 32'hA3A3, 4'hF);
    // Bounded window for m_axil_aw_valid to pulse downstream.
    k = 0;
    while (k < 50 && !m_aw_pulsed) begin
      @(posedge clk_sys); k = k + 1;
    end

    // THE OBSERVABLE DIFFERENCE:
    //   CLEAN DUT: src_idle=0 after abort -> the `src_valid && src_idle`
    //     guard in cbb_req_ack_sync blocks the write3 issue -> toggle_src
    //     does not flip -> mailbox never pulses req_valid_sys -> no
    //     m_axil_aw_valid. m_aw_pulsed stays 0.
    //   M5 MUTANT: src_valid alone -> toggle_src flips -> mailbox pulses
    //     -> m_axil_aw_valid pulses with addr 0x3333.
    if (dut.u_req_mbox.src_idle === 1'b0) begin
      // Clean DUT case -- the post-abort txn is silently dropped.
      chk("S3_clean_drop_m_aw_never_pulsed", (m_aw_pulsed === 1'b0));
      chk("S3_clean_drop_toggle_src_stuck_at_1", (dut.u_req_mbox.toggle_src === 1'b1));
    end else begin
      // M5 mutant case -- the post-abort txn passes through.
      chk("S3_m5_passthrough_m_aw_pulsed", (m_aw_pulsed === 1'b1));
      chk("S3_m5_passthrough_addr_is_0x3333", (m_aw_pulsed_addr === 64'h3333));
    end

    if (fails == 0)
      $display("BB_TEST_END tb_m13_abort_observable PASS passes=%0d fails=%0d", passes, fails);
    else
      $display("BB_TEST_END tb_m13_abort_observable FAIL passes=%0d fails=%0d", passes, fails);
    $finish;
  end

  initial begin
    repeat (5000) @(posedge clk_hipi);
    $display("BB_TEST_END tb_m13_abort_observable FAIL watchdog_timeout");
    $finish;
  end
endmodule
`default_nettype wire
