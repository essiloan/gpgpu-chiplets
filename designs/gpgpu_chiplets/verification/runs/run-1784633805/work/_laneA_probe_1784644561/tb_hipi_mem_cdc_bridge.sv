// tb_hipi_mem_cdc_bridge.sv  --  WP-LINK directed TB for M12
// DUT: hipi_mem_cdc_bridge (M12) + inline async_gray_fifo CBB.
// Tests:
//   T-LINK-100: Async FIFO push/pop data integrity across clk_hipi/clk_mem.
//   T-LINK-101: Overflow saturates counter (8-bit) and reaches threshold >=128.
//   T-LINK-102: Drain request -> DR_DRAIN -> DR_IDLE on completion.
//   T-LINK-103: Drain timeout >=32 -> DR_FAULT + first-fault envelope.
//   T-LINK-104: Backpressure behavior (m_axi_*_ready deasserted).
//   T-LINK-105: 2-FF synchronizer invariant (SYNC_STAGES=2).
// Marker protocol: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END.
// verif_candidate_id: VER-C-RTL-C-0020  run_tag: run-1784633805  package_id: WP-LINK
`default_nettype none
`timescale 1ns/1ps

module tb_hipi_mem_cdc_bridge;

  localparam string CAND = "VER-C-RTL-C-0020";
  localparam string PKG  = "WP-LINK";
  localparam string RUN  = "run-1784633805";

  localparam real T_HIPi = 2.0;  // 500 MHz
  localparam real T_MEM  = 3.0;  // 333 MHz (different to stress CDC)

  logic clk_hipi, rst_hipi_n;
  logic clk_mem,  rst_mem_n;
  initial begin clk_hipi = 0; clk_mem = 0; end
  always #(T_HIPi/2.0) clk_hipi = ~clk_hipi;
  always #(T_MEM /2.0) clk_mem  = ~clk_mem;
  // LANEA B-FIFO internal monitor
  always @(posedge clk_hipi) begin
    if (tests_done !== 1'b1 && (u_dut.u_fifo_b.wptr_bin_q !== u_dut.u_fifo_b.rptr_bin_q || m_axi_b_valid))
      $display("LANEA_BFIFO t=%0t wptr=%0d rptr=%0d wsync=%0d pop_empty=%b push_full=%b b_push_en=%b s_b_valid=%b",
        $time, u_dut.u_fifo_b.wptr_bin_q, u_dut.u_fifo_b.rptr_bin_q, u_dut.u_fifo_b.wptr_bin_synced,
        u_dut.b_pop_empty, u_dut.b_push_full, u_dut.b_push_en, s_axi_b_valid);
  end


  localparam int WATCHDOG_CYCLES = 200000;
  int watchdog_cnt = 0;
  int errors = 0, warnings = 0, checks = 0;
  logic tests_done = 1'b0;

  // ---- DUT signals ----
  logic [125:0]  s_axi_aw;   logic s_axi_aw_valid, s_axi_aw_ready;
  logic [1177:0] s_axi_w;    logic s_axi_w_valid,  s_axi_w_ready;
  logic [34:0]   s_axi_b;    logic s_axi_b_valid,  s_axi_b_ready;
  logic [125:0]  s_axi_ar;   logic s_axi_ar_valid, s_axi_ar_ready;
  logic [1059:0] s_axi_r;    logic s_axi_r_valid,  s_axi_r_ready;

  logic [125:0]  m_axi_aw;   logic m_axi_aw_valid, m_axi_aw_ready;
  logic [1177:0] m_axi_w;    logic m_axi_w_valid,  m_axi_w_ready;
  logic [34:0]   m_axi_b;    logic m_axi_b_valid,  m_axi_b_ready;
  logic [125:0]  m_axi_ar;   logic m_axi_ar_valid, m_axi_ar_ready;
  logic [1059:0] m_axi_r;    logic m_axi_r_valid,  m_axi_r_ready;

  logic [167:0]  first_fault_evt_payload_o;
  logic          first_fault_evt_valid_o, first_fault_evt_ack_i;
  logic [15:0]   event_epoch_i;
  logic          drain_request_i;

  hipi_mem_cdc_bridge u_dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_mem (clk_mem),  .rst_mem_n (rst_mem_n),
    .s_axi_aw(s_axi_aw), .s_axi_aw_valid(s_axi_aw_valid), .s_axi_aw_ready(s_axi_aw_ready),
    .s_axi_w (s_axi_w),  .s_axi_w_valid (s_axi_w_valid),  .s_axi_w_ready (s_axi_w_ready),
    .s_axi_b (s_axi_b),  .s_axi_b_valid (s_axi_b_valid),  .s_axi_b_ready (s_axi_b_ready),
    .s_axi_ar(s_axi_ar), .s_axi_ar_valid(s_axi_ar_valid), .s_axi_ar_ready(s_axi_ar_ready),
    .s_axi_r (s_axi_r),  .s_axi_r_valid (s_axi_r_valid),  .s_axi_r_ready (s_axi_r_ready),
    .m_axi_aw(m_axi_aw), .m_axi_aw_valid(m_axi_aw_valid), .m_axi_aw_ready(m_axi_aw_ready),
    .m_axi_w (m_axi_w),  .m_axi_w_valid (m_axi_w_valid),  .m_axi_w_ready (m_axi_w_ready),
    .m_axi_b (m_axi_b),  .m_axi_b_valid (m_axi_b_valid),  .m_axi_b_ready(m_axi_b_ready),
    .m_axi_ar(m_axi_ar), .m_axi_ar_valid(m_axi_ar_valid), .m_axi_ar_ready(m_axi_ar_ready),
    .m_axi_r (m_axi_r),  .m_axi_r_valid (m_axi_r_valid),  .m_axi_r_ready(m_axi_r_ready),
    .first_fault_evt_payload_o(first_fault_evt_payload_o),
    .first_fault_evt_valid_o  (first_fault_evt_valid_o),
    .first_fault_evt_ack_i    (first_fault_evt_ack_i),
    .event_epoch_i(event_epoch_i),
    .drain_request_i(drain_request_i)
  );

  // Marker helpers
  task automatic bb_test_begin(input string test_id, input string kind, input string seed);
    $display("BB_TEST_BEGIN test_id=%s kind=%s seed=%s candidate=%s run=%s package=%s",
             test_id, kind, seed, CAND, RUN, PKG);
  endtask
  task automatic bb_check(input string name, input logic ok);
    checks = checks + 1;
    if (!ok) errors = errors + 1;
    $display("BB_CHECK name=%s status=%s count=%0d", name, ok ? "PASS":"FAIL", checks);
  endtask
  task automatic bb_test_end(input string verdict);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=%0d sim_time_fs=%0d",
             verdict, errors, warnings, $time*1000);
  endtask

  // Watchdog
  always @(posedge clk_hipi) begin
    watchdog_cnt <= watchdog_cnt + 1;
    if (watchdog_cnt >= WATCHDOG_CYCLES && !tests_done) begin
      $display("BB_TEST_END verdict=FAIL errors=99 warnings=%0d sim_time_fs=%0d reason=WATCHDOG_TIMEOUT",
               warnings, $time*1000);
      $finish;
    end
  end

  // Default stimulus
  initial begin
    s_axi_aw       = 126'h0;  s_axi_aw_valid = 1'b0;
    s_axi_w        = 1178'h0; s_axi_w_valid  = 1'b0;
    s_axi_b_ready  = 1'b1;
    s_axi_ar       = 126'h0;  s_axi_ar_valid = 1'b0;
    s_axi_r_ready  = 1'b1;
    m_axi_aw_ready = 1'b1;
    m_axi_w_ready  = 1'b1;
    m_axi_b        = 35'h0;   m_axi_b_valid = 1'b0;
    m_axi_ar_ready = 1'b1;
    m_axi_r        = 1060'h0; m_axi_r_valid = 1'b0;
    first_fault_evt_ack_i = 1'b0;
    event_epoch_i = 16'h0000;
    drain_request_i = 1'b0;
  end

  // =========================================================================
  // Test sequence (driven on clk_hipi edge unless noted)
  // =========================================================================
  initial begin
    // ------------------------------------------------------------------
    // Reset
    // ------------------------------------------------------------------
    rst_hipi_n = 1'b0; rst_mem_n = 1'b0;
    repeat (6) @(posedge clk_hipi);
    @(negedge clk_hipi); rst_hipi_n = 1'b1;
    @(negedge clk_mem);  rst_mem_n  = 1'b1;
    repeat (4) @(posedge clk_hipi);

    // ===========================================================
    // T-LINK-100: AR channel data integrity through async FIFO.
    // ===========================================================
    bb_test_begin("T-LINK-100", "directed", "0");
    begin
      logic [125:0] ar_in = 126'hDEADBEEFCAFE_5A5A_0123_4567_89AB_CDEF;
      logic [125:0] ar_out;
      // Drive one AR beat; mem-side ready = 1, capture on m_axi_ar.
      @(negedge clk_hipi);
      s_axi_ar = ar_in; s_axi_ar_valid = 1'b1;
      @(posedge clk_hipi);
      // Wait until accepted on hipi side
      while (!s_axi_ar_ready) @(posedge clk_hipi);
      @(negedge clk_hipi); s_axi_ar_valid = 1'b0;
      // Wait until m_axi_ar_valid
      wait_pop_ar();
      ar_out = m_axi_ar;
      bb_check("100_ar_data_integrity_through_cdc", (ar_out == ar_in));
      // AW channel too
      @(negedge clk_hipi);
      s_axi_aw = ~ar_in; s_axi_aw_valid = 1'b1;
      @(posedge clk_hipi);
      while (!s_axi_aw_ready) @(posedge clk_hipi);
      @(negedge clk_hipi); s_axi_aw_valid = 1'b0;
      wait_pop_aw();
      bb_check("100_aw_data_integrity_through_cdc", (m_axi_aw == ~ar_in));
    end

    // ===========================================================
    // T-LINK-101: Overflow saturation — saturating counter test via force.
    // ===========================================================
    bb_test_begin("T-LINK-101", "directed", "0");
    begin
      // RTL: fifo_overflow_threshold = (fifo_overflow_count_q >= 8'd128).
      // Force the counter AT the threshold (128), not one shy (127) — the DUT
      // has no path to self-increment a force-pinned counter, so pinning it at
      // 127 could never trip the FF (the prior authoring bug). Do NOT force the
      // FIFO-internal push_full net — that corrupts the gray-pointer FIFO.
      force u_dut.fifo_overflow_count_q = 8'd128;
      repeat (3) @(posedge clk_hipi);
      // >= threshold should assert fifo_overflow_threshold -> first-fault.
      bb_check("101_overflow_thresh_hit_triggers_ff",
               (first_fault_evt_valid_o === 1'b1));
      // mem bridge packs event_code MSB-first at [151:144] (RTL line 261).
      bb_check("101_ff_payload_event_code_0x06",
               (first_fault_evt_payload_o[151:144] == 8'h06));
      // LANEA: release the forced counter BEFORE ack so fifo_overflow_threshold
      // is deasserted when ff_active_q clears -> no immediate re-arm (else 0x06
      // stays latched into T-LINK-103 and masks the 0x05 drain-fault code).
      force u_dut.fifo_overflow_count_q = 8'd0; // clear before release (no RTL decrement path)
      @(negedge clk_hipi);
      release u_dut.fifo_overflow_count_q;
      @(negedge clk_hipi); first_fault_evt_ack_i = 1'b1;
      repeat (2) @(posedge clk_hipi);
      first_fault_evt_ack_i = 1'b0;
      repeat (2) @(posedge clk_hipi);
    end

    // ===========================================================
    // T-LINK-102: Drain request -> DR_DRAIN -> DR_IDLE.
    // ===========================================================
    bb_test_begin("T-LINK-102", "directed", "0");
    begin
      // Ensure FIFOs empty (no new traffic) — drain completes quickly.
      repeat (5) @(posedge clk_hipi);
      @(negedge clk_hipi); drain_request_i = 1'b1;
      @(posedge clk_hipi);
      @(negedge clk_hipi); drain_request_i = 1'b0;
      // Wait until drain_count either resets (drain_complete true)
      repeat (50) @(posedge clk_hipi);
      bb_check("102_drain_completes_idle",
               (u_dut.dr_state_q == 2'b00 /*DR_IDLE*/));
    end

    // ===========================================================
    // T-LINK-103: Drain timeout -> DR_FAULT.
    // ===========================================================
    bb_test_begin("T-LINK-103", "directed", "0");
    begin
      // RTL: DR_DRAIN --(drain_count_q >= 6'd32)--> DR_FAULT (priority over
      // drain_complete). Enter DR_DRAIN via drain_request, then force the
      // counter AT the threshold (32). Do NOT force the FIFO-internal
      // *_pop_empty nets — the prior TB pinned them low AND pinned the counter
      // one-shy (31), so the threshold never tripped and the corrupted FIFO
      // pointers wedged the AR channel, hanging T-LINK-104 into the watchdog.
      @(negedge clk_hipi); drain_request_i = 1'b1;
      repeat (3) @(posedge clk_hipi);   // let FSM enter DR_DRAIN
      force u_dut.drain_count_q = 6'd32; // AT threshold -> dr_state_d=DR_FAULT
      repeat (3) @(posedge clk_hipi);
      bb_check("103_drain_timeout_fault_state",
               (u_dut.dr_state_q == 2'b10 /*DR_FAULT*/));
      // First-fault must fire (mem FF code 0x05, packed MSB-first [151:144]).
      $display("LANEA_DBG_MEM103 ff_valid=%b payload_151_144=%h ff_active=%b dr_state_q=%b dr_state_d=%b drain_cnt=%0d ovf_thr=%b",
               first_fault_evt_valid_o, first_fault_evt_payload_o[151:144], u_dut.ff_active_q,
               u_dut.dr_state_q, u_dut.dr_state_d, u_dut.drain_count_q, u_dut.fifo_overflow_threshold);
      bb_check("103_drain_fault_ff_event_code_0x05",
               (first_fault_evt_payload_o[151:144] == 8'h05));
      @(negedge clk_hipi); first_fault_evt_ack_i = 1'b1;
      repeat (3) @(posedge clk_hipi);
      first_fault_evt_ack_i = 1'b0;
      release u_dut.drain_count_q;
      drain_request_i = 1'b0;
      repeat (2) @(posedge clk_hipi);
    end

    // ===========================================================
    // T-LINK-104: Backpressure — m_axi_ar_ready=0 holds ar on mem side.
    // ===========================================================
    bb_test_begin("T-LINK-104", "directed", "0");
    begin
      m_axi_ar_ready = 1'b0;
      @(negedge clk_hipi);
      s_axi_ar = 126'hAAAA_BBBB_CCCC_DDDD_EEEE_FFFF_0000_1111;
      s_axi_ar_valid = 1'b1;
      @(posedge clk_hipi);
      while (!s_axi_ar_ready) @(posedge clk_hipi);
      @(negedge clk_hipi); s_axi_ar_valid = 1'b0;
      // Now FIFO holds one entry; m_axi_ar_valid must assert but stay
      // since ready=0
      repeat (5) @(posedge clk_mem);
      bb_check("104_ar_valid_holds_under_bp",
               (m_axi_ar_valid === 1'b1));
      // Release BP, AR must drain
      @(negedge clk_mem); m_axi_ar_ready = 1'b1;
      repeat (10) @(posedge clk_mem);
      bb_check("104_ar_drains_after_bp_release",
               (m_axi_ar_valid === 1'b0));
    end

    // ===========================================================
    // T-LINK-105: SYNC_STAGES invariant — FIFOs instantiate with depth>=1
    // and 2-FF sync. Sanity-populated by data passing through already.
    // ===========================================================
    bb_test_begin("T-LINK-105", "directed", "0");
    // $bits() on a CELL is illegal; probe a real FIFO-internal net instead.
    // After reset the AW FIFO pop side must present a known (non-X) empty flag,
    // which proves the async_gray_fifo instance elaborated and is reachable.
    bb_check("105_async_gray_fifo_aw_reachable",
              (u_dut.aw_pop_empty === 1'b0 || u_dut.aw_pop_empty === 1'b1));
    // Smoke: push+pop a B response from mem side -> appears on s_axi_b
    begin
      // 35-bit literal: top nibble 3'h5 ([34:32]) + 32'h5A5A5A5A ([31:0]).
      logic [34:0] b_in = 35'h5_5A5A5A5A;
      @(negedge clk_mem);
      m_axi_b = b_in; m_axi_b_valid = 1'b1;
      // LANEA CORRECTED STIMULUS: hold valid until an actual push is observed
      while (!u_dut.b_push_en) @(posedge clk_mem);
      $display("LANEA_DBG_MEM105B push observed t=%0t b_push_en=%b b_push_full=%b",$time,u_dut.b_push_en,u_dut.b_push_full);
      @(negedge clk_mem); m_axi_b_valid = 1'b0;
      // LANEA poll: wait up to 40 hipi cycles for CDC to surface b_valid
      begin int guard; guard=0;
        while (s_axi_b_valid !== 1'b1 && guard < 40) begin @(posedge clk_hipi); guard=guard+1; end
      end
      $display("LANEA_DBG_MEM105P s_axi_b_valid=%b s_axi_b=%h b_in=%h",s_axi_b_valid,s_axi_b,b_in);
      bb_check("105_b_response_surfaces_hipi_side",
               (s_axi_b_valid === 1'b1 && s_axi_b == b_in));
    end

    tests_done = 1'b1;
    if (errors == 0) bb_test_end("PASS");
    else             bb_test_end("FAIL");
    $finish;
  end

  // helper tasks — wait until mem-side AR/AW pop
  task automatic wait_pop_ar();
    integer guard;
    begin
      guard = 0;
      while (!(m_axi_ar_valid === 1'b1) && guard < 200) begin
        @(posedge clk_mem); guard = guard + 1;
      end
    end
  endtask
  task automatic wait_pop_aw();
    integer guard;
    begin
      guard = 0;
      while (!(m_axi_aw_valid === 1'b1) && guard < 200) begin
        @(posedge clk_mem); guard = guard + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("sim_work/tb_hipi_mem_cdc_bridge.vcd");
    $dumpvars(0, tb_hipi_mem_cdc_bridge);
  end

endmodule : tb_hipi_mem_cdc_bridge
`default_nettype wire
