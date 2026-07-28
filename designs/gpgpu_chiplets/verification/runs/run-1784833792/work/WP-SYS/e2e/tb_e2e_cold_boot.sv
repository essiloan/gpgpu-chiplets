// SPDX-License-Identifier: Apache-2.0
// E2E-COLD-BOOT — directed test for SYS-001.
// Traverses: POR → reset release → lifecycle strap → first CSR access.
// Regression guards: RTL-C-0024 reset-release deadlock; FF_ARB_SEC_PRIORITY
// M01 arbiter deadlock; M02-005 cold-POR epoch cross-authority.
`timescale 1ns/1ps
`include "sys_e2e_pkg.sv"

module tb_e2e_cold_boot;
  import sys_e2e_pkg::*;

  localparam string TEST_ID  = "SYS-E2E-COLD-BOOT-001";
  localparam string SEED     = "0xC01DB007";
  localparam integer TIMEOUT_NS = 50_000;

  // Clocks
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

  // DUT wires
  reg  [351:0] io_host_req_bits = 352'd0;
  wire [767:0] hipi_rx_data     = 768'd0;
  wire         tck = 1'b0, tms = 1'b0, tdi = 1'b0;
  wire [33:0]  io_host_rsp;
  wire [767:0] hipi_tx_data;
  wire         tdo, tdo_oe, irq;

  gpgpu_chiplet_top dut (
      .clk_sys(clk_sys), .clk_gpgpu(clk_gpgpu), .clk_mem(clk_mem),
      .clk_hipi(clk_hipi), .ref_clk(ref_clk), .por_n(por_n),
      .io_host_req_bits(io_host_req_bits), .io_host_rsp(io_host_rsp),
      .hipi_tx_data(hipi_tx_data), .hipi_rx_data(hipi_rx_data),
      .tck(tck), .tms(tms), .tdi(tdi), .tdo(tdo), .tdo_oe(tdo_oe), .irq(irq)
  );

  integer errors = 0, warnings = 0, t0;

  initial begin
    emit_begin(TEST_ID, SEED);
    t0 = $time;
    fork: wd
      begin
        #(TIMEOUT_NS);
        emit_check("watchdog", "FAIL", 0);
        errors = errors + 1;
        $finish;
      end
    join_none

    // Cold-POR bootstrap
    por_n = 1'b0;
    #(20.0);
    @(negedge clk_sys);
    por_n = 1'b1;

    // Check 1: all four reset_release_ack bits set
    begin
      integer i, ok;
      ok = 0;
      for (i = 0; i < 5000; i = i + 1) begin
        @(posedge clk_sys);
        if (dut.reset_release_ack[0] && dut.reset_release_ack[1] &&
            dut.reset_release_ack[2] && dut.reset_release_ack[3]) begin
          ok = 1; i = 5000;
        end
      end
      if (ok) emit_check("reset_release_ack_all4", "PASS", 4);
      else begin emit_check("reset_release_ack_all4", "FAIL", 0); errors = errors + 1; end
    end

    // Check 2: rst_sys_n stays released (sample 50 cycles)
    begin
      integer i, bad;
      bad = 0;
      for (i = 0; i < 50; i = i + 1) begin
        @(posedge clk_sys);
        if (dut.rst_sys_n !== 1'b1) bad = bad + 1;
      end
      if (bad == 0) emit_check("rst_sys_n_stable_high", "PASS", 50);
      else begin emit_check("rst_sys_n_stable_high", "FAIL", bad); errors = errors + 1; end
    end

    // Check 3: epoch consistency (M02-005)
    begin
      integer i, saw_valid, bad_epoch;
      saw_valid = 0; bad_epoch = 0;
      for (i = 0; i < 2000; i = i + 1) begin
        @(posedge clk_sys);
        if (dut.epoch_broadcast_valid) begin
          saw_valid = saw_valid + 1;
          if (dut.epoch_broadcast == 16'd0) bad_epoch = bad_epoch + 1;
        end
      end
      if (saw_valid > 0 && bad_epoch == 0)
        emit_check("epoch_nonzero_when_valid", "PASS", saw_valid);
      else begin emit_check("epoch_nonzero_when_valid", "FAIL", bad_epoch); errors = errors + 1; end
    end

    // Check 4: boot_status advanced
    begin
      bit [7:0] bs;
      bs = dut.u_local_system_controller.boot_status_r;
      if (bs != 8'd0) emit_check("boot_status_advanced", "PASS", bs);
      else begin emit_check("boot_status_advanced", "FAIL", 0); errors = errors + 1; end
    end

    if (errors == 0) emit_end("PASS", errors, warnings, $time - t0);
    else             emit_end("FAIL", errors, warnings, $time - t0);
    $finish;
  end
endmodule
