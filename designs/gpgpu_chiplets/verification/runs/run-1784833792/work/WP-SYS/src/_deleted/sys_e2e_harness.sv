// SPDX-License-Identifier: Apache-2.0
// WP-SYS E2E testbench harness — a single MODULE that contains the clock
// generators, POR control, marker protocol, watchdog, and the DUT instance.
// Each E2E TB instantiates THIS module as a child and drives a scenario
// via its task API.
//
// Putting the clock regs and DUT instance inside a module avoids the
// "always at include site" pitfall and gives a clean hierarchical anchor
// (sys_e2e_harness) for all internal probes.
`timescale 1ns/1ps
`ifndef SYS_E2E_HARNESS_SV
`define SYS_E2E_HARNESS_SV

module sys_e2e_harness;

  // -------------------------------------------------------------------------
  // Clocks + reset
  // -------------------------------------------------------------------------
  reg clk_sys  = 1'b0;
  reg clk_gpgpu = 1'b0;
  reg clk_mem  = 1'b0;
  reg clk_hipi = 1'b0;
  reg ref_clk  = 1'b0;
  reg por_n    = 1'b0;

  always #1.0  clk_sys  = ~clk_sys;
  always #1.02 clk_gpgpu = ~clk_gpgpu;
  always #0.98 clk_mem  = ~clk_mem;
  always #1.04 clk_hipi = ~clk_hipi;
  always #10.0 ref_clk  = ~ref_clk;

  // -------------------------------------------------------------------------
  // DUT wires
  // -------------------------------------------------------------------------
  wire [351:0] io_host_req_bits_w;
  wire [767:0] hipi_rx_data_w = 768'd0;
  wire         tck_w = 1'b0;
  wire         tms_w = 1'b0;
  wire         tdi_w = 1'b0;

  wire [33:0]  io_host_rsp_w;
  wire [767:0] hipi_tx_data_w;
  wire         tdo_w;
  wire         tdo_oe_w;
  wire         irq_w;

  // io_host_req_bits driven by TB via force/release on the DUT port; default 0.
  reg [351:0] io_host_req_bits_r = 352'd0;
  assign io_host_req_bits_w = io_host_req_bits_r;

  // -------------------------------------------------------------------------
  // DUT instance
  // -------------------------------------------------------------------------
  gpgpu_chiplet_top dut (
      .clk_sys         (clk_sys),
      .clk_gpgpu       (clk_gpgpu),
      .clk_mem         (clk_mem),
      .clk_hipi        (clk_hipi),
      .ref_clk         (ref_clk),
      .por_n           (por_n),
      .io_host_req_bits(io_host_req_bits_w),
      .io_host_rsp     (io_host_rsp_w),
      .hipi_tx_data    (hipi_tx_data_w),
      .hipi_rx_data    (hipi_rx_data_w),
      .tck             (tck_w),
      .tms             (tms_w),
      .tdi             (tdi_w),
      .tdo             (tdo_w),
      .tdo_oe          (tdo_oe_w),
      .irq             (irq_w)
  );

  // -------------------------------------------------------------------------
  // Marker protocol (evidence-model.md §5)
  // -------------------------------------------------------------------------
  task sys_emit_begin(input string test_id, input string seed,
                      input string candidate, input string run_tag,
                      input string package_id);
    $display("BB_TEST_BEGIN test_id=%0s seed=%0s candidate=%0s run_tag=%0s package_id=%0s",
             test_id, seed, candidate, run_tag, package_id);
  endtask
  task sys_emit_check(input string name, input string status, input integer count);
    $display("BB_CHECK name=%0s status=%0s count=%0d", name, status, count);
  endtask
  task sys_emit_end(input string verdict, input integer errors,
                    input integer warnings, input integer sim_time_fs);
    $display("BB_TEST_END verdict=%0s errors=%0d warnings=%0d sim_time_fs=%0d",
             verdict, errors, warnings, sim_time_fs);
  endtask

  // -------------------------------------------------------------------------
  // Cold-POR bootstrap
  // -------------------------------------------------------------------------
  task sys_apply_cold_por;
    begin
      por_n = 1'b0;
      #(20.0);
      @(negedge clk_sys);
      por_n = 1'b1;
    end
  endtask

  // -------------------------------------------------------------------------
  // Bounded waits
  // -------------------------------------------------------------------------
  function integer sys_wait_reset_release(input integer max_cycles);
    integer i;
    begin
      for (i = 0; i < max_cycles; i = i + 1) begin
        @(posedge clk_sys);
        if (dut.reset_release_ack[0] && dut.reset_release_ack[1] &&
            dut.reset_release_ack[2] && dut.reset_release_ack[3]) begin
          return 1;
        end
      end
      return 0;
    end
  endfunction

  function integer sys_wait_wrapper_ready(input integer max_cycles);
    integer i; integer hits;
    begin
      hits = 0;
      for (i = 0; i < max_cycles; i = i + 1) begin
        @(posedge clk_sys);
        if (dut.gpgpu_wrapper_ready === 1'b1) begin
          hits = hits + 1;
          if (hits >= 10) return 1;
        end else hits = 0;
      end
      return (hits >= 10) ? 1 : 0;
    end
  endfunction

  // Drive the doorbell for one clk_sys cycle (field-0 valid).
  task sys_pulse_doorbell;
    begin
      @(negedge clk_sys);
      io_host_req_bits_r = 352'h1;
      @(negedge clk_sys);
      io_host_req_bits_r = 352'd0;
    end
  endtask

endmodule

`endif // SYS_E2E_HARNESS_SV
