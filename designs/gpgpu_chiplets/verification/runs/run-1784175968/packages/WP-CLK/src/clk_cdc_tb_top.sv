// clk_cdc_tb_top.sv — WP-CLK CDC tests top (separate from M02 reset tests)
// package_id: WP-CLK | verif_candidate_id: VER-C-7B25057F1306
// run_tag: run-1784175968
//
// Instantiates clk_cdc_tests and drives the test dispatch.
// All four 500 MHz clocks generated independently (async).
`default_nettype none
`timescale 1ns/1ps

import clk_pkg::*;

module clk_cdc_tb_top;

  // -----------------------------------------------------------------------
  // Four independent 500 MHz clocks
  // -----------------------------------------------------------------------
  logic clk_sys;
  logic clk_gpgpu;
  logic clk_mem;
  logic clk_hipi;

  initial clk_sys   = 1'b0;
  initial clk_gpgpu = 1'b0;
  initial clk_mem   = 1'b0;
  initial clk_hipi  = 1'b0;

  always #(CLK_PERIOD_PS/2 * 1ps) clk_sys   = ~clk_sys;
  initial #173ps clk_gpgpu = 1'b1;
  always #(CLK_PERIOD_PS/2 * 1ps) clk_gpgpu = ~clk_gpgpu;
  initial #411ps clk_mem   = 1'b1;
  always #(CLK_PERIOD_PS/2 * 1ps) clk_mem   = ~clk_mem;
  initial #793ps clk_hipi  = 1'b1;
  always #(CLK_PERIOD_PS/2 * 1ps) clk_hipi  = ~clk_hipi;

  // -----------------------------------------------------------------------
  // Resets
  // -----------------------------------------------------------------------
  logic rst_sys_n;
  logic rst_gpgpu_n;
  logic rst_mem_n;
  logic rst_hipi_n;

  // Simple synchronous reset deassert for CDC tests
  int rst_cnt;
  initial begin
    rst_sys_n   = 1'b0;
    rst_gpgpu_n = 1'b0;
    rst_mem_n   = 1'b0;
    rst_hipi_n  = 1'b0;
    rst_cnt = 0;
  end

  always_ff @(posedge clk_sys) begin
    if (rst_cnt < 20) rst_cnt <= rst_cnt + 1;
    else              rst_sys_n <= 1'b1;
  end
  always_ff @(posedge clk_gpgpu) begin
    if (!rst_sys_n) rst_gpgpu_n <= 1'b0;
    else            rst_gpgpu_n <= 1'b1;
  end
  always_ff @(posedge clk_mem) begin
    if (!rst_sys_n) rst_mem_n <= 1'b0;
    else            rst_mem_n <= 1'b1;
  end
  always_ff @(posedge clk_hipi) begin
    if (!rst_sys_n) rst_hipi_n <= 1'b0;
    else            rst_hipi_n <= 1'b1;
  end

  // -----------------------------------------------------------------------
  // CDC tests instantiation
  // -----------------------------------------------------------------------
  clk_cdc_tests u_cdc_tests (
    .clk_sys    (clk_sys),
    .clk_gpgpu  (clk_gpgpu),
    .clk_mem    (clk_mem),
    .clk_hipi   (clk_hipi),
    .rst_sys_n  (rst_sys_n),
    .rst_gpgpu_n(rst_gpgpu_n),
    .rst_mem_n  (rst_mem_n),
    .rst_hipi_n (rst_hipi_n)
  );

  // -----------------------------------------------------------------------
  // Finite watchdog
  // -----------------------------------------------------------------------
  int wdog_cnt;
  initial wdog_cnt = 0;
  always_ff @(posedge clk_sys) begin
    wdog_cnt <= wdog_cnt + 1;
    if (wdog_cnt >= WATCHDOG_CYCLES) begin
      $display("BB_CHECK name=CDC_WATCHDOG status=FAIL count=1");
      $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t",
               $realtime * 1000);
      $fatal(1, "WP-CLK CDC watchdog expired");
    end
  end

  // -----------------------------------------------------------------------
  // Test dispatch
  // -----------------------------------------------------------------------
  string test_name;
  int errors_total;

  initial begin
    if (!$value$plusargs("TEST=%s", test_name))
      test_name = "T_CDC_ALL";
    errors_total = 0;
  end

  initial begin
    // Wait for resets
    @(posedge clk_sys iff rst_sys_n);
    repeat (5) @(posedge clk_sys);

    case (test_name)
      "T_CDC01_DOORBELL": begin
        automatic int e; u_cdc_tests.t_cdc01_doorbell(4, e); errors_total += e;
      end
      "T_CDC02_FILL": begin
        automatic int e; u_cdc_tests.t_cdc02_fifo_fill(16, e); errors_total += e;
      end
      "T_CDC02_EPOCH": begin
        automatic int e; u_cdc_tests.t_cdc02_epoch_mismatch(e); errors_total += e;
      end
      "T_CDC03_BURST": begin
        automatic int e; u_cdc_tests.t_cdc03_burst_fill(8, 16, e); errors_total += e;
      end
      "T_CDC04_READ": begin
        automatic int e; u_cdc_tests.t_cdc04_read_response(e); errors_total += e;
      end
      "T_CDC05_STICKY": begin
        automatic int e; u_cdc_tests.t_cdc05_sticky_event(e); errors_total += e;
      end
      "T_CDC09_DRAIN": begin
        automatic int e; u_cdc_tests.t_cdc09_drain_before_por(e); errors_total += e;
      end
      "T_CDC11_SB": begin
        automatic int e; u_cdc_tests.t_cdc11_sideband_sync(e); errors_total += e;
      end
      "T_CDC12_HB": begin
        automatic int e; u_cdc_tests.t_cdc12_heartbeat(e); errors_total += e;
      end
      "T_CDC_ALL": begin
        // Run all CDC tests in sequence
        begin
          automatic int e;
          u_cdc_tests.t_cdc01_doorbell(4, e);       errors_total += e;
          u_cdc_tests.t_cdc02_fifo_fill(16, e);     errors_total += e;
          u_cdc_tests.t_cdc02_epoch_mismatch(e);    errors_total += e;
          u_cdc_tests.t_cdc03_burst_fill(8, 16, e); errors_total += e;
          u_cdc_tests.t_cdc04_read_response(e);     errors_total += e;
          u_cdc_tests.t_cdc05_sticky_event(e);      errors_total += e;
          u_cdc_tests.t_cdc09_drain_before_por(e);  errors_total += e;
          u_cdc_tests.t_cdc11_sideband_sync(e);     errors_total += e;
          u_cdc_tests.t_cdc12_heartbeat(e);         errors_total += e;
        end
      end
      default: begin
        $display("BB_TEST_BEGIN test_id=UNKNOWN_CDC seed=0 candidate=%s", CANDIDATE_ID);
        $display("BB_CHECK name=TEST_DISPATCH status=FAIL count=1");
        $display("BB_TEST_END verdict=FAIL errors=1 warnings=0 sim_time_fs=%0t",
                 $realtime * 1000);
        errors_total = 1;
      end
    endcase

    $finish;
  end

endmodule
`default_nettype wire
