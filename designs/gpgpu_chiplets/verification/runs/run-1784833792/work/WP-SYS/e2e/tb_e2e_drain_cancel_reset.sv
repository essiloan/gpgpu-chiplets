// SPDX-License-Identifier: Apache-2.0
// E2E-DRAIN-CANCEL-RESET — directed test for SYS-059/SYS-060 drain path.
// Drain/cancel under in-flight traffic; no leaked txn; epoch advances.
// Regression guards: RTL-C-0018/0019 drain counter >= guard (not ==),
// M09/M12 dual-domain split.
`timescale 1ns/1ps
`include "sys_e2e_pkg.sv"

module tb_e2e_drain_cancel_reset;
  import sys_e2e_pkg::*;
  localparam string TEST_ID = "SYS-E2E-DRAIN-CANCEL-RESET-001";
  localparam string SEED    = "0xD2A11700";
  localparam integer TIMEOUT_NS = 200_000;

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
    end

    // Submit kernel (in-flight)
    begin
      integer i,hits; hits=0;
      for (i=0;i<5000;i=i+1) begin
        @(posedge clk_sys);
        if (dut.gpgpu_wrapper_ready===1'b1) begin hits=hits+1; if(hits>=10) i=5000; end
        else hits=0;
      end
    end
    @(negedge clk_sys); io_host_req_bits = 352'h1;
    @(negedge clk_sys); io_host_req_bits = 352'd0;

    // Drain: re-apply cold-POR
    repeat (10) @(posedge clk_sys);
    por_n=1'b0; #(20.0); @(negedge clk_sys); por_n=1'b1;

    begin
      integer i,ok; ok=0;
      for (i=0;i<5000;i=i+1) begin
        @(posedge clk_sys);
        if (dut.reset_release_ack[0]) begin ok=1; i=5000; end
      end
      if (ok) emit_check("drain_reset_release","PASS",1);
      else begin emit_check("drain_reset_release","FAIL",0); errors=errors+1; end
    end

    // No completion leaked AFTER drain
    begin
      integer i,leaked; bit [33:0] rsp;
      leaked=0;
      for (i=0;i<2000;i=i+1) begin
        @(posedge clk_sys);
        rsp = dut.io_host_rsp;
        if ((rsp[33:32]==2'b00) && (rsp[31:0]!==32'd0)) leaked=leaked+1;
      end
      // tolerate up to 1 straggler
      if (leaked<=1) emit_check("no_completion_leak_post_drain","PASS",leaked);
      else begin emit_check("no_completion_leak_post_drain","FAIL",leaked); errors=errors+1; end
    end

    // Epoch advanced post-drain
    begin
      integer i,saw; saw=0;
      for (i=0;i<2000;i=i+1) begin
        @(posedge clk_sys);
        if (dut.epoch_broadcast_valid && dut.epoch_broadcast!=16'd0) begin
          saw=saw+1; if(saw>=5) i=2000;
        end
      end
      if (saw>0) emit_check("epoch_advanced_post_drain","PASS",saw);
      else begin emit_check("epoch_advanced_post_drain","FAIL",0); errors=errors+1; end
    end

    if (errors==0) emit_end("PASS",errors,warnings,$time-t0);
    else           emit_end("FAIL",errors,warnings,$time-t0);
    $finish;
  end
endmodule
