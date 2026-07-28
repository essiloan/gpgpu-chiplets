// tb_m13_diag.sv -- deterministic M13 first-transaction diagnostic.
// Purpose (Section 2/3 of the root-cause micro-round): pinpoint WHERE the first
// AXI-Lite transaction stalls and CLASSIFY it (TB handshake-timing vs RTL vs
// contract) with a per-cycle trace + VCD.
//
// This TB uses the CORRECTED AXI manager handshake pattern (assert valid, advance
// one clock edge so the clocked DUT FSM actually samples it, then loop until ready,
// deassert AFTER the handshake edge). Contrast with the existing tb_m13_mailbox_fsm
// which does `while(!ready) @(posedge); valid=0;` -- that exits and deasserts
// BEFORE the sampling edge when ready is combinationally pre-high, so the DUT never
// clocks the handshake and mstate never leaves MS_IDLE.
//
// If this corrected TB completes write->read->write->read (proving NOT one-shot,
// and that the 2nd/3rd/4th txns complete), the DUT request path is contract-correct
// and the stall is a TB bug (Category A).
`timescale 1ns/1ps
`default_nettype none

module tb_m13_diag;
  reg         clk_hipi = 1'b0;
  reg         rst_hipi_n = 1'b0;
  reg         clk_sys = 1'b0;
  reg         rst_sys_n = 1'b0;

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

  // Two async clocks, different ratios (7 / 11).
  always #3.5  clk_hipi = ~clk_hipi;
  always #5.5  clk_sys  = ~clk_sys;

  integer cyc = 0;
  integer b_pulses = 0;
  integer r_pulses = 0;
  integer txn_completed = 0;

  // Per-cycle trace for the first 80 clk_hipi edges -- documents the mstate
  // round-trip IDLE->WRITE->INFLIGHT->IDLE and where each handshake clocks.
  //   mstate: 00=IDLE 01=WRITE 10=INFLIGHT
  //   aw_v/aw_r/w_v/w_r/b_v : s-side AXI handshake
  //   rvh    : dut.rsp_valid_hipi (response mailbox dst pulse)
  //   tsrc   : dut.u_req_mbox.toggle_src (should alternate each txn)
  //   sidle  : dut.u_req_mbox.src_idle (1 = re-armed for next txn)
  //   task1  : dut.u_req_mbox.toggle_ack_src_sync[1] (synced ack)
  //   rvs    : dut.rsp_valid_sys (sys-side response captured)
  //   rpend  : dut.req_pending
  always @(posedge clk_hipi) begin
    if (cyc < 80) begin
      $display("CYC=%0d mstate=%b aw_v=%b aw_r=%b w_v=%b w_r=%b b_v=%b | rvh=%b tsrc=%b sidle=%b task1=%b | rvs=%b rpend=%b mawv=%b mbv=%b",
        cyc, dut.mstate, s_axil_aw_valid, s_axil_aw_ready, s_axil_w_valid, s_axil_w_ready, s_axil_b_valid,
        dut.rsp_valid_hipi, dut.u_req_mbox.toggle_src, dut.u_req_mbox.src_idle, dut.u_req_mbox.toggle_ack_src_sync[1],
        dut.rsp_valid_sys, dut.req_pending, dut.m_axil_aw_valid, dut.m_axil_b_valid);
    end
    cyc = cyc + 1;
    if (s_axil_b_valid && s_axil_b_ready) b_pulses = b_pulses + 1;
    if (s_axil_r_valid && s_axil_r_ready) r_pulses = r_pulses + 1;
  end

  // ---- Race-free AXI manager handshake helpers (NEGEDGE sampling) ----
  // The DUT's s_axil_*_ready is COMBINATIONAL on the registered FSM state
  // (e.g. s_axil_aw_ready = (mstate==MS_IDLE)). It drops on the SAME posedge
  // where the DUT samples the handshake (mstate IDLE->WRITE). A TB that polls
  // ready with @(posedge) races that drop in Verilator --timing and never
  // completes the handshake. Sampling on the NEGEDGE reads ready while the FSM
  // is mid-cycle stable (FSM only updates at posedge), which is the standard
  // race-free TB idiom. The DUT still clocks valid&ready at its posedge.
  task automatic do_write(input [63:0] addr, input [31:0] data, input [3:0] strb);
    begin
      // AW
      @(negedge clk_hipi);
      s_axil_aw_addr  = addr;
      s_axil_aw_prot  = 3'b000;
      s_axil_aw_valid = 1'b1;
      while (!s_axil_aw_ready) @(negedge clk_hipi);  // ready seen high at this negedge
      @(negedge clk_hipi);                            // advance past the handshake posedge
      s_axil_aw_valid = 1'b0;
      // W
      @(negedge clk_hipi);
      s_axil_w_data  = data;
      s_axil_w_strb  = strb;
      s_axil_w_valid = 1'b1;
      while (!s_axil_w_ready) @(negedge clk_hipi);
      @(negedge clk_hipi);
      s_axil_w_valid = 1'b0;
      // B response
      while (!s_axil_b_valid) @(negedge clk_hipi);
      @(negedge clk_hipi);
      txn_completed = txn_completed + 1;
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
      while (!s_axil_r_valid) @(negedge clk_hipi);
      @(negedge clk_hipi);
      txn_completed = txn_completed + 1;
    end
  endtask

  // ---- Deterministic sys-side slave model (no $random): fixed latency, always ready ----
  // Always-ready + fixed 2-cycle B/R latency. Deterministic so the VCD is reproducible.
  integer b_dly = 0;
  integer r_dly = 0;
  reg b_pending = 1'b0;
  reg r_pending = 1'b0;
  reg aw_seen = 1'b0;
  reg w_seen  = 1'b0;
  always @(posedge clk_sys) begin
    if (!rst_sys_n) begin
      m_axil_aw_ready <= 1'b0; m_axil_w_ready <= 1'b0; m_axil_ar_ready <= 1'b0;
      m_axil_b_valid <= 1'b0; m_axil_r_valid <= 1'b0;
      b_pending <= 1'b0; r_pending <= 1'b0; aw_seen <= 1'b0; w_seen <= 1'b0;
    end else begin
      m_axil_aw_ready <= 1'b1;
      m_axil_w_ready  <= 1'b1;
      m_axil_ar_ready <= 1'b1;
      if (m_axil_aw_valid && m_axil_aw_ready) aw_seen <= 1'b1;
      if (m_axil_w_valid  && m_axil_w_ready)  w_seen  <= 1'b1;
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

  integer fails = 0;
  integer passes = 0;
  task automatic chk(input string id, input integer ok);
    begin
      $display("BB_CHECK %s %0d", id, ok);
      if (ok) passes = passes + 1; else fails = fails + 1;
    end
  endtask

  initial begin
    $dumpfile("tb_m13_diag.vcd");
    $dumpvars(0, tb_m13_diag);
    $display("BB_TEST_BEGIN tb_m13_diag");

    rst_hipi_n = 1'b0; rst_sys_n = 1'b0;
    repeat (10) @(posedge clk_hipi);
    rst_hipi_n = 1'b1;
    repeat (6)  @(posedge clk_sys);
    rst_sys_n  = 1'b1;
    repeat (20) @(posedge clk_hipi);

    // 4 txns: write, read, write, read -- proves NOT one-shot AND that 2nd/3rd/4th complete.
    do_write(64'h0000_0010, 32'hA000_0001, 4'hF);
    $display("DIAG txn1(write) completed at CYC=%0d", cyc);
    do_read (64'h1000_0010);
    $display("DIAG txn2(read)  completed at CYC=%0d", cyc);
    do_write(64'h0000_0014, 32'hA000_0002, 4'hF);
    $display("DIAG txn3(write) completed at CYC=%0d", cyc);
    do_read (64'h1000_0014);
    $display("DIAG txn4(read)  completed at CYC=%0d", cyc);

    chk("D_txns_completed_ge4", txn_completed >= 4);
    chk("D_txn2_completed",      txn_completed >= 2);
    chk("D_txn3_completed",      txn_completed >= 3);
    chk("D_b_pulses_ge2",        b_pulses >= 2);
    chk("D_r_pulses_ge2",        r_pulses >= 2);
    chk("D_not_oneshot",         txn_completed >= 4);

    if (fails == 0)
      $display("BB_TEST_END tb_m13_diag PASS passes=%0d fails=%0d txns=%0d", passes, fails, txn_completed);
    else
      $display("BB_TEST_END tb_m13_diag FAIL passes=%0d fails=%0d txns=%0d", passes, fails, txn_completed);
    $finish;
  end

  // Bounded watchdog (short -- a healthy round-trip is tens of cycles).
  initial begin
    repeat (5000) @(posedge clk_hipi);
    $display("DIAG last txn_completed=%0d b_pulses=%0d r_pulses=%0d (watchdog)", txn_completed, b_pulses, r_pulses);
    $display("BB_TEST_END tb_m13_diag FAIL watchdog_timeout");
    $finish;
  end
endmodule
`default_nettype wire
