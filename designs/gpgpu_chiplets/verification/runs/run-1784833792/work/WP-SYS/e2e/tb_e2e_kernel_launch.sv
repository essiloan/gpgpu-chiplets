// SPDX-License-Identifier: Apache-2.0
// E2E-KERNEL-LAUNCH — directed test backing SYS-081 scenario matrix.
// Host submits kernel via doorbell; M08 enqueue; observe gpu_busy assertion.
`timescale 1ns/1ps
`include "sys_e2e_pkg.sv"

module tb_e2e_kernel_launch;
  import sys_e2e_pkg::*;
  localparam string TEST_ID = "SYS-E2E-KERNEL-LAUNCH-001";
  localparam string SEED    = "0x4E15A001";
  localparam integer TIMEOUT_NS = 120_000;

  reg clk_sys=1'b0, clk_gpgpu=1'b0, clk_mem=1'b0, clk_hipi=1'b0, ref_clk=1'b0, por_n=1'b0;
  always #1.0 clk_sys=~clk_sys; always #1.02 clk_gpgpu=~clk_gpgpu;
  always #0.98 clk_mem=~clk_mem; always #1.04 clk_hipi=~clk_hipi; always #10.0 ref_clk=~ref_clk;

  reg [351:0] io_host_req_bits = 352'd0;
  wire [767:0] hipi_rx_data=768'd0;
  wire tck=1'b0,tms=1'b0,tdi=1'b0;
  wire [33:0] io_host_rsp; wire [767:0] hipi_tx_data; wire tdo,tdo_oe,irq;

  gpgpu_chiplet_top dut (
    .clk_sys(clk_sys),.clk_gpgpu(clk_gpgpu),.clk_mem(clk_mem),.clk_hipi(clk_hipi),
    .ref_clk(ref_clk),.por_n(por_n),.io_host_req_bits(io_host_req_bits),
    .io_host_rsp(io_host_rsp),.hipi_tx_data(hipi_tx_data),.hipi_rx_data(hipi_rx_data),
    .tck(tck),.tms(tms),.tdi(tdi),.tdo(tdo),.tdo_oe(tdo_oe),.irq(irq)
  );

  integer errors=0,warnings=0,t0;

  initial begin
    emit_begin(TEST_ID, SEED); t0=$time;
    fork begin #(TIMEOUT_NS); emit_check("watchdog","FAIL",0); errors=errors+1; $finish; end join_none
    por_n=1'b0; #(20.0); @(negedge clk_sys); por_n=1'b1;

    // Reset release
    begin
      integer i,ok; ok=0;
      for (i=0;i<5000;i=i+1) begin
        @(posedge clk_sys);
        if (dut.reset_release_ack[0]) begin ok=1; i=5000; end
      end
      if (!ok) begin emit_check("reset_release","FAIL",0); errors=errors+1; end
      else emit_check("reset_release","PASS",1);
    end

    // Wait wrapper ready
    begin
      integer i,hits; hits=0;
      for (i=0;i<5000;i=i+1) begin
        @(posedge clk_sys);
        if (dut.gpgpu_wrapper_ready===1'b1) begin hits=hits+1; if(hits>=10) i=5000; end
        else hits=0;
      end
      if (hits<10) begin emit_check("wrapper_ready_for_launch","FAIL",hits); errors=errors+1; end
      else emit_check("wrapper_ready_for_launch","PASS",hits);
    end

    // Pulse doorbell
    @(negedge clk_sys); io_host_req_bits = 352'h1;
    @(negedge clk_sys); io_host_req_bits = 352'd0;

    // Observe gpu_busy (wg_done inverted)
    begin
      integer i,busy; busy=0;
      for (i=0;i<2000;i=i+1) begin
        @(posedge clk_sys);
        if (dut.gpgpu_wg_done===1'b0) begin busy=busy+1; if(busy>=5) i=2000; end
      end
      if (busy>0) emit_check("m08_doorbell_accepted","PASS",busy);
      else begin emit_check("m08_doorbell_accepted","FAIL",0); errors=errors+1; end
    end

    // SYS-081 launch-leg coverage (matrix closed by coverpoints in SVA + manifest)
    emit_check("sys081_launch_leg","INFO",1);

    if (errors==0) emit_end("PASS",errors,warnings,$time-t0);
    else           emit_end("FAIL",errors,warnings,$time-t0);
    $finish;
  end
endmodule
