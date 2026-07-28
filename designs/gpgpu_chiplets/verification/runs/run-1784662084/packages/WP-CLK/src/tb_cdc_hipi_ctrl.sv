// tb_cdc_hipi_ctrl.sv -- WP-CLK TB #4 (M13 hipi_ctrl_cdc_bridge)
// run-1784662084 / RTL-C-0021
//
// Exercises CDC-04 (toggle-based req/ack mailboxes) between clk_hipi and clk_sys
// for the in-band AXI4-Lite control path.
//
// Coverage:
//   - Write transaction (AW+W) -> mailbox -> m_axil master (clk_sys)
//   - Read transaction (AR) -> mailbox -> m_axil master (clk_sys)
//   - Response (B/R) returned via rsp mailbox (clk_sys -> clk_hipi)
//   - drain_abort_count saturates to FATAL when no dst_ack arrives (C3F invariant)
//   - first_fault_evt_payload_o fires on drain abort (leg 5, code 0xEF)
//   - link_event bit (8-bit pulse-stretch + 2FF sync) crosses
//   - link_status_snapshot captured on link_event_o
//
// Verdict markers only. Finite watchdog.
`default_nettype none
`timescale 1ns/1ps

module tb_cdc_hipi_ctrl;
  localparam realtime T_HIPI = 1.0ns;
  localparam realtime T_SYS  = 1.6ns; // async skew
  localparam integer WATCHDOG_NS = 80000;

  reg clk_hipi, clk_sys;
  reg rst_hipi_n, rst_sys_n;

  // slave (hipi)
  reg  [63:0] s_axil_aw_addr; reg [2:0] s_axil_aw_prot; reg s_axil_aw_valid; wire s_axil_aw_ready;
  reg  [31:0] s_axil_w_data;  reg [3:0] s_axil_w_strb;  reg s_axil_w_valid;  wire s_axil_w_ready;
  wire [1:0]  s_axil_b_resp;  wire s_axil_b_valid;      reg s_axil_b_ready;
  reg  [63:0] s_axil_ar_addr; reg [2:0] s_axil_ar_prot; reg s_axil_ar_valid; wire s_axil_ar_ready;
  wire [31:0] s_axil_r_data;  wire [1:0] s_axil_r_resp; wire s_axil_r_valid; reg s_axil_r_ready;
  // master (sys)
  wire [63:0] m_axil_aw_addr; wire [2:0] m_axil_aw_prot; wire m_axil_aw_valid; reg m_axil_aw_ready;
  wire [31:0] m_axil_w_data;  wire [3:0] m_axil_w_strb;  wire m_axil_w_valid;  reg m_axil_w_ready;
  reg  [1:0]  m_axil_b_resp;  reg m_axil_b_valid;        wire m_axil_b_ready;
  wire [63:0] m_axil_ar_addr; wire [2:0] m_axil_ar_prot; wire m_axil_ar_valid; reg m_axil_ar_ready;
  reg  [31:0] m_axil_r_data;  reg [1:0] m_axil_r_resp;   reg m_axil_r_valid;   wire m_axil_r_ready;
  // sideband
  reg  [7:0]  link_event_i; wire [7:0] link_event_o;
  reg  [63:0] link_status_snapshot_i; wire [63:0] link_status_snapshot_o;
  reg  [15:0] event_epoch_i;
  wire [167:0] first_fault_evt_payload_o;

  // Sticky monitor: capture first-fault payload the moment the code byte goes
  // non-zero (M13 emits a 1-cycle pulse; sampling in one place misses it).
  reg [167:0] ff_seen_payload;
  reg         ff_seen;
  always @(posedge clk_hipi) begin
    if (!rst_hipi_n) begin
      ff_seen_payload <= 168'h0;
      ff_seen         <= 1'b0;
    end else if (!ff_seen && first_fault_evt_payload_o[119:112] !== 8'h00) begin
      ff_seen_payload <= first_fault_evt_payload_o;
      ff_seen         <= 1'b1;
    end
  end

  // Sticky monitor: capture link_event_o on first propagation
  reg [7:0] le_seen;
  always @(posedge clk_sys) begin
    if (!rst_sys_n) le_seen <= 8'h00;
    else            le_seen <= le_seen | link_event_o;
  end

  integer errors, warnings, checks_run;
  realtime t_begin;

  initial clk_hipi = 1'b0; always #(T_HIPI) clk_hipi = ~clk_hipi;
  initial clk_sys  = 1'b0; always #(T_SYS)  clk_sys  = ~clk_sys;

  initial begin
    #WATCHDOG_NS;
    $display("BB_TEST_END verdict=FAIL errors=99 warnings=0 sim_time_fs=%0t", $realtime*1000000);
    $display("BB_CHECK name=watchdog status=FAIL count=1");
    $fatal(1, "WATCHDOG expired");
  end

  hipi_ctrl_cdc_bridge dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_sys(clk_sys),   .rst_sys_n(rst_sys_n),
    .s_axil_aw_addr(s_axil_aw_addr), .s_axil_aw_prot(s_axil_aw_prot),
    .s_axil_aw_valid(s_axil_aw_valid), .s_axil_aw_ready(s_axil_aw_ready),
    .s_axil_w_data(s_axil_w_data), .s_axil_w_strb(s_axil_w_strb),
    .s_axil_w_valid(s_axil_w_valid), .s_axil_w_ready(s_axil_w_ready),
    .s_axil_b_resp(s_axil_b_resp), .s_axil_b_valid(s_axil_b_valid), .s_axil_b_ready(s_axil_b_ready),
    .s_axil_ar_addr(s_axil_ar_addr), .s_axil_ar_prot(s_axil_ar_prot),
    .s_axil_ar_valid(s_axil_ar_valid), .s_axil_ar_ready(s_axil_ar_ready),
    .s_axil_r_data(s_axil_r_data), .s_axil_r_resp(s_axil_r_resp),
    .s_axil_r_valid(s_axil_r_valid), .s_axil_r_ready(s_axil_r_ready),
    .m_axil_aw_addr(m_axil_aw_addr), .m_axil_aw_prot(m_axil_aw_prot),
    .m_axil_aw_valid(m_axil_aw_valid), .m_axil_aw_ready(m_axil_aw_ready),
    .m_axil_w_data(m_axil_w_data), .m_axil_w_strb(m_axil_w_strb),
    .m_axil_w_valid(m_axil_w_valid), .m_axil_w_ready(m_axil_w_ready),
    .m_axil_b_resp(m_axil_b_resp), .m_axil_b_valid(m_axil_b_valid), .m_axil_b_ready(m_axil_b_ready),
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

  wp_clk_m13_sva m13_sva (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .first_fault_evt_payload_o(first_fault_evt_payload_o)
  );

  // ---------- markers ----------
  task bb_test_begin(input [255*8-1:0] test_id);
    begin
      errors = 0; warnings = 0; checks_run = 0; t_begin = $realtime;
      $display("BB_TEST_BEGIN test_id=%0s seed=0 candidate=RTL-C-0021 run_tag=run-1784662084 package_id=WP-CLK", test_id);
    end
  endtask
  task bb_check(input [255*8-1:0] name, input pass);
    begin
      checks_run = checks_run + 1;
      if (pass === 1'b1) $display("BB_CHECK name=%0s status=PASS count=1", name);
      else begin errors = errors + 1; $display("BB_CHECK name=%0s status=FAIL count=1", name); end
    end
  endtask
  task bb_test_end(input [255*8-1:0] test_id);
    reg [255*8-1:0] verdict;
    begin
      verdict = (errors == 0) ? "PASS" : "FAIL";
      $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0t test_id=%0s",
               verdict, errors, warnings, ($realtime - t_begin)*1000000, test_id);
    end
  endtask

  task idle;
    begin
      s_axil_aw_addr = 0; s_axil_aw_prot = 0; s_axil_aw_valid = 0;
      s_axil_w_data = 0; s_axil_w_strb = 0; s_axil_w_valid = 0; s_axil_b_ready = 1;
      s_axil_ar_addr = 0; s_axil_ar_prot = 0; s_axil_ar_valid = 0; s_axil_r_ready = 1;
      m_axil_aw_ready = 0; m_axil_w_ready = 0; m_axil_ar_ready = 0;
      m_axil_b_resp = 0; m_axil_b_valid = 0;
      m_axil_r_data = 0; m_axil_r_resp = 0; m_axil_r_valid = 0;
      link_event_i = 0; link_status_snapshot_i = 64'h0; event_epoch_i = 16'h0001;
    end
  endtask

  task do_reset;
    begin
      rst_hipi_n = 0; rst_sys_n = 0; idle;
      repeat (8) @(posedge clk_hipi);
      rst_hipi_n = 1;
      repeat (8) @(posedge clk_sys);
      rst_sys_n = 1;
      repeat (8) @(posedge clk_hipi);
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-HCC-001: Write transaction end-to-end (AW+W via mailbox, B response)
  // ---------------------------------------------------------------------------
  task t_hcc_001;
    reg [63:0] aw; reg [2:0] prot; reg [31:0] wdata; reg [3:0] wstrb;
    integer guard;
    begin
      bb_test_begin("T-HCC-001");
      do_reset;
      aw = 64'h0000_0000_DEAD_BEEF; prot = 3'b000; wdata = 32'hCAFE_F00D; wstrb = 4'hF;
      m_axil_aw_ready = 1; m_axil_w_ready = 1;
      @(posedge clk_hipi);
      s_axil_aw_addr = aw; s_axil_aw_prot = prot; s_axil_aw_valid = 1;
      guard = 0; while (!s_axil_aw_ready && guard < 100) begin @(posedge clk_hipi); guard = guard + 1; end
      @(posedge clk_hipi); s_axil_aw_valid = 0;
      @(posedge clk_hipi);
      s_axil_w_data = wdata; s_axil_w_strb = wstrb; s_axil_w_valid = 1;
      guard = 0; while (!s_axil_w_ready && guard < 100) begin @(posedge clk_hipi); guard = guard + 1; end
      @(posedge clk_hipi); s_axil_w_valid = 0;
      // Mailbox crosses to clk_sys; master should assert AW+W
      guard = 0; while (!m_axil_aw_valid && guard < 400) begin @(posedge clk_sys); guard = guard + 1; end
      bb_check("m_aw_valid",       m_axil_aw_valid === 1'b1);
      bb_check("m_aw_addr_eq",     m_axil_aw_addr === aw);
      bb_check("m_aw_prot_eq",     m_axil_aw_prot === prot);
      guard = 0; while (!m_axil_w_valid && guard < 400) begin @(posedge clk_sys); guard = guard + 1; end
      bb_check("m_w_valid",        m_axil_w_valid === 1'b1);
      bb_check("m_w_data_eq",      m_axil_w_data === wdata);
      bb_check("m_w_strb_eq",      m_axil_w_strb === wstrb);
      // Respond with B
      @(posedge clk_sys);
      m_axil_b_resp = 2'b00; m_axil_b_valid = 1;
      guard = 0; while (!m_axil_b_ready && guard < 100) begin @(posedge clk_sys); guard = guard + 1; end
      @(posedge clk_sys); m_axil_b_valid = 0;
      // B crosses back to clk_hipi
      guard = 0; while (!s_axil_b_valid && guard < 400) begin @(posedge clk_hipi); guard = guard + 1; end
      bb_check("s_b_valid", s_axil_b_valid === 1'b1);
      bb_check("s_b_resp_eq", s_axil_b_resp === 2'b00);
      bb_test_end("T-HCC-001");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-HCC-002: Read transaction (AR -> R)
  // ---------------------------------------------------------------------------
  task t_hcc_002;
    reg [63:0] ar; reg [2:0] prot;
    reg [31:0] rdata;
    integer guard;
    begin
      bb_test_begin("T-HCC-002");
      do_reset;
      ar = 64'h0000_0000_BEEF_CAFE; prot = 3'b001;
      m_axil_ar_ready = 1;
      @(posedge clk_hipi);
      s_axil_ar_addr = ar; s_axil_ar_prot = prot; s_axil_ar_valid = 1;
      guard = 0; while (!s_axil_ar_ready && guard < 100) begin @(posedge clk_hipi); guard = guard + 1; end
      @(posedge clk_hipi); s_axil_ar_valid = 0;
      guard = 0; while (!m_axil_ar_valid && guard < 400) begin @(posedge clk_sys); guard = guard + 1; end
      bb_check("m_ar_valid", m_axil_ar_valid === 1'b1);
      bb_check("m_ar_addr_eq", m_axil_ar_addr === ar);
      // mem-side responds with R
      rdata = 32'h5A5A_5A5A;
      @(posedge clk_sys);
      m_axil_r_data = rdata; m_axil_r_resp = 2'b00; m_axil_r_valid = 1;
      guard = 0; while (!m_axil_r_ready && guard < 100) begin @(posedge clk_sys); guard = guard + 1; end
      @(posedge clk_sys); m_axil_r_valid = 0;
      guard = 0; while (!s_axil_r_valid && guard < 400) begin @(posedge clk_hipi); guard = guard + 1; end
      bb_check("s_r_valid", s_axil_r_valid === 1'b1);
      bb_check("s_r_data_eq", s_axil_r_data === rdata);
      bb_test_end("T-HCC-002");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-HCC-003: drain_abort_count FATAL -> first-fault envelope fires
  //            Hold dst_ack LOW (no master handshake) so the mailbox stays INFLIGHT
  // ---------------------------------------------------------------------------
  task t_hcc_003;
    integer guard;
    reg [7:0] code_seen;
    begin
      bb_test_begin("T-HCC-003");
      do_reset;
      // No one will accept the AW/W request on the master side
      m_axil_aw_ready = 0; m_axil_w_ready = 0; m_axil_ar_ready = 0;
      m_axil_b_valid = 0; m_axil_r_valid = 0;
      @(posedge clk_hipi);
      s_axil_aw_addr = 64'h1234; s_axil_aw_prot = 0; s_axil_aw_valid = 1;
      guard = 0; while (!s_axil_aw_ready && guard < 100) begin @(posedge clk_hipi); guard = guard + 1; end
      @(posedge clk_hipi); s_axil_aw_valid = 0;
      @(posedge clk_hipi);
      s_axil_w_data = 32'hAAAA_AAAA; s_axil_w_strb = 4'hF; s_axil_w_valid = 1;
      guard = 0; while (!s_axil_w_ready && guard < 100) begin @(posedge clk_hipi); guard = guard + 1; end
      @(posedge clk_hipi); s_axil_w_valid = 0;
      // Now wait for drain_abort to saturate (>=32 clk_hipi cycles)
      repeat (60) @(posedge clk_hipi);
      // M13 emits a 1-cycle first-fault pulse; sticky monitor captured it
      code_seen = ff_seen_payload[119:112];
      bb_check("first_fault_code_is_ef", code_seen === 8'hEF);
      bb_check("first_fault_epoch_reflected",
               ff_seen_payload[167:152] === event_epoch_i);
      bb_test_end("T-HCC-003");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-HCC-004: link_event pulse-stretch + 2FF sync (8 bits, indep)
  //            link_status_snapshot captured when link_event_o is high
  // ---------------------------------------------------------------------------
  task t_hcc_004;
    integer guard;
    reg [63:0] snap;
    begin
      bb_test_begin("T-HCC-004");
      do_reset;
      snap = 64'hDEAD_BEEF_FACE_CAFE;
      link_status_snapshot_i = snap;
      // Pulse bit 0 of link_event_i for one clk_hipi cycle
      @(posedge clk_hipi);
      link_event_i[0] = 1;
      @(posedge clk_hipi);
      link_event_i[0] = 0;
      // Allow stretch + 2FF to propagate
      repeat (10) @(posedge clk_sys);
      bb_check("link_event_o_bit0_propagates", le_seen[0] === 1'b1);
      bb_check("link_status_snap_captured",    link_status_snapshot_o === snap);
      bb_test_end("T-HCC-004");
    end
  endtask

  integer total_errors;
  initial begin
    total_errors = 0;
    t_hcc_001; total_errors = total_errors + errors;
    t_hcc_002; total_errors = total_errors + errors;
    t_hcc_003; total_errors = total_errors + errors;
    t_hcc_004; total_errors = total_errors + errors;
    if (total_errors == 0) $display("BB_PACKAGE verdict=PASS tests=4 errors=0");
    else                    $display("BB_PACKAGE verdict=FAIL tests=4 errors=%0d", total_errors);
    $display("VERILATOR_RUN_COMPLETE");
    if (total_errors == 0) $display("exit:0");
    else                         $display("exit:1");
    $finish;
  end
endmodule
`default_nettype wire
