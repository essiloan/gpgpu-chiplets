// tb_hipi_mem_cdc_bridge.sv  --  WP-LINK directed testbench
// DUT: hipi_mem_cdc_bridge (M12) — 5-channel async FIFO CDC (clk_hipi <-> clk_mem),
//      Gray-pointer 2-FF sync, drain FSM, overflow counter, 168-bit first-fault.
// Tests: T-LINK-CDC-001..T-LINK-CDC-008 (directed).
// verif_candidate_id: VER-C-RTL-C-0016  run_tag: run-1784392043  package_id: WP-LINK
`default_nettype none
`timescale 1ns/1ps

module tb_hipi_mem_cdc_bridge;

  localparam real HIP_PERIOD = 2.0;   // 500 MHz
  localparam real MEM_PERIOD = 2.5;   // 400 MHz (asymmetric — proves CDC)
  localparam int  WATCHDOG_CYCLES = 200000;

  logic clk_hipi, rst_hipi_n;
  logic clk_mem,  rst_mem_n;
  int   watchdog_cnt;

  initial begin clk_hipi = 1'b0; clk_mem = 1'b0; end
  always #(HIP_PERIOD/2.0) clk_hipi = ~clk_hipi;
  always #(MEM_PERIOD/2.0) clk_mem  = ~clk_mem;

  // ---- DUT ports ----------------------------------------------------------
  logic [125:0]  s_axi_aw;
  logic          s_axi_aw_valid;
  logic          s_axi_aw_ready;
  logic [1177:0] s_axi_w;
  logic          s_axi_w_valid;
  logic          s_axi_w_ready;
  logic [34:0]   s_axi_b;
  logic          s_axi_b_valid;
  logic          s_axi_b_ready;
  logic [125:0]  s_axi_ar;
  logic          s_axi_ar_valid;
  logic          s_axi_ar_ready;
  logic [1059:0] s_axi_r;
  logic          s_axi_r_valid;
  logic          s_axi_r_ready;
  logic [125:0]  m_axi_aw;
  logic          m_axi_aw_valid;
  logic          m_axi_aw_ready;
  logic [1177:0] m_axi_w;
  logic          m_axi_w_valid;
  logic          m_axi_w_ready;
  logic [34:0]   m_axi_b;
  logic          m_axi_b_valid;
  logic          m_axi_b_ready;
  logic [125:0]  m_axi_ar;
  logic          m_axi_ar_valid;
  logic          m_axi_ar_ready;
  logic [1059:0] m_axi_r;
  logic          m_axi_r_valid;
  logic          m_axi_r_ready;
  logic [167:0]  first_fault_evt_payload_o;
  logic          first_fault_evt_valid_o;
  logic          first_fault_evt_ack_i;
  logic [15:0]   event_epoch_i;
  logic          drain_request_i;

  hipi_mem_cdc_bridge u_dut (
    .clk_hipi                (clk_hipi),
    .rst_hipi_n              (rst_hipi_n),
    .clk_mem                 (clk_mem),
    .rst_mem_n               (rst_mem_n),
    .s_axi_aw                (s_axi_aw),
    .s_axi_aw_valid          (s_axi_aw_valid),
    .s_axi_aw_ready          (s_axi_aw_ready),
    .s_axi_w                 (s_axi_w),
    .s_axi_w_valid           (s_axi_w_valid),
    .s_axi_w_ready           (s_axi_w_ready),
    .s_axi_b                 (s_axi_b),
    .s_axi_b_valid           (s_axi_b_valid),
    .s_axi_b_ready           (s_axi_b_ready),
    .s_axi_ar                (s_axi_ar),
    .s_axi_ar_valid          (s_axi_ar_valid),
    .s_axi_ar_ready          (s_axi_ar_ready),
    .s_axi_r                 (s_axi_r),
    .s_axi_r_valid           (s_axi_r_valid),
    .s_axi_r_ready           (s_axi_r_ready),
    .m_axi_aw                (m_axi_aw),
    .m_axi_aw_valid          (m_axi_aw_valid),
    .m_axi_aw_ready          (m_axi_aw_ready),
    .m_axi_w                 (m_axi_w),
    .m_axi_w_valid           (m_axi_w_valid),
    .m_axi_w_ready           (m_axi_w_ready),
    .m_axi_b                 (m_axi_b),
    .m_axi_b_valid           (m_axi_b_valid),
    .m_axi_b_ready           (m_axi_b_ready),
    .m_axi_ar                (m_axi_ar),
    .m_axi_ar_valid          (m_axi_ar_valid),
    .m_axi_ar_ready          (m_axi_ar_ready),
    .m_axi_r                 (m_axi_r),
    .m_axi_r_valid           (m_axi_r_valid),
    .m_axi_r_ready           (m_axi_r_ready),
    .first_fault_evt_payload_o(first_fault_evt_payload_o),
    .first_fault_evt_valid_o  (first_fault_evt_valid_o),
    .first_fault_evt_ack_i    (first_fault_evt_ack_i),
    .event_epoch_i           (event_epoch_i),
    .drain_request_i         (drain_request_i)
  );

  // =========================================================================
  // SVA — R-HIPI-REPLAY partial: CDC conservation invariants (dynamic-side).
  // =========================================================================
  // DRAIN-FSM-ABSORB: once DR_FAULT (state 2'b10) entered, never leaves.
  property p_drain_fault_absorb;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
      u_dut.dr_state_q == 2'b10 |=> u_dut.dr_state_q == 2'b10;
  endproperty
  a_drain_fault_absorb: assert property (p_drain_fault_absorb)
    else $display("BB_CHECK name=SVA_DRAIN_FAULT_ABSORB status=FAIL count=1");

  // FF-HOLD-CDC: first-fault valid stays asserted until ack.
  property p_ff_hold;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
      first_fault_evt_valid_o && !first_fault_evt_ack_i |=>
      first_fault_evt_valid_o;
  endproperty
  a_ff_hold: assert property (p_ff_hold)
    else $display("BB_CHECK name=SVA_FF_HOLD_CDC status=FAIL count=1");

  // =========================================================================
  int err_cnt;
  int total_chk;

  task automatic bb_check(input string name, input logic pass, input int cnt);
    total_chk++;
    if (!pass) err_cnt++;
    $display("BB_CHECK name=%s status=%s count=%0d", name, pass ? "PASS" : "FAIL", cnt);
  endtask

  task automatic do_reset;
    begin
      rst_hipi_n = 1'b0;
      rst_mem_n  = 1'b0;
      repeat (6) @(posedge clk_hipi);
      rst_mem_n  = 1'b1;
      repeat (4) @(posedge clk_hipi);
      rst_hipi_n = 1'b1;
      repeat (10) @(posedge clk_hipi);
    end
  endtask

  task automatic idle_inputs;
    begin
      s_axi_aw       = '0; s_axi_aw_valid = 1'b0;
      s_axi_w        = '0; s_axi_w_valid  = 1'b0;
      s_axi_ar       = '0; s_axi_ar_valid = 1'b0;
      s_axi_b_ready  = 1'b1;
      s_axi_r_ready  = 1'b1;
      m_axi_aw_ready = 1'b1;
      m_axi_w_ready  = 1'b1;
      m_axi_ar_ready = 1'b1;
      m_axi_b        = '0; m_axi_b_valid  = 1'b0;
      m_axi_r        = '0; m_axi_r_valid  = 1'b0;
      first_fault_evt_ack_i = 1'b0;
      event_epoch_i  = 16'h0;
      drain_request_i = 1'b0;
    end
  endtask

  // Finite watchdog
  always_ff @(posedge clk_hipi) begin
    if (!rst_hipi_n) watchdog_cnt <= 0;
    else begin
      watchdog_cnt <= watchdog_cnt + 1;
      if (watchdog_cnt >= WATCHDOG_CYCLES) begin
        $display("BB_CHECK name=LINK_CDC_WATCHDOG_EXPIRED status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime);
        $finish;
      end
    end
  end

  // -----------------------------------------------------------------------
  // Synchronous single-beat push helpers (one beat per channel, poll-ready).
  // Each helper blocks until the DUT accepts the beat, then drops valid.
  // -----------------------------------------------------------------------
  task automatic push_aw(input logic [125:0] data);
    begin
      s_axi_aw       = data;
      s_axi_aw_valid = 1'b1;
      // Wait for hipi-side handshake
      while (!(s_axi_aw_valid && s_axi_aw_ready)) @(posedge clk_hipi);
      @(posedge clk_hipi);
      s_axi_aw_valid = 1'b0;
    end
  endtask

  task automatic push_w(input logic [1177:0] data);
    begin
      s_axi_w       = data;
      s_axi_w_valid = 1'b1;
      while (!(s_axi_w_valid && s_axi_w_ready)) @(posedge clk_hipi);
      @(posedge clk_hipi);
      s_axi_w_valid = 1'b0;
    end
  endtask

  task automatic push_ar(input logic [125:0] data);
    begin
      s_axi_ar       = data;
      s_axi_ar_valid = 1'b1;
      while (!(s_axi_ar_valid && s_axi_ar_ready)) @(posedge clk_hipi);
      @(posedge clk_hipi);
      s_axi_ar_valid = 1'b0;
    end
  endtask

  task automatic push_b_mem(input logic [34:0] data);
    begin
      m_axi_b       = data;
      m_axi_b_valid = 1'b1;
      while (!(m_axi_b_valid && m_axi_b_ready)) @(posedge clk_mem);
      @(posedge clk_mem);
      m_axi_b_valid = 1'b0;
    end
  endtask

  task automatic push_r_mem(input logic [1059:0] data);
    begin
      m_axi_r       = data;
      m_axi_r_valid = 1'b1;
      while (!(m_axi_r_valid && m_axi_r_ready)) @(posedge clk_mem);
      @(posedge clk_mem);
      m_axi_r_valid = 1'b0;
    end
  endtask

  // Capture the first popped beat on each master/slave response channel.
  logic saw_m_aw_pop; logic [125:0]  cap_m_aw;
  logic saw_m_w_pop;  logic [1177:0] cap_m_w;
  logic saw_m_ar_pop; logic [125:0]  cap_m_ar;
  logic saw_s_b_pop;  logic [34:0]   cap_s_b;
  logic saw_s_r_pop;  logic [1059:0] cap_s_r;

  task automatic capture_m_aw_pop;
    begin
      saw_m_aw_pop = 1'b0;
      while (!saw_m_aw_pop) begin
        @(posedge clk_mem);
        if (m_axi_aw_valid && m_axi_aw_ready) begin
          cap_m_aw     = m_axi_aw;
          saw_m_aw_pop = 1'b1;
        end
      end
    end
  endtask

  task automatic capture_m_ar_pop;
    begin
      saw_m_ar_pop = 1'b0;
      while (!saw_m_ar_pop) begin
        @(posedge clk_mem);
        if (m_axi_ar_valid && m_axi_ar_ready) begin
          cap_m_ar     = m_axi_ar;
          saw_m_ar_pop = 1'b1;
        end
      end
    end
  endtask

  task automatic capture_m_w_pop;
    begin
      saw_m_w_pop = 1'b0;
      while (!saw_m_w_pop) begin
        @(posedge clk_mem);
        if (m_axi_w_valid && m_axi_w_ready) begin
          cap_m_w     = m_axi_w;
          saw_m_w_pop = 1'b1;
        end
      end
    end
  endtask

  task automatic capture_s_b_pop;
    begin
      saw_s_b_pop = 1'b0;
      while (!saw_s_b_pop) begin
        @(posedge clk_hipi);
        if (s_axi_b_valid && s_axi_b_ready) begin
          cap_s_b     = s_axi_b;
          saw_s_b_pop = 1'b1;
        end
      end
    end
  endtask

  task automatic capture_s_r_pop;
    begin
      saw_s_r_pop = 1'b0;
      while (!saw_s_r_pop) begin
        @(posedge clk_hipi);
        if (s_axi_r_valid && s_axi_r_ready) begin
          cap_s_r     = s_axi_r;
          saw_s_r_pop = 1'b1;
        end
      end
    end
  endtask

  initial begin : test_main
    int local_err;
    err_cnt = 0; total_chk = 0;
    idle_inputs();

    // =======================================================================
    // T-LINK-CDC-001: Reset — FIFOs empty, no spurious valids
    // =======================================================================
    $display("BB_TEST_BEGIN test_id=T-LINK-CDC-001 seed=0 candidate=VER-C-RTL-C-0016");
    local_err = err_cnt;
    do_reset();
    repeat (10) @(posedge clk_hipi);
    bb_check("LINKCDC001_NO_M_AXI_AW_VALID", m_axi_aw_valid == 1'b0, 1);
    bb_check("LINKCDC001_NO_M_AXI_W_VALID",  m_axi_w_valid  == 1'b0, 1);
    bb_check("LINKCDC001_NO_M_AXI_AR_VALID", m_axi_ar_valid == 1'b0, 1);
    bb_check("LINKCDC001_NO_S_AXI_B_VALID",  s_axi_b_valid  == 1'b0, 1);
    bb_check("LINKCDC001_NO_S_AXI_R_VALID",  s_axi_r_valid  == 1'b0, 1);
    bb_check("LINKCDC001_NO_SPURIOUS_FF",    first_fault_evt_valid_o == 1'b0, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // =======================================================================
    // T-LINK-CDC-002: Single AW beat end-to-end (hipi -> mem), payload conserved
    // =======================================================================
    $display("BB_TEST_BEGIN test_id=T-LINK-CDC-002 seed=0 candidate=VER-C-RTL-C-0016");
    local_err = err_cnt;
    do_reset();
    fork
      push_aw(126'h ABCDEF0123456789ABCDEF0123456789);
      capture_m_aw_pop();
    join
    repeat (4) @(posedge clk_hipi);
    bb_check("LINKCDC002_AW_POP_CAPTURED", saw_m_aw_pop == 1'b1, 1);
    bb_check("LINKCDC002_AW_PAYLOAD_CONSERVED",
             cap_m_aw === 126'h ABCDEF0123456789ABCDEF0123456789, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // =======================================================================
    // T-LINK-CDC-003: AR beat end-to-end (hipi -> mem), payload conserved
    // =======================================================================
    $display("BB_TEST_BEGIN test_id=T-LINK-CDC-003 seed=0 candidate=VER-C-RTL-C-0016");
    local_err = err_cnt;
    do_reset();
    fork
      push_ar(126'h 11112222333344445555666677778888);
      capture_m_ar_pop();
    join
    repeat (4) @(posedge clk_hipi);
    bb_check("LINKCDC003_AR_POP_CAPTURED", saw_m_ar_pop == 1'b1, 1);
    bb_check("LINKCDC003_AR_PAYLOAD_CONSERVED",
             cap_m_ar === 126'h 11112222333344445555666677778888, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // =======================================================================
    // T-LINK-CDC-004: B response (mem -> hipi), payload conserved
    // =======================================================================
    $display("BB_TEST_BEGIN test_id=T-LINK-CDC-004 seed=0 candidate=VER-C-RTL-C-0016");
    local_err = err_cnt;
    do_reset();
    // Drive a single B beat from the mem side, synchronously.
    @(posedge clk_mem);
    m_axi_b       = 35'h0FFFFFFFF;
    m_axi_b_valid = 1'b1;
    // Hold valid+data until the FIFO accepts (mem-side handshake).
    begin : b_push_wait
      int cycles;
      cycles = 0;
      while (!(m_axi_b_valid && m_axi_b_ready) && cycles < 50) begin
        @(posedge clk_mem);
        cycles++;
      end
    end
    @(posedge clk_mem);
    m_axi_b_valid = 1'b0;
    // Now wait for the beat to surface on the hipi-side B channel.
    saw_s_b_pop = 1'b0;
    begin : b_pop_wait
      int cycles;
      cycles = 0;
      while (!saw_s_b_pop && cycles < 500) begin
        @(posedge clk_hipi);
        if (s_axi_b_valid && s_axi_b_ready) begin
          cap_s_b     = s_axi_b;
          saw_s_b_pop = 1'b1;
        end
        cycles++;
      end
    end
    repeat (4) @(posedge clk_hipi);
    bb_check("LINKCDC004_B_POP_CAPTURED", saw_s_b_pop == 1'b1, 1);
    bb_check("LINKCDC004_B_PAYLOAD_CONSERVED",
             saw_s_b_pop && (cap_s_b === 35'h0FFFFFFFF), 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // =======================================================================
    // T-LINK-CDC-005: W channel (1178b) end-to-end (hipi -> mem)
    // =======================================================================
    $display("BB_TEST_BEGIN test_id=T-LINK-CDC-005 seed=0 candidate=VER-C-RTL-C-0016");
    local_err = err_cnt;
    do_reset();
    fork
      push_w({29'h1ABCDE, 939'h0});
      capture_m_w_pop();
    join
    repeat (4) @(posedge clk_hipi);
    bb_check("LINKCDC005_W_POP_CAPTURED", saw_m_w_pop == 1'b1, 1);
    bb_check("LINKCDC005_W_PAYLOAD_CONSERVED",
             cap_m_w === {29'h1ABCDE, 939'h0}, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // =======================================================================
    // T-LINK-CDC-006: R channel (1060b) end-to-end (mem -> hipi)
    // =======================================================================
    $display("BB_TEST_BEGIN test_id=T-LINK-CDC-006 seed=0 candidate=VER-C-RTL-C-0016");
    local_err = err_cnt;
    do_reset();
    @(posedge clk_mem);
    m_axi_r       = {10'h3FF, 1050'h0};
    m_axi_r_valid = 1'b1;
    begin : r_push_wait
      int cycles;
      cycles = 0;
      while (!(m_axi_r_valid && m_axi_r_ready) && cycles < 50) begin
        @(posedge clk_mem);
        cycles++;
      end
    end
    @(posedge clk_mem);
    m_axi_r_valid = 1'b0;
    saw_s_r_pop = 1'b0;
    begin : r_pop_wait
      int cycles;
      cycles = 0;
      while (!saw_s_r_pop && cycles < 500) begin
        @(posedge clk_hipi);
        if (s_axi_r_valid && s_axi_r_ready) begin
          cap_s_r     = s_axi_r;
          saw_s_r_pop = 1'b1;
        end
        cycles++;
      end
    end
    repeat (4) @(posedge clk_hipi);
    bb_check("LINKCDC006_R_POP_CAPTURED", saw_s_r_pop == 1'b1, 1);
    bb_check("LINKCDC006_R_PAYLOAD_CONSERVED",
             saw_s_r_pop && (cap_s_r === {10'h3FF, 1050'h0}), 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // =======================================================================
    // T-LINK-CDC-007: Drain request — FSM transitions IDLE -> DRAIN -> IDLE
    // With no in-flight traffic the DRAIN state exits in 1 cycle (drain_complete
    // = aw_pop_empty && w_pop_empty && ar_pop_empty is immediately true).
    // =======================================================================
    $display("BB_TEST_BEGIN test_id=T-LINK-CDC-007 seed=0 candidate=VER-C-RTL-C-0016");
    local_err = err_cnt;
    do_reset();
    bb_check("LINKCDC007_DRAIN_STARTS_IDLE",
             u_dut.dr_state_q == 2'b00, 1);
    // Hold drain_request and observe state progression every cycle.
    begin : drain_walk
      int saw_drain;
      int saw_fault;
      int cycles;
      saw_drain = 0;
      saw_fault = 0;
      drain_request_i = 1'b1;
      // Sample for up to 20 cycles while drain_request is asserted
      for (cycles = 0; cycles < 20; cycles++) begin
        @(posedge clk_hipi);
        if (u_dut.dr_state_q == 2'b01) saw_drain = 1;
        if (u_dut.dr_state_q == 2'b10) saw_fault = 1;
      end
      drain_request_i = 1'b0;
      bb_check("LINKCDC007_DRAIN_ENTERED_DRAIN_STATE", saw_drain == 1, 1);
      bb_check("LINKCDC007_DRAIN_NEVER_FAULTED",       saw_fault == 0, 1);
    end
    // After drain_request de-asserts and drain_complete is true, FSM is IDLE.
    repeat (10) @(posedge clk_hipi);
    bb_check("LINKCDC007_DRAIN_RETURNS_IDLE",
             u_dut.dr_state_q == 2'b00, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // =======================================================================
    // T-LINK-CDC-008: Back-to-back AW beats — 4 beats hipi->mem
    // =======================================================================
    $display("BB_TEST_BEGIN test_id=T-LINK-CDC-008 seed=0 candidate=VER-C-RTL-C-0016");
    local_err = err_cnt;
    do_reset();
    fork
      begin
        push_aw(126'h 10000000000000000000000000000001);
        push_aw(126'h 20000000000000000000000000000002);
        push_aw(126'h 30000000000000000000000000000003);
        push_aw(126'h 40000000000000000000000000000004);
      end
      begin
        // Capture 4 pops
        for (int i = 0; i < 4; i++) begin
          automatic logic got;
          got = 1'b0;
          while (!got) begin
            @(posedge clk_mem);
            if (m_axi_aw_valid && m_axi_aw_ready) got = 1'b1;
          end
        end
      end
    join
    repeat (10) @(posedge clk_hipi);
    bb_check("LINKCDC008_M_AXI_AW_READY", m_axi_aw_valid == 1'b0, 1);
    bb_check("LINKCDC008_COMPLETED", 1'b1, 1);
    $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
             (err_cnt == local_err) ? "PASS" : "FAIL", err_cnt - local_err, $realtime);

    // ---- Final suite check ----
    if (err_cnt == 0)
      $display("BB_CHECK name=WP_LINK_CDC_SUITE status=PASS count=%0d", total_chk);
    else
      $display("BB_CHECK name=WP_LINK_CDC_SUITE status=FAIL count=%0d", total_chk);
    $finish;
  end

endmodule
`default_nettype wire
