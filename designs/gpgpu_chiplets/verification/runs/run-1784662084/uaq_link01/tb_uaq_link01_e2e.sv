// tb_uaq_link01_e2e.sv -- UAQ-LINK-01 Lane B end-to-end reproduction
//
// Purpose: Observe the FULL first-fault path M12 -> M01 aggregator -> M05 CSR
// readback, per Lane B of the UAQ-LINK-01 bounded classification task.
//
// Approach: drive M12 (hipi_mem_cdc_bridge) into its FIFO-overflow first-fault
// trigger, observe the M12 envelope on its producer port, feed that envelope
// through the IDENTICAL priority-select + sticky expression the M01 aggregator
// uses inline (gpgpu_chiplet_top.sv lines ~822-840), and then read back the
// canonical fault_code slice from the M05 CSR window layout (system_csr.sv
// lines ~251-260: snapshot[31:0]/[63:32]/[95:64]/[127:96]/[159:128]/{16'd0,[167:152]}).
//
// The M05 CSR is NOT instantiated here -- its readback slice logic is trivial
// (it exposes first_fault_snapshot[167:0] as 6 32-bit words). We reproduce the
// read-back slices directly: that is enough to prove where fault_code lands.
//
// Binding: run_tag=run-1784662084 uaq_link01
// Marker protocol: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END.
`default_nettype none
`timescale 1ns/1ps

