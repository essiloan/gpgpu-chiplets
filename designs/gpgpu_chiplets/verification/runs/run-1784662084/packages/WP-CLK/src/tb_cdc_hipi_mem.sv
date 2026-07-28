// tb_cdc_hipi_mem.sv -- WP-CLK TB #3 (M12 hipi_mem_cdc_bridge)
// run-1784662084 / RTL-C-0021
//
// Exercises CDC-03 across the HIPI->MEM 5-channel async FIFO bridge plus
// the drain FSM (drain_count[5:0] >= 6'd32) and first-fault envelope
// (CDC-09, clk_hipi -> M01).
//
// Coverage:
//   - hipi->mem write path (AW+W) preserved bit-for-bit
//   - mem->hipi response path (B) preserved
//   - mem->hipi read-data path (R) preserved
//   - drain_request_i -> DR_DRAIN -> DR_FAULT after threshold
//   - first-fault envelope fires on drain fault (ff_active_q latched)
//   - first-fault payload[151:144] = 8'h05 on drain fault
//
// Verdict markers only. Finite watchdog.
`default_nettype none
`timescale 1ns/1ps

module tb_cdc_hipi_mem;
  localparam realtime T_HIPI = 1.0ns;
  localparam realtime T_MEM  = 1.4ns; // async skew
  localparam integer WATCHDOG_NS = 80000;

  reg clk_hipi, clk_mem;
  reg rst_hipi_n, rst_mem_n;

  // hipi-side slave
  reg  [125:0]  s_axi_aw; reg s_axi_aw_valid; wire s_axi_aw_ready;
  reg  [1177:0] s_axi_w;  reg s_axi_w_valid;  wire s_axi_w_ready;
  wire [34:0]   s_axi_b;  wire s_axi_b_valid; reg s_axi_b_ready;
  reg  [125:0]  s_axi_ar; reg s_axi_ar_valid; wire s_axi_ar_ready;
  wire [1059:0] s_axi_r;  wire s_axi_r_valid;  reg s_axi_r_ready;
  // mem-side master
  wire [125:0]  m_axi_aw; wire m_axi_aw_valid; reg m_axi_aw_ready;
  wire [1177:0] m_axi_w;  wire m_axi_w_valid;  reg m_axi_w_ready;
  reg  [34:0]   m_axi_b;  reg m_axi_b_valid;   wire m_axi_b_ready;
  wire [125:0]  m_axi_ar; wire m_axi_ar_valid; reg m_axi_ar_ready;
  reg  [1059:0] m_axi_r;  reg m_axi_r_valid;   wire m_axi_r_ready;
  // first-fault / epoch / drain
  wire [167:0]  first_fault_evt_payload_o;
  wire          first_fault_evt_valid_o;
  reg           first_fault_evt_ack_i;
  reg  [15:0]   event_epoch_i;
  reg           drain_request_i;

  integer errors, warnings, checks_run;
  realtime t_begin;

  initial clk_hipi = 1'b0; always #(T_HIPI) clk_hipi = ~clk_hipi;
  initial clk_mem  = 1'b0; always #(T_MEM)  clk_mem  = ~clk_mem;

  initial begin
    #WATCHDOG_NS;
    $display("BB_TEST_END verdict=FAIL errors=99 warnings=0 sim_time_fs=%0t", $realtime*1000000);
    $display("BB_CHECK name=watchdog status=FAIL count=1");
    $fatal(1, "WATCHDOG expired");
  end

  hipi_mem_cdc_bridge dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_mem(clk_mem),   .rst_mem_n(rst_mem_n),
    .s_axi_aw(s_axi_aw), .s_axi_aw_valid(s_axi_aw_valid), .s_axi_aw_ready(s_axi_aw_ready),
    .s_axi_w(s_axi_w),   .s_axi_w_valid(s_axi_w_valid),   .s_axi_w_ready(s_axi_w_ready),
    .s_axi_b(s_axi_b),   .s_axi_b_valid(s_axi_b_valid),   .s_axi_b_ready(s_axi_b_ready),
    .s_axi_ar(s_axi_ar), .s_axi_ar_valid(s_axi_ar_valid), .s_axi_ar_ready(s_axi_ar_ready),
    .s_axi_r(s_axi_r),   .s_axi_r_valid(s_axi_r_valid),   .s_axi_r_ready(s_axi_r_ready),
    .m_axi_aw(m_axi_aw), .m_axi_aw_valid(m_axi_aw_valid), .m_axi_aw_ready(m_axi_aw_ready),
    .m_axi_w(m_axi_w),   .m_axi_w_valid(m_axi_w_valid),   .m_axi_w_ready(m_axi_w_ready),
    .m_axi_b(m_axi_b),   .m_axi_b_valid(m_axi_b_valid),   .m_axi_b_ready(m_axi_b_ready),
    .m_axi_ar(m_axi_ar), .m_axi_ar_valid(m_axi_ar_valid), .m_axi_ar_ready(m_axi_ar_ready),
    .m_axi_r(m_axi_r),   .m_axi_r_valid(m_axi_r_valid),   .m_axi_r_ready(m_axi_r_ready),
    .first_fault_evt_payload_o(first_fault_evt_payload_o),
    .first_fault_evt_valid_o(first_fault_evt_valid_o),
    .first_fault_evt_ack_i(first_fault_evt_ack_i),
    .event_epoch_i(event_epoch_i),
    .drain_request_i(drain_request_i)
  );

  wp_clk_m12_sva m12_sva (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .first_fault_evt_valid_o(first_fault_evt_valid_o),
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
      s_axi_aw = 0; s_axi_aw_valid = 0;
      s_axi_w = 0;  s_axi_w_valid = 0; s_axi_b_ready = 1;
      s_axi_ar = 0; s_axi_ar_valid = 0; s_axi_r_ready = 1;
      m_axi_aw_ready = 1; m_axi_w_ready = 1; m_axi_ar_ready = 1;
      m_axi_b = 0; m_axi_b_valid = 0;
      m_axi_r = 0; m_axi_r_valid = 0;
      first_fault_evt_ack_i = 0; event_epoch_i = 16'hABCD; drain_request_i = 0;
    end
  endtask

  task do_reset;
    begin
      rst_hipi_n = 0; rst_mem_n = 0; idle;
      repeat (8) @(posedge clk_hipi);
      rst_hipi_n = 1;
      repeat (8) @(posedge clk_mem);
      rst_mem_n = 1;
      repeat (8) @(posedge clk_hipi);
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-HCM-001: AW+W hipi->mem round-trip (bit preservation across 1178-bit W)
  // ---------------------------------------------------------------------------
  task t_hcm_001;
    reg [125:0] aw; reg [1177:0] w;
    integer guard;
    begin
      bb_test_begin("T-HCM-001");
      do_reset;
      aw = {4{32'h01234567}};  // 128-bit constant; upper 2 bits truncated to fit 126-bit reg
      w  = {4{128'hF00F_F00F_F00F_F00F_F00F_F00F_F00F_F00F}};
      // set bit 1152 of w to mimic wlast in the contract packing
      @(posedge clk_hipi);
      s_axi_aw = aw; s_axi_aw_valid = 1;
      guard = 0; while (!s_axi_aw_ready && guard < 200) begin @(posedge clk_hipi); guard = guard + 1; end
      @(posedge clk_hipi); s_axi_aw_valid = 0;
      @(posedge clk_hipi);
      s_axi_w = w; s_axi_w_valid = 1;
      guard = 0; while (!s_axi_w_ready && guard < 200) begin @(posedge clk_hipi); guard = guard + 1; end
      @(posedge clk_hipi); s_axi_w_valid = 0;
      guard = 0; while (!m_axi_aw_valid && guard < 400) begin @(posedge clk_mem); guard = guard + 1; end
      bb_check("aw_preserved", m_axi_aw === aw);
      guard = 0; while (!m_axi_w_valid && guard < 400) begin @(posedge clk_mem); guard = guard + 1; end
      bb_check("w_preserved",  m_axi_w === w);
      bb_test_end("T-HCM-001");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-HCM-002: B response mem->hipi round-trip
  // ---------------------------------------------------------------------------
  task t_hcm_002;
    reg [34:0] b;
    integer guard;
    begin
      bb_test_begin("T-HCM-002");
      do_reset;
      b = 35'h5_A5A5_5A5A;
      @(posedge clk_mem);
      m_axi_b = b; m_axi_b_valid = 1;
      guard = 0; while (!m_axi_b_ready && guard < 200) begin @(posedge clk_mem); guard = guard + 1; end
      @(posedge clk_mem); m_axi_b_valid = 0;
      guard = 0; while (!s_axi_b_valid && guard < 400) begin @(posedge clk_hipi); guard = guard + 1; end
      bb_check("b_preserved", s_axi_b === b);
      bb_test_end("T-HCM-002");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-HCM-003: R response mem->hipi round-trip (1060-bit)
  // ---------------------------------------------------------------------------
  task t_hcm_003;
    reg [1059:0] r;
    integer guard;
    begin
      bb_test_begin("T-HCM-003");
      do_reset;
      r = {{16{64'h0BAD_F00D_0BAD_F00D}}, 36'h0};
      @(posedge clk_mem);
      m_axi_r = r; m_axi_r_valid = 1;
      guard = 0; while (!m_axi_r_ready && guard < 200) begin @(posedge clk_mem); guard = guard + 1; end
      @(posedge clk_mem); m_axi_r_valid = 0;
      guard = 0; while (!s_axi_r_valid && guard < 400) begin @(posedge clk_hipi); guard = guard + 1; end
      bb_check("r_preserved", s_axi_r === r);
      bb_test_end("T-HCM-003");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-HCM-004: drain_request -> DR_FAULT after >=32 cycles; first-fault fires
  //            Hold mem-side ready=0 so FIFOs never drain (forces drain timeout)
  // ---------------------------------------------------------------------------
  task t_hcm_004;
    integer guard;
    begin
      bb_test_begin("T-HCM-004");
      do_reset;
      // Block mem-side poppers so hipi->mem push FIFOs stay non-empty
      m_axi_aw_ready = 0; m_axi_w_ready = 0; m_axi_ar_ready = 0;
      // Prime a push into AW+W so drain_complete stays 0
      @(posedge clk_hipi);
      s_axi_aw = 126'hAB; s_axi_aw_valid = 1;
      guard = 0; while (!s_axi_aw_ready && guard < 50) begin @(posedge clk_hipi); guard = guard + 1; end
      @(posedge clk_hipi); s_axi_aw_valid = 0;
      // Now assert drain
      @(posedge clk_hipi);
      drain_request_i = 1;
      // Wait for drain FSM to time out: threshold >=32 cycles; give generous margin
      repeat (60) @(posedge clk_hipi);
      drain_request_i = 0;
      bb_check("first_fault_valid_fired", first_fault_evt_valid_o === 1'b1);
      // payload[151:144] == 0x05 means drain-fault code per RTL
      bb_check("first_fault_code_is_drain", first_fault_evt_payload_o[151:144] === 8'h05);
      // epoch field reflects event_epoch_i
      bb_check("first_fault_epoch_reflected", first_fault_evt_payload_o[167:152] === event_epoch_i);
      // ack clears the active latch
      @(posedge clk_hipi); first_fault_evt_ack_i = 1;
      repeat (3) @(posedge clk_hipi); first_fault_evt_ack_i = 0;
      repeat (3) @(posedge clk_hipi);
      bb_check("first_fault_cleared_on_ack", first_fault_evt_valid_o === 1'b0);
      bb_test_end("T-HCM-004");
    end
  endtask

  integer total_errors;
  initial begin
    total_errors = 0;
    t_hcm_001; total_errors = total_errors + errors;
    t_hcm_002; total_errors = total_errors + errors;
    t_hcm_003; total_errors = total_errors + errors;
    t_hcm_004; total_errors = total_errors + errors;
    if (total_errors == 0) $display("BB_PACKAGE verdict=PASS tests=4 errors=0");
    else                    $display("BB_PACKAGE verdict=FAIL tests=4 errors=%0d", total_errors);
    $display("VERILATOR_RUN_COMPLETE");
    if (total_errors == 0) $display("exit:0");
    else                         $display("exit:1");
    $finish;
  end
endmodule
`default_nettype wire
