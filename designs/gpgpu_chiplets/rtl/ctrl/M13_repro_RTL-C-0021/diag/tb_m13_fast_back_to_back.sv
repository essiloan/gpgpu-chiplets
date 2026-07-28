// tb_m13_fast_back_to_back.sv -- DYNAMIC test: does the CLEAN M13 DUT drop a
// back-to-back fast txn? Engine-found FPV CEX suggests yes.
//
// Method: drive an aggressive downstream responder (1-cycle B latency) and
// back-to-back writes. Observe m_axil_aw_valid pulses + addresses downstream.
// If the CLEAN DUT drops a txn, fewer than N m_axil_aw_valid pulses are seen
// for N issued s_axil writes.
//
// Expected (if the FPV finding holds):
//   CLEAN DUT: at least one issued write fails to reach m_axil_aw_valid.
//   M5 mutant: every issued write reaches m_axil_aw_valid (data_latch
//     overwrites -- but is then sent).
//
// Compare counts of AWs observed downstream for both DUTs via a single TB
// build per DUT.
`timescale 1ns/1ps
`default_nettype none

module tb_m13_fast_back_to_back;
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

  // Aggressive downstream slave: 1-cycle B latency, immediate ready
  integer b_dly;
  reg b_pending;
  reg aw_seen;
  reg w_seen;
  // Track each AW addr seen downstream
  integer aw_observed_count;
  reg [63:0] aw_observed_addrs [0:31];

  always @(posedge clk_sys) begin
    if (!rst_sys_n) begin
      m_axil_aw_ready <= 1'b1; m_axil_w_ready <= 1'b1; m_axil_ar_ready <= 1'b1;
      m_axil_b_valid <= 1'b0; m_axil_r_valid <= 1'b0;
      aw_seen <= 1'b0; w_seen <= 1'b0; b_pending <= 1'b0; b_dly <= 0;
      aw_observed_count <= 0;
    end else begin
      m_axil_aw_ready <= 1'b1;
      m_axil_w_ready  <= 1'b1;
      m_axil_ar_ready <= 1'b1;
      if (m_axil_aw_valid && m_axil_aw_ready) begin
        if (aw_observed_count < 31) begin
          aw_observed_addrs[aw_observed_count] <= m_axil_aw_addr;
          aw_observed_count <= aw_observed_count + 1;
        end
        aw_seen <= 1'b1;
      end
      if (m_axil_w_valid && m_axil_w_ready) w_seen <= 1'b1;
      if (aw_seen && w_seen && !b_pending) begin
        b_pending <= 1'b1; b_dly <= 1; aw_seen <= 1'b0; w_seen <= 1'b0;
      end
      if (b_pending) begin
        if (b_dly > 0) b_dly <= b_dly - 1;
        else begin m_axil_b_valid <= 1'b1; b_pending <= 1'b0; end
      end
      if (m_axil_b_valid && m_axil_b_ready) m_axil_b_valid <= 1'b0;
    end
  end

  task automatic do_write(input [63:0] addr, input [31:0] data);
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
      s_axil_w_strb  = 4'hF;
      s_axil_w_valid = 1'b1;
      while (!s_axil_w_ready) @(negedge clk_hipi);
      @(negedge clk_hipi);
      s_axil_w_valid = 1'b0;
      // Don't wait for B -- drive next txn immediately after W handshake
    end
  endtask

  integer fails = 0;
  integer passes = 0;
  integer i;
  task automatic chk(input string id, input integer ok);
    begin
      $display("BB_CHECK %s %0d", id, ok);
      if (ok) passes = passes + 1; else fails = fails + 1;
    end
  endtask

  initial begin
    $dumpfile("tb_m13_fast_b2b.vcd");
    $dumpvars(0, tb_m13_fast_back_to_back);
    $display("BB_TEST_BEGIN tb_m13_fast_back_to_back");

    rst_hipi_n = 1'b0; rst_sys_n = 1'b0;
    repeat (10) @(posedge clk_hipi);
    rst_hipi_n = 1'b1;
    repeat (6)  @(posedge clk_sys);
    rst_sys_n  = 1'b1;
    repeat (30) @(posedge clk_hipi);

    // Issue 5 back-to-back writes (different addresses for visibility)
    // Don't wait for B between writes -- race the mailbox round-trip.
    do_write(64'h0001, 32'hA1);
    do_write(64'h0002, 32'hA2);
    do_write(64'h0003, 32'hA3);
    do_write(64'h0004, 32'hA4);
    do_write(64'h0005, 32'hA5);

    // Give the mailboxes time to settle
    repeat (100) @(posedge clk_hipi);
    repeat (50)  @(posedge clk_sys);

    $display("DIAG issued=5 observed_downstream=%0d", aw_observed_count);
    for (i = 0; i < aw_observed_count && i < 8; i = i + 1) begin
      $display("DIAG AW[%0d] addr=%h", i, aw_observed_addrs[i]);
    end

    // KEY CHECK: did all 5 issued writes reach downstream?
    chk("S_all_5_AWs_reached_downstream", (aw_observed_count >= 5));

    if (fails == 0)
      $display("BB_TEST_END tb_m13_fast_back_to_back PASS passes=%0d fails=%0d", passes, fails);
    else
      $display("BB_TEST_END tb_m13_fast_back_to_back FAIL passes=%0d fails=%0d", passes, fails);
    $finish;
  end

  initial begin
    repeat (10000) @(posedge clk_hipi);
    $display("BB_TEST_END tb_m13_fast_back_to_back FAIL watchdog_timeout aw_observed=%0d", aw_observed_count);
    $finish;
  end
endmodule
`default_nettype wire