module tb_uaq_link01_e2e;

  // -----------------------------------------------------------------------
  // Clocks
  // -----------------------------------------------------------------------
  real T_HIPi = 2.0;
  real T_SYS  = 4.0;
  logic clk_hipi, clk_sys;
  logic rst_hipi_n, rst_sys_n;
  initial begin clk_hipi = 0; clk_sys = 0; end
  always #(T_HIPi/2.0) clk_hipi = ~clk_hipi;
  always #(T_SYS /2.0) clk_sys  = ~clk_sys;

  // -----------------------------------------------------------------------
  // M12 DUT signals (only what we need to drive + the ff output)
  // -----------------------------------------------------------------------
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
  logic [167:0]  m12_ff_payload;
  logic          m12_ff_valid, m12_ff_ack;
  logic [15:0]   event_epoch_i;
  logic          drain_request_i;

  hipi_mem_cdc_bridge u_dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_mem (clk_sys),  .rst_mem_n (rst_sys_n),  // reuse clk_sys as clk_mem to keep sim simple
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
    .first_fault_evt_payload_o(m12_ff_payload),
    .first_fault_evt_valid_o  (m12_ff_valid),
    .first_fault_evt_ack_i    (m12_ff_ack),
    .event_epoch_i(event_epoch_i),
    .drain_request_i(drain_request_i)
  );

  // -----------------------------------------------------------------------
  // Replica of M01 aggregator priority-select + sticky (only M12 leg exercised)
  // Mirrors gpgpu_chiplet_top.sv: m12_ff_valid_sys/_0 + ff_agg_* exactly.
  // -----------------------------------------------------------------------
  logic         m12_ff_valid_sys_0, m12_ff_valid_sys;
  logic [167:0] m12_ff_payload_sys;
  logic         ff_agg_valid_q;
  logic [167:0] ff_agg_payload_q;
  logic         ff_agg_clear;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      m12_ff_valid_sys_0 <= 1'b0;
      m12_ff_valid_sys   <= 1'b0;
      m12_ff_payload_sys <= 168'd0;
    end else begin
      m12_ff_valid_sys_0 <= m12_ff_valid;
      m12_ff_valid_sys   <= m12_ff_valid_sys_0;
      if (m12_ff_valid && !m12_ff_valid_sys_0)
        m12_ff_payload_sys <= m12_ff_payload;
    end
  end

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      ff_agg_valid_q   <= 1'b0;
      ff_agg_payload_q <= 168'd0;
    end else if (ff_agg_clear) begin
      ff_agg_valid_q <= 1'b0;
    end else if (!ff_agg_valid_q) begin
      if (m12_ff_valid_sys)
        begin ff_agg_valid_q <= 1'b1; ff_agg_payload_q <= m12_ff_payload_sys; end
    end
  end

  // ACK back to M12 (sync ff_agg_clear to clk_hipi)
  logic [1:0] ff_clear_hipi_sync;
  always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
    if (!rst_hipi_n) ff_clear_hipi_sync <= 2'b00;
    else ff_clear_hipi_sync <= {ff_clear_hipi_sync[0], ff_agg_clear};
  end
  assign m12_ff_ack = ff_clear_hipi_sync[1];

  // -----------------------------------------------------------------------
  // M05 CSR read-back slices (system_csr.sv: case (page_offset(ar_addr_r)))
  // PAGE2_BASE offsets 0x008..0x01C expose snapshot[167:0] as 6x32-bit words.
  // -----------------------------------------------------------------------
  wire [31:0] csr_0x008 = ff_agg_payload_q[31:0];
  wire [31:0] csr_0x00C = ff_agg_payload_q[63:32];
  wire [31:0] csr_0x010 = ff_agg_payload_q[95:64];
  wire [31:0] csr_0x014 = ff_agg_payload_q[127:96];   // canonical fault_code[119:112] lives here
  wire [31:0] csr_0x018 = ff_agg_payload_q[159:128];  // launch_sequence[151:120] partly here
  wire [31:0] csr_0x01C = {16'd0, ff_agg_payload_q[167:152]};

  // Canonical-slice extractions (per first_fault_event.yaml layout)
  wire [15:0] canonical_event_epoch   = ff_agg_payload_q[167:152];
  wire [31:0] canonical_launch_seq    = ff_agg_payload_q[151:120];
  wire [7:0]  canonical_fault_code    = ff_agg_payload_q[119:112];
  wire [7:0]  canonical_requester_id  = ff_agg_payload_q[111:104];
  wire [63:0] canonical_address       = ff_agg_payload_q[103:40];
  wire [31:0] canonical_syndrome      = ff_agg_payload_q[39:8];
  wire [7:0]  canonical_reset_cause   = ff_agg_payload_q[7:0];

  // M12's wrong-slice extractions (what the RTL actually writes)
  wire [7:0]  m12_wrong_event_code    = ff_agg_payload_q[151:144]; // bits inside launch_seq[31:24]

  // -----------------------------------------------------------------------
  // Test driver
  // -----------------------------------------------------------------------
  integer errors = 0;
  integer checks = 0;
  logic tests_done = 1'b0;
  integer watchdog_cnt = 0;
  integer first_violation_cycle = -1;
  integer capture_cycle = -1;

  task automatic bb_check(input string name, input logic ok);
    checks = checks + 1;
    if (!ok) errors = errors + 1;
    $display("BB_CHECK name=%s status=%s count=%0d", name, ok ? "PASS":"FAIL", checks);
  endtask

  initial begin
    // Drive all AXI idle
    s_axi_aw = 0; s_axi_aw_valid = 0;
    s_axi_w  = 0; s_axi_w_valid  = 0;
    s_axi_b_ready = 1;
    s_axi_ar = 0; s_axi_ar_valid = 0;
    s_axi_r_ready = 1;
    m_axi_aw_ready = 1; m_axi_w_ready = 1;
    m_axi_b = 0; m_axi_b_valid = 0;
    m_axi_ar_ready = 1;
    m_axi_r = 0; m_axi_r_valid = 0;
    rst_hipi_n = 0; rst_sys_n = 0;
    event_epoch_i = 16'hABCD;
    drain_request_i = 0;
    ff_agg_clear = 0;
    repeat (6) @(posedge clk_hipi);
    @(negedge clk_hipi); rst_hipi_n = 1;
    @(negedge clk_sys);  rst_sys_n  = 1;
    repeat (8) @(posedge clk_hipi);

    // ============================================================
    // REPRO-1: FIFO-overflow trigger (legal M12 stimulus)
    // ============================================================
    $display("BB_TEST_BEGIN test_id=UAQ-LINK01-REPRO-OVF kind=directed seed=0");
    begin
      // Force the overflow counter to threshold (same legal stimulus as WP-LINK T-LINK-101).
      // This represents 128 sustained overflow events (counter saturates at 0xFF).
      force u_dut.fifo_overflow_count_q = 8'd128;
      repeat (4) @(posedge clk_hipi);
      // FF must assert
      bb_check("OVF_ff_valid_asserted", (m12_ff_valid === 1'b1));
      capture_cycle = watchdog_cnt;
      // Wait for the aggregator to latch it (M12 FF -> sys sync -> sticky)
      repeat (6) @(posedge clk_sys);
      // Wait until aggregator captured
      begin
        integer guard = 0;
        while (!(ff_agg_valid_q === 1'b1) && guard < 40) begin
          @(posedge clk_sys); guard = guard + 1;
        end
      end
      bb_check("OVF_agg_captured", (ff_agg_valid_q === 1'b1));

      // Per-bit expected/actual @M12 producer port
      $display("  M12_producer_payload[167:152]=event_epoch exp=0xABCD act=0x%h", m12_ff_payload[167:152]);
      $display("  M12_producer_payload[151:144]=wrong_slice(M12 RTL writes here) act=0x%h", m12_ff_payload[151:144]);
      $display("  M12_producer_payload[119:112]=canonical_fault_code exp(for 0x35)=0x35 act=0x%h", m12_ff_payload[119:112]);
      $display("  M12_producer_payload[111:104]=canonical_reqid exp(for 0xF5)=0xF5 act=0x%h", m12_ff_payload[111:104]);

      // Expected per canonical: fault_code should be 0x35 (M12's only authorized code per error_code.yaml)
      // But M12 RTL emits 0x06 here (FIFO_OVERFLOW -- NOT an authorized code for M12).
      // The canonical slice [119:112] is left at 0x00.
      bb_check("OVF_M12_producer_event_code_at_151_144_is_0x06",
               (m12_ff_payload[151:144] == 8'h06));
      bb_check("OVF_M12_producer_canonical_fault_code_slice_119_112_is_0x00",
               (m12_ff_payload[119:112] == 8'h00));
      bb_check("OVF_M12_producer_canonical_fault_code_NOT_0x35_authorized",
               (m12_ff_payload[119:112] != 8'h35));

      // After M01 aggregator opaque fan-in, the SAME envelope reaches M05.
      // M05 CSR read-back exposes [119:112] at csr_0x014[23:16]
      $display("  M05_CSR_0x014 (snapshot[127:96]) act=0x%h  (canonical fault_code[119:112] is byte 2 =0x%h)",
               csr_0x014, csr_0x014[23:16]);
      $display("  M05_CSR_0x018 (snapshot[159:128]) act=0x%h  (M12 wrong slice [151:144] is byte 1 =0x%h)",
               csr_0x018, csr_0x018[23:16]);

      // Software-visible readback of fault_code MUST be 0x35 (canonical) but reads 0x00
      bb_check("OVF_M05_CSR_readback_canonical_fault_code_is_0x00_CORRUPT",
               (csr_0x014[23:16] == 8'h00));
      bb_check("OVF_M05_CSR_readback_canonical_fault_code_NOT_0x35",
               (csr_0x014[23:16] != 8'h35));
      // The wrongly-written value 0x06 appears in launch_sequence high byte.
      // CSR 0x018 = snapshot[159:128] = {[159:152]=low8_of_epoch=0xcd, [151:144]=0x06, [143:128]=0}.
      // So the 0x06 appears at csr_0x018[23:16].
      bb_check("OVF_M05_CSR_readback_launch_seq_hi_polluted_with_0x06",
               (csr_0x018[23:16] == 8'h06));

      // Other fields: event_epoch arrives at canonical [167:152]?  M12 DOES write event_epoch_i
      // to [167:152] -- so this one field happens to land correctly.
      bb_check("OVF_event_epoch_canonical_OK", (canonical_event_epoch == 16'hABCD));
      // But requester_id/address/syndrome/reset_cause all = 0x0 (M12 never sources them)
      bb_check("OVF_requester_id_canonical_is_0x00_UNsourced",
               (canonical_requester_id == 8'h00));
      bb_check("OVF_address_canonical_is_0_UNsourced",
               (canonical_address == 64'h0));
      bb_check("OVF_syndrome_canonical_is_0_UNsourced",
               (canonical_syndrome == 32'h0));
      bb_check("OVF_reset_cause_canonical_is_0x00_UNsourced",
               (canonical_reset_cause == 8'h00));

      // Record first-violation cycle
      first_violation_cycle = capture_cycle;
      $display("  FIRST_VIOLATION_CYCLE=%0d (M12 producer emits wrong slice + wrong code value)", first_violation_cycle);

      // Release the forced counter, drive back below threshold, then pulse clear
      release u_dut.fifo_overflow_count_q;
      force u_dut.fifo_overflow_count_q = 8'd0;
      repeat (4) @(posedge clk_hipi);
      @(negedge clk_sys); ff_agg_clear = 1;
      repeat (4) @(posedge clk_sys);
      @(negedge clk_sys); ff_agg_clear = 0;
      repeat (4) @(posedge clk_hipi);
      release u_dut.fifo_overflow_count_q;
    end

    // ============================================================
    // REPRO-2: Drain-timeout trigger (DR_FAULT path, code 0x05 in RTL)
    // ============================================================
    $display("BB_TEST_BEGIN test_id=UAQ-LINK01-REPRO-DRAIN kind=directed seed=0");
    begin
      @(negedge clk_hipi); drain_request_i = 1'b1;
      force u_dut.aw_pop_empty = 1'b0;
      force u_dut.w_pop_empty  = 1'b0;
      force u_dut.ar_pop_empty = 1'b0;
      repeat (3) @(posedge clk_hipi);
      force u_dut.drain_count_q = 6'd32;
      repeat (6) @(posedge clk_hipi);
      bb_check("DRAIN_dr_state_FAULT", (u_dut.dr_state_q == 2'b10));
      bb_check("DRAIN_ff_valid_asserted", (m12_ff_valid === 1'b1));
      repeat (6) @(posedge clk_sys);
      begin
        integer guard = 0;
        while (!(ff_agg_valid_q === 1'b1) && guard < 40) begin
          @(posedge clk_sys); guard = guard + 1;
        end
      end

      $display("  M12_producer_payload[151:144] act=0x%h (expected canonical 0x35 at [119:112])",
               m12_ff_payload[151:144]);
      $display("  M12_producer_payload[119:112] act=0x%h (canonical fault_code; expected 0x35)",
               m12_ff_payload[119:112]);
      $display("  M05 CSR 0x014 = 0x%h  -- software-visible fault_code byte = 0x%h",
               csr_0x014, csr_0x014[23:16]);

      bb_check("DRAIN_M12_emits_0x05_at_wrong_slice_151_144",
               (m12_ff_payload[151:144] == 8'h05));
      bb_check("DRAIN_M12_canonical_fault_code_slice_is_0x00",
               (m12_ff_payload[119:112] == 8'h00));
      bb_check("DRAIN_M05_CSR_readback_fault_code_is_0x00_CORRUPT",
               (csr_0x014[23:16] == 8'h00));
      bb_check("DRAIN_M05_CSR_readback_fault_code_NOT_0x35",
               (csr_0x014[23:16] != 8'h35));
      bb_check("DRAIN_M05_CSR_launch_seq_hi_polluted_with_0x05",
               (csr_0x018[23:16] == 8'h05));

      // Cleanup
      @(negedge clk_hipi);
      @(negedge clk_sys); ff_agg_clear = 1;
      repeat (6) @(posedge clk_sys);
      @(negedge clk_sys); ff_agg_clear = 0;
      release u_dut.aw_pop_empty;
      release u_dut.w_pop_empty;
      release u_dut.ar_pop_empty;
      release u_dut.drain_count_q;
      drain_request_i = 1'b0;
      repeat (4) @(posedge clk_hipi);
    end

    // ============================================================
    // REPRO-3 (MUTATION-ORACLE): Prove the e2e oracle catches the slice
    // defect. We bypass M12's internal FSM and drive m12_ff_payload directly
    // with the CANONICAL layout (Mutation A: the fix), confirm the oracle
    // sees fault_code=0x35 at csr_0x014[23:16], then drive the WRONG layout
    // (Mutation B: the bug) and confirm the oracle fires.
    //
    // To bypass M12's FSM ownership of m12_ff_payload, we force the M12
    // output port m12_ff_payload itself (which is a continuous assign of
    // ff_payload_q), AND force m12_ff_valid=1, simulating an alternative
    // canonical-fix producer.
    // ============================================================
    $display("BB_TEST_BEGIN test_id=UAQ-LINK01-MUTATION-ORACLE kind=directed seed=0");
    begin
      // === Mutation A: CANONICAL LAYOUT (the candidate fix) ===
      // Force the M12 producer output to the canonical envelope:
      //   [119:112]=0x35 (EPOCH_HANDOFF_STALE), [111:104]=0xF5 (epoch_handoff),
      //   [167:152]=0xABCD (event_epoch), all else 0.
      @(negedge clk_sys);
      ff_agg_clear = 1;        // clear any prior sticky
      repeat (4) @(posedge clk_sys);
      @(negedge clk_sys); ff_agg_clear = 0;
      repeat (2) @(posedge clk_sys);

      @(negedge clk_hipi);
      force m12_ff_valid = 1'b1;
      force m12_ff_payload = 168'h0;
      force m12_ff_payload[167:152] = 16'hABCD;   // event_epoch
      force m12_ff_payload[119:112] = 8'h35;      // canonical fault_code
      force m12_ff_payload[111:104] = 8'hF5;      // canonical requester_id
      repeat (8) @(posedge clk_sys);
      begin
        integer guard = 0;
        while (!(ff_agg_valid_q === 1'b1) && guard < 60) begin
          @(posedge clk_sys); guard = guard + 1;
        end
      end
      $display("  MUT_A canonical-driven producer: csr_0x014=0x%h csr_0x018=0x%h",
               csr_0x014, csr_0x018);
      // ORACLE: with canonical layout, fault_code=0x35 is visible at M05 CSR
      // csr_0x014 = snapshot[127:96] = {addr[103:96], reqid[111:104], code[119:112], 0}
      // byte layout (MSB->LSB): [31:24]=addr_hi, [23:16]=code, [15:8]=reqid, [7:0]=0
      bb_check("MUT_A_canonical_fault_code_0x35_visible_at_M05_CSR",
               (csr_0x014[23:16] == 8'h35));
      bb_check("MUT_A_canonical_requester_id_0xF5_visible_at_M05_CSR",
               (csr_0x014[15:8] == 8'hF5));
      bb_check("MUT_A_canonical_launch_seq_hi_NOT_polluted",
               (csr_0x018[23:16] == 8'h00));

      // === Mutation B: WRONG LAYOUT (the current bug) ===
      // Clear aggregator sticky, then drive [151:144]=0x06 (wrong slice),
      // [119:112]=0x00 (canonical unsourced). Oracle MUST catch (assertion fails).
      @(negedge clk_hipi);
      force m12_ff_valid = 1'b0;
      repeat (2) @(posedge clk_sys);
      @(negedge clk_sys); ff_agg_clear = 1;
      repeat (6) @(posedge clk_sys);
      @(negedge clk_sys); ff_agg_clear = 0;
      repeat (4) @(posedge clk_sys);

      @(negedge clk_hipi);
      force m12_ff_payload = 168'h0;
      force m12_ff_payload[167:152] = 16'hABCD;   // event_epoch
      force m12_ff_payload[151:144] = 8'h06;      // WRONG slice (current RTL bug)
      force m12_ff_valid = 1'b1;
      repeat (8) @(posedge clk_sys);
      begin
        integer guard = 0;
        while (!(ff_agg_valid_q === 1'b1) && guard < 60) begin
          @(posedge clk_sys); guard = guard + 1;
        end
      end
      $display("  MUT_B wrong-slice producer: csr_0x014=0x%h csr_0x018=0x%h",
               csr_0x014, csr_0x018);
      // ORACLE ON THE BUG: canonical fault_code MUST be 0x35 -- reads 0x00, caught.
      bb_check("MUT_B_oracle_catches_wrong_slice_fault_code_ne_0x35",
               (csr_0x014[23:16] == 8'h35));   // EXPECTED FAIL = catch
      bb_check("MUT_B_oracle_catches_wrong_slice_value_at_151_144",
               (csr_0x018[23:16] == 8'h00));   // EXPECTED FAIL = catch (0x06 here)

      // Cleanup
      @(negedge clk_hipi);
      release m12_ff_payload;
      release m12_ff_valid;
      @(negedge clk_sys); ff_agg_clear = 1;
      repeat (4) @(posedge clk_sys);
      @(negedge clk_sys); ff_agg_clear = 0;
    end

    tests_done = 1'b1;
    if (errors == 0) $display("BB_TEST_END verdict=PASS errors=0 sim_time_fs=%0t", $time*1000);
    else             $display("BB_TEST_END verdict=FAIL errors=%0d sim_time_fs=%0t", errors, $time*1000);
    $finish;
  end

  // Watchdog
  always @(posedge clk_hipi) begin
    watchdog_cnt <= watchdog_cnt + 1;
    if (watchdog_cnt >= 200000 && !tests_done) begin
      $display("BB_TEST_END verdict=FAIL errors=99 reason=WATCHDOG_TIMEOUT sim_time_fs=%0t", $time*1000);
      $finish;
    end
  end

  // VCD
  initial begin
    $dumpfile("sim_work/tb_uaq_link01_e2e.vcd");
    $dumpvars(0, tb_uaq_link01_e2e);
  end

endmodule : tb_uaq_link01_e2e

`default_nettype wire
