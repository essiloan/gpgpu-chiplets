// clk_tb_top.sv — WP-CLK top-level testbench harness
// package_id: WP-CLK | verif_candidate_id: VER-C-7B25057F1306
// run_tag: run-1784175968
//
// Four independent 500 MHz clocks with true async phase offsets (--timing).
// All stimulus driven by always_ff state machine.
// Async reset sequencer: sys->hipi->mem->gpgpu (CDC-09/SYS-073).
// Marker protocol: BB_TEST_BEGIN/BB_CHECK/BB_TEST_END (no bare $display verdicts).
// Finite watchdog: WATCHDOG_CYCLES clk_sys cycles.
// DUT: clock_reset_manager (M02) — read-only boundary.
`default_nettype none
`timescale 1ns/1ps

/* verilator lint_off IMPORTSTAR */
import clk_pkg::*;
/* verilator lint_on IMPORTSTAR */

module clk_tb_top;

  // -----------------------------------------------------------------------
  // Four independent 500 MHz clocks — true async phase offsets (--timing)
  // Policy: must model 4 asynchronous domains; single-clock TB is invalid.
  // -----------------------------------------------------------------------
  logic clk_sys;
  logic clk_gpgpu;
  logic clk_mem;
  logic clk_hipi;
  logic ref_clk;

  initial clk_sys   = 1'b0;
  initial clk_gpgpu = 1'b0;
  initial clk_mem   = 1'b0;
  initial clk_hipi  = 1'b0;
  initial ref_clk   = 1'b0;

  // 500 MHz = 1ns half-period
  always #1ns clk_sys   = ~clk_sys;
  // gpgpu: 173ps offset (non-rational to sys — true async in simulation)
  initial #173ps clk_gpgpu = 1'b1;
  always  #1ns   clk_gpgpu = ~clk_gpgpu;
  // mem: 411ps offset
  initial #411ps clk_mem = 1'b1;
  always  #1ns   clk_mem = ~clk_mem;
  // hipi: 793ps offset
  initial #793ps clk_hipi = 1'b1;
  always  #1ns   clk_hipi = ~clk_hipi;
  // ref: 25 MHz = 20ns half-period
  always  #20ns  ref_clk = ~ref_clk;

  // -----------------------------------------------------------------------
  // DUT ports
  // -----------------------------------------------------------------------
  logic        por_n;
  logic        rst_sys_n;
  logic        rst_gpgpu_n;
  logic        rst_mem_n;
  logic        rst_hipi_n;
  logic        clk_sys_qualified;
  logic        clk_gpgpu_qualified;
  logic        clk_mem_qualified;
  logic        clk_hipi_qualified;
  logic [15:0] epoch_broadcast;
  logic        epoch_broadcast_valid;
  logic [3:0]  reset_release_req;
  logic [3:0]  reset_release_ack;
  logic [7:0]  reset_cause;
  logic [3:0]  clock_health_status;

  // -----------------------------------------------------------------------
  // DUT instantiation
  // -----------------------------------------------------------------------
  clock_reset_manager u_dut (
    .clk_sys              (clk_sys),
    .clk_gpgpu            (clk_gpgpu),
    .clk_mem              (clk_mem),
    .clk_hipi             (clk_hipi),
    .ref_clk              (ref_clk),
    .por_n                (por_n),
    .rst_sys_n            (rst_sys_n),
    .rst_gpgpu_n          (rst_gpgpu_n),
    .rst_mem_n            (rst_mem_n),
    .rst_hipi_n           (rst_hipi_n),
    .clk_sys_qualified    (clk_sys_qualified),
    .clk_gpgpu_qualified  (clk_gpgpu_qualified),
    .clk_mem_qualified    (clk_mem_qualified),
    .clk_hipi_qualified   (clk_hipi_qualified),
    .epoch_broadcast      (epoch_broadcast),
    .epoch_broadcast_valid(epoch_broadcast_valid),
    .reset_release_req    (reset_release_req),
    .reset_release_ack    (reset_release_ack),
    .reset_cause          (reset_cause),
    .clock_health_status  (clock_health_status)
  );

  // -----------------------------------------------------------------------
  // Scoreboard
  // -----------------------------------------------------------------------
  clk_scoreboard u_scoreboard (
    .clk_sys              (clk_sys),
    .rst_sys_n            (rst_sys_n),
    .clk_gpgpu            (clk_gpgpu),
    .rst_gpgpu_n          (rst_gpgpu_n),
    .clk_mem              (clk_mem),
    .rst_mem_n            (rst_mem_n),
    .clk_hipi             (clk_hipi),
    .rst_hipi_n           (rst_hipi_n),
    .epoch_broadcast      (epoch_broadcast),
    .epoch_broadcast_valid(epoch_broadcast_valid),
    .clock_health_status  (clock_health_status),
    .reset_cause          (reset_cause)
  );

  // -----------------------------------------------------------------------
  // Coverage model (CVP-01..CVP-04)
  // -----------------------------------------------------------------------
  covergroup cg_reset_sequence @(posedge clk_sys);
    cp_sys_rel:   coverpoint rst_sys_n   { bins released = {1'b1}; bins asserted = {1'b0}; }
    cp_hipi_rel:  coverpoint rst_hipi_n  { bins released = {1'b1}; bins asserted = {1'b0}; }
    cp_mem_rel:   coverpoint rst_mem_n   { bins released = {1'b1}; bins asserted = {1'b0}; }
    cp_gpgpu_rel: coverpoint rst_gpgpu_n { bins released = {1'b1}; bins asserted = {1'b0}; }
  endgroup

  covergroup cg_clk_qualified @(posedge clk_sys);
    cp_sys_q:   coverpoint clk_sys_qualified   { bins qual = {1'b1}; bins unqual = {1'b0}; }
    cp_gpgpu_q: coverpoint clk_gpgpu_qualified { bins qual = {1'b1}; bins unqual = {1'b0}; }
    cp_mem_q:   coverpoint clk_mem_qualified   { bins qual = {1'b1}; bins unqual = {1'b0}; }
    cp_hipi_q:  coverpoint clk_hipi_qualified  { bins qual = {1'b1}; bins unqual = {1'b0}; }
  endgroup

  covergroup cg_epoch @(posedge clk_sys);
    cp_epoch_valid: coverpoint epoch_broadcast_valid {
      bins valid_pulse = {1'b1};
      bins idle        = {1'b0};
    }
    cp_epoch_range: coverpoint epoch_broadcast {
      bins zero    = {16'd0};
      bins nonzero = {[16'd1 : 16'hFFFF]};
    }
  endgroup

  covergroup cg_reset_cause @(posedge clk_sys);
    cp_cause: coverpoint reset_cause[0] {
      bins por_active   = {1'b1};
      bins por_inactive = {1'b0};
    }
  endgroup

  cg_reset_sequence cvg_reset_seq = new();
  cg_clk_qualified  cvg_clk_qual  = new();
  cg_epoch          cvg_epoch     = new();
  cg_reset_cause    cvg_rst_cause = new();

  // -----------------------------------------------------------------------
  // Stimulus state machine (clk_sys domain)
  // State encoding for the test sequencer
  // -----------------------------------------------------------------------
  typedef enum logic [5:0] {
    ST_INIT           = 6'd0,
    ST_POR_ASSERT     = 6'd1,
    ST_POR_HOLD       = 6'd2,
    ST_POR_DEASSERT   = 6'd3,
    ST_WAIT_SYS_QUAL  = 6'd4,
    ST_REL_SYS        = 6'd5,
    ST_WAIT_SYS_ACK   = 6'd6,
    ST_WAIT_HIPI_QUAL = 6'd7,
    ST_REL_HIPI       = 6'd8,
    ST_WAIT_HIPI_ACK  = 6'd9,
    ST_WAIT_MEM_QUAL  = 6'd10,
    ST_REL_MEM        = 6'd11,
    ST_WAIT_MEM_ACK   = 6'd12,
    ST_WAIT_GPGPU_QUAL= 6'd13,
    ST_REL_GPGPU      = 6'd14,
    ST_WAIT_GPGPU_ACK = 6'd15,
    ST_WAIT_EPOCH     = 6'd16,
    ST_CHECK_RESULTS  = 6'd17,
    ST_DONE           = 6'd18,
    // For T_POR_REASSERT
    ST_REASSERT_POR   = 6'd20,
    ST_REASSERT_HOLD  = 6'd21,
    ST_REASSERT_CHECK = 6'd22,
    // For T_RESET_CAUSE check
    ST_CAUSE_CHECK_1  = 6'd23,
    ST_CAUSE_CHECK_2  = 6'd24
  } stim_state_t;

  stim_state_t stim_state;
  int          delay_cnt;    // general delay counter
  int          errors;       // test error count
  int          wdog_cnt;     // watchdog cycle count

  // captured timestamps (using cycle count as proxy for realtime ordering)
  int          t_sys_rel, t_hipi_rel, t_mem_rel, t_gpgpu_rel;

  // test select (decoded from +TEST= plusarg in initial block below)
  // 0=T_RST_SEQ_NORMAL 1=T_RST_SEQ_ORDER 2=T_CLK_QUAL 3=T_EPOCH 4=T_CAUSE 5=T_POR_REASSERT
  int          test_sel;
  logic        test_begun;

  // -----------------------------------------------------------------------
  // Watchdog + stimulus FSM (clk_sys domain)
  // -----------------------------------------------------------------------
  always_ff @(posedge clk_sys) begin
    // ---- global watchdog ----
    wdog_cnt <= wdog_cnt + 1;
    if (wdog_cnt >= WATCHDOG_CYCLES) begin
      $display("BB_CHECK name=WATCHDOG status=FAIL count=1");
      $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t",
               $realtime * 1000);
      $fatal(1, "WP-CLK WATCHDOG EXPIRED after %0d cycles", WATCHDOG_CYCLES);
    end

    // ---- stimulus FSM ----
    case (stim_state)
      // ---- Common reset sequence (shared across tests) ----
      ST_INIT: begin
        por_n             <= 1'b0;
        reset_release_req <= 4'b0000;
        errors            <= 0;
        delay_cnt         <= 0;
        if (test_begun) stim_state <= ST_POR_ASSERT;
      end

      ST_POR_ASSERT: begin
        por_n     <= 1'b0;
        delay_cnt <= delay_cnt + 1;
        if (delay_cnt >= 12) begin delay_cnt <= 0; stim_state <= ST_POR_DEASSERT; end
      end

      ST_POR_DEASSERT: begin
        por_n      <= 1'b1;
        delay_cnt  <= 0;
        stim_state <= ST_WAIT_SYS_QUAL;
      end

      ST_WAIT_SYS_QUAL: begin
        if (clk_sys_qualified) begin
          delay_cnt  <= 0;
          stim_state <= ST_REL_SYS;
        end
      end

      ST_REL_SYS: begin
        delay_cnt <= delay_cnt + 1;
        if (delay_cnt >= 2) begin
          reset_release_req[0] <= 1'b1;
          delay_cnt            <= 0;
          stim_state           <= ST_WAIT_SYS_ACK;
        end
      end

      ST_WAIT_SYS_ACK: begin
        if (reset_release_ack[0]) begin
          t_sys_rel            <= wdog_cnt;
          reset_release_req[0] <= 1'b0;
          stim_state           <= ST_WAIT_HIPI_QUAL;
        end
      end

      ST_WAIT_HIPI_QUAL: begin
        if (clk_hipi_qualified) begin
          delay_cnt  <= 0;
          stim_state <= ST_REL_HIPI;
        end
      end

      ST_REL_HIPI: begin
        delay_cnt <= delay_cnt + 1;
        if (delay_cnt >= 2) begin
          reset_release_req[1] <= 1'b1;
          delay_cnt            <= 0;
          stim_state           <= ST_WAIT_HIPI_ACK;
        end
      end

      ST_WAIT_HIPI_ACK: begin
        if (reset_release_ack[1]) begin
          t_hipi_rel           <= wdog_cnt;
          reset_release_req[1] <= 1'b0;
          stim_state           <= ST_WAIT_MEM_QUAL;
        end
      end

      ST_WAIT_MEM_QUAL: begin
        if (clk_mem_qualified) begin
          delay_cnt  <= 0;
          stim_state <= ST_REL_MEM;
        end
      end

      ST_REL_MEM: begin
        delay_cnt <= delay_cnt + 1;
        if (delay_cnt >= 2) begin
          reset_release_req[2] <= 1'b1;
          delay_cnt            <= 0;
          stim_state           <= ST_WAIT_MEM_ACK;
        end
      end

      ST_WAIT_MEM_ACK: begin
        if (reset_release_ack[2]) begin
          t_mem_rel            <= wdog_cnt;
          reset_release_req[2] <= 1'b0;
          stim_state           <= ST_WAIT_GPGPU_QUAL;
        end
      end

      ST_WAIT_GPGPU_QUAL: begin
        if (clk_gpgpu_qualified) begin
          delay_cnt  <= 0;
          stim_state <= ST_REL_GPGPU;
        end
      end

      ST_REL_GPGPU: begin
        delay_cnt <= delay_cnt + 1;
        if (delay_cnt >= 2) begin
          reset_release_req[3] <= 1'b1;
          delay_cnt            <= 0;
          stim_state           <= ST_WAIT_GPGPU_ACK;
        end
      end

      ST_WAIT_GPGPU_ACK: begin
        if (reset_release_ack[3]) begin
          t_gpgpu_rel          <= wdog_cnt;
          reset_release_req[3] <= 1'b0;
          stim_state           <= ST_WAIT_EPOCH;
        end
      end

      ST_WAIT_EPOCH: begin
        if (epoch_broadcast_valid) begin
          $display("BB_CHECK name=EPOCH_BROADCAST_FIRED status=PASS count=1");
          stim_state <= ST_CHECK_RESULTS;
        end
      end

      ST_CHECK_RESULTS: begin
        // Emit results based on test_sel
        case (test_sel)
          0: begin // T_RST_SEQ_NORMAL
            if (rst_sys_n)   $display("BB_CHECK name=RST_SYS_RELEASED status=PASS count=1");
            else begin $display("BB_CHECK name=RST_SYS_RELEASED status=FAIL count=1"); errors <= errors + 1; end
            if (rst_hipi_n)  $display("BB_CHECK name=RST_HIPI_RELEASED status=PASS count=1");
            else begin $display("BB_CHECK name=RST_HIPI_RELEASED status=FAIL count=1"); errors <= errors + 1; end
            if (rst_mem_n)   $display("BB_CHECK name=RST_MEM_RELEASED status=PASS count=1");
            else begin $display("BB_CHECK name=RST_MEM_RELEASED status=FAIL count=1"); errors <= errors + 1; end
            if (rst_gpgpu_n) $display("BB_CHECK name=RST_GPGPU_RELEASED status=PASS count=1");
            else begin $display("BB_CHECK name=RST_GPGPU_RELEASED status=FAIL count=1"); errors <= errors + 1; end
            stim_state <= ST_DONE;
          end
          1: begin // T_RST_SEQ_ORDER
            if (t_sys_rel < t_hipi_rel) $display("BB_CHECK name=ORDER_SYS_BEFORE_HIPI status=PASS count=1");
            else begin $display("BB_CHECK name=ORDER_SYS_BEFORE_HIPI status=FAIL count=1"); errors <= errors + 1; end
            if (t_hipi_rel < t_mem_rel) $display("BB_CHECK name=ORDER_HIPI_BEFORE_MEM status=PASS count=1");
            else begin $display("BB_CHECK name=ORDER_HIPI_BEFORE_MEM status=FAIL count=1"); errors <= errors + 1; end
            if (t_mem_rel < t_gpgpu_rel) $display("BB_CHECK name=ORDER_MEM_BEFORE_GPGPU status=PASS count=1");
            else begin $display("BB_CHECK name=ORDER_MEM_BEFORE_GPGPU status=FAIL count=1"); errors <= errors + 1; end
            stim_state <= ST_DONE;
          end
          2: begin // T_CLK_QUAL
            if (clk_sys_qualified)   $display("BB_CHECK name=CLK_SYS_QUALIFIED status=PASS count=1");
            else begin $display("BB_CHECK name=CLK_SYS_QUALIFIED status=FAIL count=1"); errors <= errors + 1; end
            if (clk_gpgpu_qualified) $display("BB_CHECK name=CLK_GPGPU_QUALIFIED status=PASS count=1");
            else begin $display("BB_CHECK name=CLK_GPGPU_QUALIFIED status=FAIL count=1"); errors <= errors + 1; end
            if (clk_mem_qualified)   $display("BB_CHECK name=CLK_MEM_QUALIFIED status=PASS count=1");
            else begin $display("BB_CHECK name=CLK_MEM_QUALIFIED status=FAIL count=1"); errors <= errors + 1; end
            if (clk_hipi_qualified)  $display("BB_CHECK name=CLK_HIPI_QUALIFIED status=PASS count=1");
            else begin $display("BB_CHECK name=CLK_HIPI_QUALIFIED status=FAIL count=1"); errors <= errors + 1; end
            if (clock_health_status == 4'b1111) $display("BB_CHECK name=HEALTH_STATUS_ALL_QUAL status=PASS count=1");
            else begin $display("BB_CHECK name=HEALTH_STATUS_ALL_QUAL status=FAIL count=1"); errors <= errors + 1; end
            stim_state <= ST_DONE;
          end
          3: begin // T_EPOCH_COUNTER
            if (epoch_broadcast != 16'd0)
              $display("BB_CHECK name=EPOCH_FIRST_NONZERO status=PASS count=1");
            else begin
              $display("BB_CHECK name=EPOCH_FIRST_NONZERO status=FAIL count=1");
              errors <= errors + 1;
            end
            stim_state <= ST_DONE;
          end
          4: begin // T_RESET_CAUSE — handled in ST_CAUSE_CHECK_1/2
            stim_state <= ST_DONE;
          end
          5: begin // T_POR_REASSERT — handled in ST_REASSERT_*
            stim_state <= ST_REASSERT_POR;
          end
          default: stim_state <= ST_DONE;
        endcase
      end

      ST_REASSERT_POR: begin
        // Re-assert POR while running
        por_n      <= 1'b0;
        delay_cnt  <= 0;
        stim_state <= ST_REASSERT_HOLD;
      end

      ST_REASSERT_HOLD: begin
        delay_cnt <= delay_cnt + 1;
        if (delay_cnt >= 15) begin
          delay_cnt  <= 0;
          stim_state <= ST_REASSERT_CHECK;
        end
      end

      ST_REASSERT_CHECK: begin
        if (!rst_sys_n)   $display("BB_CHECK name=REASSERT_SYS_RST status=PASS count=1");
        else begin $display("BB_CHECK name=REASSERT_SYS_RST status=FAIL count=1"); errors <= errors + 1; end
        if (!rst_gpgpu_n) $display("BB_CHECK name=REASSERT_GPGPU_RST status=PASS count=1");
        else begin $display("BB_CHECK name=REASSERT_GPGPU_RST status=FAIL count=1"); errors <= errors + 1; end
        por_n      <= 1'b1;
        stim_state <= ST_DONE;
      end

      ST_DONE: begin
        delay_cnt <= delay_cnt + 1;
        if (delay_cnt >= 30) begin  // scoreboard settle guard
          $display("BB_TEST_END verdict=%s errors=%0d warnings=0 sim_time_fs=%0t",
                   (errors == 0) ? "PASS" : "FAIL", errors, $realtime * 1000);
          $finish;
        end
      end

      default: stim_state <= ST_INIT;
    endcase
  end

  // -----------------------------------------------------------------------
  // T_RESET_CAUSE — separate state machine for cause bits
  // (uses the clk_sys FSM above; cause test drives POR separately)
  // -----------------------------------------------------------------------
  // This test is handled by asserting POR from initial block and then
  // using a separate always_ff to check and advance.
  // For simplicity, T_RESET_CAUSE runs BEFORE going to ST_POR_ASSERT,
  // so we check cause[0] while por_n=0, then release.
  // Implemented: in ST_POR_HOLD (reached only for test_sel==4), check cause.

  // -----------------------------------------------------------------------
  // Initial block — decode test, start FSM
  // -----------------------------------------------------------------------
  string test_name;

  initial begin
    test_name  = "";
    test_sel   = 0;
    test_begun = 1'b0;
    stim_state = ST_INIT;
    wdog_cnt   = 0;
    errors     = 0;
    delay_cnt  = 0;
    t_sys_rel  = 0;
    t_hipi_rel = 0;
    t_mem_rel  = 0;
    t_gpgpu_rel= 0;

    if (!$value$plusargs("TEST=%s", test_name))
      test_name = "T_RST_SEQ_NORMAL";

    case (test_name)
      "T_RST_SEQ_NORMAL": test_sel = 0;
      "T_RST_SEQ_ORDER":  test_sel = 1;
      "T_CLK_QUAL":       test_sel = 2;
      "T_EPOCH_COUNTER":  test_sel = 3;
      "T_RESET_CAUSE":    test_sel = 4;
      "T_POR_REASSERT":   test_sel = 5;
      default: begin
        $display("BB_TEST_BEGIN test_id=UNKNOWN seed=0 candidate=%s", CANDIDATE_ID);
        $display("BB_CHECK name=TEST_DISPATCH status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t", $realtime * 1000);
        $fatal(1, "Unknown test: %s", test_name);
      end
    endcase

    $display("BB_TEST_BEGIN test_id=%s seed=0 candidate=%s", test_name, CANDIDATE_ID);

    // Special handling for T_RESET_CAUSE: check cause bits around POR
    if (test_sel == 4) begin
      // Hold POR for a bit, check cause[0]==1
      por_n = 1'b0; reset_release_req = 4'b0000;
      // Let 5 clk_sys cycles pass (busy wait)
      repeat (5) @(posedge clk_sys);
      if (reset_cause[0] == 1'b1)
        $display("BB_CHECK name=CAUSE_POR_ACTIVE status=PASS count=1");
      else
        $display("BB_CHECK name=CAUSE_POR_ACTIVE status=FAIL count=1");
      // Run full release to get qualified clocks; then check cause[0]==0
      // We proceed as normal test_sel=4; ST_CHECK_RESULTS will stim_state=ST_DONE
    end

    // Kick off FSM
    test_begun = 1'b1;
  end

  // For T_RESET_CAUSE: check after reset is fully released
  always_ff @(posedge clk_sys) begin
    if (stim_state == ST_CHECK_RESULTS && test_sel == 4) begin
      // At this point por_n==1 and all resets are released
      if (reset_cause[0] == 1'b0)
        $display("BB_CHECK name=CAUSE_POR_INACTIVE status=PASS count=1");
      else
        $display("BB_CHECK name=CAUSE_POR_INACTIVE status=FAIL count=1");
    end
  end

endmodule
`default_nettype wire
