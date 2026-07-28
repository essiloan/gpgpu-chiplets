// tb_m13_admission_interlock.sv -- catch the M7 replacement mutation.
// Scenario: issue write1; while write1 is outstanding (before its B
// response), drive write2's AW. The single-outstanding admission interlock
// must NOT accept write2's AW while write1 is outstanding.
//
// CLEAN DUT: s_axil_aw_ready stays 0 in MS_INFLIGHT; write1 completes with
//   payload integrity; 1:1 request/response; write2 is rejected until
//   write1's B response arrives and mstate returns to MS_IDLE.
// M7 MUTANT (breaks interlock): s_axil_aw_ready asserts in MS_INFLIGHT;
//   write2's AW is admitted, overwriting write1's aw_addr_r; the next W
//   packs write2 into the mailbox; the m_axil_aw_addr downstream flips to
//   write2's address while write1's response is still pending.
//
// Detection: observe s_axil_aw_ready in any cycle while mstate==MS_INFLIGHT.
// CLEAN DUT: never asserts. M7: asserts at least once.
//
// This is pure-AXI-boundary stimulus: no white-box force/injection.
`timescale 1ns/1ps
`default_nettype none

module tb_m13_admission_interlock;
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

  // Downstream slave: 4-cycle B latency (give write1 time to be INFLIGHT)
  integer b_dly;
  reg b_pending;
  reg aw_seen;
  reg w_seen;
  reg [63:0] m_aw_addr_history [0:15];
  integer m_aw_history_count;

  always @(posedge clk_sys) begin
    if (!rst_sys_n) begin
      m_axil_aw_ready <= 1'b1; m_axil_w_ready <= 1'b1; m_axil_ar_ready <= 1'b1;
      m_axil_b_valid <= 1'b0; m_axil_r_valid <= 1'b0;
      aw_seen <= 1'b0; w_seen <= 1'b0; b_pending <= 1'b0; b_dly <= 0;
      m_aw_history_count <= 0;
    end else begin
      m_axil_aw_ready <= 1'b1;
      m_axil_w_ready  <= 1'b1;
      m_axil_ar_ready <= 1'b1;
      if (m_axil_aw_valid && m_axil_aw_ready) begin
        if (m_aw_history_count < 15) begin
          m_aw_addr_history[m_aw_history_count] <= m_axil_aw_addr;
          m_aw_history_count <= m_aw_history_count + 1;
        end
        aw_seen <= 1'b1;
      end
      if (m_axil_w_valid && m_axil_w_ready) w_seen <= 1'b1;
      if (aw_seen && w_seen && !b_pending) begin
        b_pending <= 1'b1; b_dly <= 4; aw_seen <= 1'b0; w_seen <= 1'b0;
      end
      if (b_pending) begin
        if (b_dly > 0) b_dly <= b_dly - 1;
        else begin m_axil_b_valid <= 1'b1; b_pending <= 1'b0; end
      end
      if (m_axil_b_valid && m_axil_b_ready) m_axil_b_valid <= 1'b0;
    end
  end

  // ----------------- Observer: detect MS_INFLIGHT admission of write2 ----
  // Sticky: was s_axil_aw_ready EVER asserted while mstate==MS_INFLIGHT?
  reg inflight_admitted_2nd_aw = 1'b0;
  reg inflight_was_active = 1'b0;
  integer inflight_awready_asserts = 0;  // # cycles s_axil_aw_ready=1 while INFLIGHT

  always_ff @(posedge clk_hipi) begin
    if (!rst_hipi_n) begin
      inflight_admitted_2nd_aw <= 1'b0;
      inflight_was_active <= 1'b0;
    end else begin
      if (dut.mstate == 2'b10) begin
        inflight_was_active <= 1'b1;
        if (s_axil_aw_ready && s_axil_aw_valid) begin
          inflight_admitted_2nd_aw <= 1'b1;
        end
        if (s_axil_aw_ready) begin
          inflight_awready_asserts <= inflight_awready_asserts + 1;
        end
      end
    end
  end

  integer fails = 0;
  integer passes = 0;
  integer k;
  task automatic chk(input string id, input integer ok);
    begin
      $display("BB_CHECK %s %0d", id, ok);
      if (ok) passes = passes + 1; else fails = fails + 1;
    end
  endtask

  // Race-free write driver: AW/W handshakes via negedge sampling
  task automatic do_write_full(input [63:0] addr, input [31:0] data);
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
      // Wait for B
      while (!s_axil_b_valid) @(negedge clk_hipi);
      @(negedge clk_hipi);
    end
  endtask

  // Drive just AW (no W) -- for the "drive write2's AW while write1 outstanding"
  task automatic drive_aw_only(input [63:0] addr);
    begin
      @(negedge clk_hipi);
      s_axil_aw_addr  = addr;
      s_axil_aw_prot  = 3'b000;
      s_axil_aw_valid = 1'b1;
      // Hold for 8 clk_hipi cycles (sampling negedges), then drop.
      k = 0;
      while (k < 8) begin
        @(negedge clk_hipi);
        k = k + 1;
        // If the DUT asserted aw_ready, the handshake completed.
        if (s_axil_aw_ready) begin
          @(negedge clk_hipi);
          k = 100;  // exit
        end
      end
      s_axil_aw_valid = 1'b0;
    end
  endtask

  initial begin
    $dumpfile("tb_m13_admission_interlock.vcd");
    $dumpvars(0, tb_m13_admission_interlock);
    $display("BB_TEST_BEGIN tb_m13_admission_interlock");

    rst_hipi_n = 1'b0; rst_sys_n = 1'b0;
    repeat (10) @(posedge clk_hipi);
    rst_hipi_n = 1'b1;
    repeat (6)  @(posedge clk_sys);
    rst_sys_n  = 1'b1;
    repeat (30) @(posedge clk_hipi);

    // ---------- Step 1: issue write1 (0xCAFE, data 0xAA) ------------------
    // Use a "fire-and-forget" pattern: AW, W, but DON'T wait for B.
    @(negedge clk_hipi);
    s_axil_aw_addr  = 64'hCAFE;
    s_axil_aw_prot  = 3'b000;
    s_axil_aw_valid = 1'b1;
    while (!s_axil_aw_ready) @(negedge clk_hipi);
    @(negedge clk_hipi);
    s_axil_aw_valid = 1'b0;
    @(negedge clk_hipi);
    s_axil_w_data  = 32'hAAAA_AAAA;
    s_axil_w_strb  = 4'hF;
    s_axil_w_valid = 1'b1;
    while (!s_axil_w_ready) @(negedge clk_hipi);
    @(negedge clk_hipi);
    s_axil_w_valid = 1'b0;
    // write1 is now in MS_INFLIGHT; B response pending (4-cycle slave latency)

    // ---------- Step 2: while INFLIGHT, drive write2's AW -----------------
    // The clean DUT must NOT assert s_axil_aw_ready here. The M7 mutant WILL.
    // Hold write2's AW for ~8 cycles to span the response window.
    @(negedge clk_hipi);  // ensure we're past the issue edge
    s_axil_aw_addr  = 64'hBEEF;
    s_axil_aw_prot  = 3'b000;
    s_axil_aw_valid = 1'b1;
    k = 0;
    while (k < 10 && !s_axil_b_valid) begin
      @(negedge clk_hipi);
      k = k + 1;
    end
    s_axil_aw_valid = 1'b0;

    // Wait for write1's B response
    while (!s_axil_b_valid) @(negedge clk_hipi);
    @(negedge clk_hipi);

    // ---------- Step 3: observe outcomes ---------------------------------
    // CLEAN: inflight_admitted_2nd_aw=0, m_aw_history_count=1, addr=CAFE
    // M7:    inflight_admitted_2nd_aw=1, m_aw_history_count=2 (BEEF overwrote CAFE addr reg)
    chk("S_inflight_was_active",         (inflight_was_active === 1'b1));
    chk("S_no_2nd_aw_admitted_in_inflight", (inflight_admitted_2nd_aw === 1'b0));
    chk("S_only_1_downstream_AW",        (m_aw_history_count <= 1));
    if (m_aw_history_count >= 1) begin
      chk("S_downstream_aw_addr_is_CAFE", (m_aw_addr_history[0] === 64'hCAFE));
    end

    repeat (20) @(posedge clk_hipi);

    if (fails == 0)
      $display("BB_TEST_END tb_m13_admission_interlock PASS passes=%0d fails=%0d", passes, fails);
    else
      $display("BB_TEST_END tb_m13_admission_interlock FAIL passes=%0d fails=%0d", passes, fails);
    $finish;
  end

  initial begin
    repeat (5000) @(posedge clk_hipi);
    $display("BB_TEST_END tb_m13_admission_interlock FAIL watchdog_timeout");
    $finish;
  end
endmodule
`default_nettype wire
