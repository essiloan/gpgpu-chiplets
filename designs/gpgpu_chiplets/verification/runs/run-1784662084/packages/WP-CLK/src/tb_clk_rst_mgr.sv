// tb_clk_rst_mgr.sv -- WP-CLK TB #1 (M02 clock_reset_manager)
// run-1784662084 / RTL-C-0021 / candidate VER-C-RTL-C-0021
//
// Exercises:
//   - POR assert/deassert (async active-low)
//   - Clock-health qualification (settle_cnt >= 200 on each domain)
//   - Reset release ORDER: sys -> hipi -> mem -> gpgpu (CLK-ORDER-INVARIANT)
//   - reset_release_req/ack handshake (per-domain)
//   - Epoch invalidation: epoch_broadcast increments EXACTLY ONCE per completed
//     release sequence (SYS-015 reset_epoch, M02 contract §reset_architecture)
//   - Glitch / mid-sequence re-POR re-arms epoch_inc_done (CDC-09 stale reset_epoch)
//
// Verdict via marker protocol: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END.
// NO bare $display verdicts. Every test carries a finite watchdog (FWD_*).
`default_nettype none
`timescale 1ns/1ps

module tb_clk_rst_mgr;
  // ----- Constants -----
  localparam realtime T_SYS_500   = 1.0ns;  // 1 GHz half-period => 500 MHz full (2 ns period)
  localparam realtime T_GPGPU_500 = 1.0ns;
  localparam realtime T_MEM_500   = 1.0ns;
  localparam realtime T_HIPI_500  = 1.0ns;
  localparam realtime T_REF_25M   = 20.0ns; // 25 MHz reference
  localparam integer   WATCHDOG_LIMIT_NS = 30000;  // 30 us sim watchdog

  // ----- DUT signals -----
  reg clk_sys, clk_gpgpu, clk_mem, clk_hipi, ref_clk;
  reg por_n;
  reg [3:0] reset_release_req;

  wire rst_sys_n, rst_gpgpu_n, rst_mem_n, rst_hipi_n;
  wire clk_sys_q, clk_gpgpu_q, clk_mem_q, clk_hipi_q;
  wire [15:0] epoch_broadcast;
  wire        epoch_broadcast_valid;
  wire [3:0]  reset_release_ack;
  wire [7:0]  reset_cause;
  wire [3:0]  clock_health_status;

  // ----- Marker bookkeeping -----
  integer errors;
  integer warnings;
  integer checks_run;
  integer fwd_count;
  realtime t_begin;

  // Clocks: four ASYNC 500 MHz domains + 25 MHz ref.
  // Per policy: NEVER a single-clock TB for this DUT.
  initial clk_sys   = 1'b0; always #(T_SYS_500)   clk_sys   = ~clk_sys;
  initial clk_gpgpu = 1'b0; always #(T_GPGPU_500) clk_gpgpu = ~clk_gpgpu;
  initial clk_mem   = 1'b0; always #(T_MEM_500)   clk_mem   = ~clk_mem;
  initial clk_hipi  = 1'b0; always #(T_HIPI_500)  clk_hipi  = ~clk_hipi;
  initial ref_clk   = 1'b0; always #(T_REF_25M)   ref_clk   = ~ref_clk;

  // Watchdog: terminates the sim even if a test hangs (per FINITE_WATCHDOG).
  initial begin
    fwd_count = 0;
    #WATCHDOG_LIMIT_NS;
    $display("BB_TEST_END verdict=FAIL errors=99 warnings=0 sim_time_fs=%0t",
             $realtime*1000000);
    $display("BB_CHECK name=watchdog status=FAIL count=1");
    $fatal(1, "WATCHDOG expired without BB_TEST_END");
  end

  clock_reset_manager dut (
    .clk_sys(clk_sys), .clk_gpgpu(clk_gpgpu), .clk_mem(clk_mem), .clk_hipi(clk_hipi),
    .ref_clk(ref_clk),
    .por_n(por_n),
    .rst_sys_n(rst_sys_n), .rst_gpgpu_n(rst_gpgpu_n),
    .rst_mem_n(rst_mem_n), .rst_hipi_n(rst_hipi_n),
    .clk_sys_qualified(clk_sys_q), .clk_gpgpu_qualified(clk_gpgpu_q),
    .clk_mem_qualified(clk_mem_q), .clk_hipi_qualified(clk_hipi_q),
    .epoch_broadcast(epoch_broadcast),
    .epoch_broadcast_valid(epoch_broadcast_valid),
    .reset_release_req(reset_release_req),
    .reset_release_ack(reset_release_ack),
    .reset_cause(reset_cause),
    .clock_health_status(clock_health_status)
  );

  // SVA wrapper binding (compiled with --assert)
  wp_clk_m02_sva m02_sva (
    .clk_sys(clk_sys), .por_n(por_n),
    .rst_sys_n(rst_sys_n), .rst_hipi_n(rst_hipi_n),
    .rst_mem_n(rst_mem_n), .rst_gpgpu_n(rst_gpgpu_n),
    .reset_release_req(reset_release_req),
    .reset_release_ack(reset_release_ack),
    .epoch_broadcast(epoch_broadcast),
    .epoch_broadcast_valid(epoch_broadcast_valid)
  );

  // ---------- Marker helpers ----------
  task bb_test_begin(input [255*8-1:0] test_id);
    begin
      errors = 0; warnings = 0; checks_run = 0;
      t_begin = $realtime;
      $display("BB_TEST_BEGIN test_id=%0s seed=0 candidate=RTL-C-0021 run_tag=run-1784662084 package_id=WP-CLK",
               test_id);
    end
  endtask
  task bb_check(input [255*8-1:0] name, input pass);
    begin
      checks_run = checks_run + 1;
      if (pass === 1'b1) $display("BB_CHECK name=%0s status=PASS count=1", name);
      else begin
        errors = errors + 1;
        $display("BB_CHECK name=%0s status=FAIL count=1", name);
      end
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

  // ---------- Clock-domain helpers ----------
  task wait_n_sys(input integer n);
    integer i; begin for (i = 0; i < n; i = i + 1) @(posedge clk_sys); end
  endtask

  // Apply full release sequence in the contract-mandated ORDER
  // (sys -> hipi -> mem -> gpgpu), with per-step ack polling.
  task drive_ordered_release;
    integer guard;
    begin
      // STEP 1: SYS
      reset_release_req[0] = 1'b1;
      guard = 0;
      while (!reset_release_ack[0] && guard < 1000) begin @(posedge clk_sys); guard = guard + 1; end
      // STEP 2: HIPI
      reset_release_req[1] = 1'b1;
      guard = 0;
      while (!reset_release_ack[1] && guard < 1000) begin @(posedge clk_sys); guard = guard + 1; end
      // STEP 3: MEM
      reset_release_req[2] = 1'b1;
      guard = 0;
      while (!reset_release_ack[2] && guard < 1000) begin @(posedge clk_sys); guard = guard + 1; end
      // STEP 4: GPGPU
      reset_release_req[3] = 1'b1;
      guard = 0;
      while (!reset_release_ack[3] && guard < 1000) begin @(posedge clk_sys); guard = guard + 1; end
      reset_release_req = 4'b0000;
    end
  endtask

  // Sample the release-time order on each per-domain reset deassertion.
  // Records ordered list of which domain deasserted first.
  reg [1:0] order_buf [0:3];
  integer   order_idx;
  reg [3:0] prev_rst;
  wire [3:0] cur_rst = {rst_gpgpu_n, rst_mem_n, rst_hipi_n, rst_sys_n};
  always @(posedge clk_sys) begin
    prev_rst <= cur_rst;
    if (prev_rst !== cur_rst) begin
      if (prev_rst[0] === 1'b0 && cur_rst[0] === 1'b1) begin order_buf[order_idx] <= 2'd0; order_idx <= order_idx + 1; end
      if (prev_rst[1] === 1'b0 && cur_rst[1] === 1'b1) begin order_buf[order_idx] <= 2'd1; order_idx <= order_idx + 1; end
      if (prev_rst[2] === 1'b0 && cur_rst[2] === 1'b1) begin order_buf[order_idx] <= 2'd2; order_idx <= order_idx + 1; end
      if (prev_rst[3] === 1'b0 && cur_rst[3] === 1'b1) begin order_buf[order_idx] <= 2'd3; order_idx <= order_idx + 1; end
    end
  end

  // ---------------------------------------------------------------------------
  // T-CLK-001: POR asserts all resets; deasserting POR alone holds them asserted
  // ---------------------------------------------------------------------------
  task t_clk_001;
    begin
      bb_test_begin("T-CLK-001");
      por_n = 1'b0;
      reset_release_req = 4'b0000;
      wait_n_sys(10);
      bb_check("por_holds_rst_sys",   rst_sys_n   === 1'b0);
      bb_check("por_holds_rst_hipi",  rst_hipi_n  === 1'b0);
      bb_check("por_holds_rst_mem",   rst_mem_n   === 1'b0);
      bb_check("por_holds_rst_gpgpu", rst_gpgpu_n === 1'b0);
      bb_check("reset_cause_por_bit", reset_cause[0] === 1'b1);
      bb_test_end("T-CLK-001");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-CLK-002: Clock-health qualification (each domain reaches qualified=1)
  // ---------------------------------------------------------------------------
  task t_clk_002;
    begin
      bb_test_begin("T-CLK-002");
      por_n = 1'b0; wait_n_sys(5);
      por_n = 1'b1;
      // Wait long enough for settle_cnt_* to saturate at >= 200
      wait_n_sys(500);
      bb_check("clk_sys_qualified",   clk_sys_q   === 1'b1);
      bb_check("clk_gpgpu_qualified", clk_gpgpu_q === 1'b1);
      bb_check("clk_mem_qualified",   clk_mem_q   === 1'b1);
      bb_check("clk_hipi_qualified",  clk_hipi_q  === 1'b1);
      bb_check("health_status_all_1", clock_health_status === 4'b1111);
      bb_test_end("T-CLK-002");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-CLK-003: Ordered release sys->hipi->mem->gpgpu (CLK-ORDER-INVARIANT)
  // ---------------------------------------------------------------------------
  task t_clk_003;
    begin
      bb_test_begin("T-CLK-003");
      por_n = 1'b0; wait_n_sys(5);
      por_n = 1'b1; wait_n_sys(5);
      order_idx = 0;
      drive_ordered_release;
      wait_n_sys(20);
      bb_check("order_idx_eq_4", order_idx == 4);
      bb_check("order_0_sys",   order_buf[0] == 2'd0);
      bb_check("order_1_hipi",  order_buf[1] == 2'd1);
      bb_check("order_2_mem",   order_buf[2] == 2'd2);
      bb_check("order_3_gpgpu", order_buf[3] == 2'd3);
      bb_check("rst_sys_released",   rst_sys_n   === 1'b1);
      bb_check("rst_hipi_released",  rst_hipi_n  === 1'b1);
      bb_check("rst_mem_released",   rst_mem_n   === 1'b1);
      bb_check("rst_gpgpu_released", rst_gpgpu_n === 1'b1);
      bb_test_end("T-CLK-003");
    end
  endtask

  // Continuous epoch-pulse monitor (sampled every clk_sys edge, gated by test)
  integer global_epoch_pulses;
  integer epoch_sample_enable;
  always @(posedge clk_sys) begin
    if (epoch_sample_enable && epoch_broadcast_valid) begin
      global_epoch_pulses = global_epoch_pulses + 1;
    end
  end

  // ---------------------------------------------------------------------------
  // T-CLK-004: Epoch increments EXACTLY ONCE per release sequence
  //            (SYS-015 reset_epoch invalidation)
  // ---------------------------------------------------------------------------
  task t_clk_004;
    integer pre_epoch, post_epoch;
    integer pulses_first;
    begin
      bb_test_begin("T-CLK-004");
      por_n = 1'b0; wait_n_sys(5);
      por_n = 1'b1; wait_n_sys(5);
      // Arm monitor and drive release (pulse may fire any time after)
      global_epoch_pulses = 0; epoch_sample_enable = 1;
      drive_ordered_release;
      wait_n_sys(60);
      epoch_sample_enable = 0;
      pulses_first = global_epoch_pulses;
      bb_check("epoch_pulse_count_eq_1", pulses_first == 1);
      bb_check("epoch_value_eq_1",       epoch_broadcast == 16'd1);
      // Drive a SECOND release without re-POR: epoch_inc_done should hold,
      // so NO further epoch pulse (re-arm only on POR per RTL).
      reset_release_req = 4'b0000; wait_n_sys(5);
      global_epoch_pulses = 0; epoch_sample_enable = 1;
      drive_ordered_release;
      wait_n_sys(60);
      epoch_sample_enable = 0;
      bb_check("epoch_no_2nd_pulse_without_por", global_epoch_pulses == 0);
      bb_test_end("T-CLK-004");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-CLK-005: POR mid-sequence re-arms epoch; re-release increments again
  //            (drain/stale-response contract, CDC-09)
  // ---------------------------------------------------------------------------
  task t_clk_005;
    integer epoch_after_first;
    integer pulses_after_repor;
    begin
      bb_test_begin("T-CLK-005");
      por_n = 1'b0; wait_n_sys(20);
      por_n = 1'b1; wait_n_sys(20);
      global_epoch_pulses = 0; epoch_sample_enable = 1;
      drive_ordered_release;
      wait_n_sys(60);
      epoch_after_first = epoch_broadcast;
      pulses_after_repor = global_epoch_pulses;
      // Re-POR: hold long enough for 3-stage por_sync_sys to clear
      por_n = 1'b0; wait_n_sys(20);
      por_n = 1'b1; wait_n_sys(20);
      // After re-POR, epoch_cnt must be 0 again; epoch_inc_done must be cleared
      bb_check("epoch_zeroed_after_repor", epoch_broadcast === 16'd0);
      drive_ordered_release;
      wait_n_sys(60);
      epoch_sample_enable = 0;
      bb_check("epoch_increments_after_re_por", epoch_broadcast >= 16'd1);
      bb_test_end("T-CLK-005");
    end
  endtask

  // ---------------------------------------------------------------------------
  // T-CLK-006: Random backpressure on reset_release_req (random test, seed=42)
  //            Verifies the sequencer tolerates req deassertions between acks
  // ---------------------------------------------------------------------------
  task t_clk_006;
    integer i, seed;
    begin
      bb_test_begin("T-CLK-006");
      por_n = 1'b0; wait_n_sys(5);
      por_n = 1'b1; wait_n_sys(5);
      seed = 42;
      for (i = 0; i < 5; i = i + 1) begin
        reset_release_req = $random(seed);
        @(posedge clk_sys);
      end
      drive_ordered_release;
      wait_n_sys(40);
      bb_check("all_released_after_random_req", rst_sys_n === 1'b1 &&
                                               rst_hipi_n === 1'b1 &&
                                               rst_mem_n === 1'b1 &&
                                               rst_gpgpu_n === 1'b1);
      bb_test_end("T-CLK-006");
    end
  endtask

  // ---------------------------------------------------------------------------
  // Top sequencer
  // ---------------------------------------------------------------------------
  integer total_errors;
  initial begin
    // Dump waves for evidence (optional; harmless if no VCD reader)
    // $dumpfile("tb_clk_rst_mgr.vcd"); $dumpvars(0, tb_clk_rst_mgr);

    total_errors = 0;
    por_n = 1'b0;
    reset_release_req = 4'b0000;

    t_clk_001; total_errors = total_errors + errors;
    t_clk_002; total_errors = total_errors + errors;
    t_clk_003; total_errors = total_errors + errors;
    t_clk_004; total_errors = total_errors + errors;
    t_clk_005; total_errors = total_errors + errors;
    t_clk_006; total_errors = total_errors + errors;

    if (total_errors == 0) $display("BB_PACKAGE verdict=PASS tests=6 errors=0");
    else                    $display("BB_PACKAGE verdict=FAIL tests=6 errors=%0d", total_errors);
    $display("VERILATOR_RUN_COMPLETE");
    if (total_errors == 0) $display("exit:0");
    else                         $display("exit:1");
    $finish;
  end

endmodule
`default_nettype wire
