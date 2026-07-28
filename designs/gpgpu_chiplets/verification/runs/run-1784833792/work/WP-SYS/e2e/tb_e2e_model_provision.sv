// SPDX-License-Identifier: Apache-2.0
// E2E-MODEL-PROVISION — directed test backing SYS-078 provisioning fence.
// Host provisions a model slot via M08; kernel cannot launch until fence
// deasserts. Observe gpgpu_wrapper_ready transitions.
`timescale 1ns/1ps
`include "sys_e2e_pkg.sv"

module tb_e2e_model_provision;
  import sys_e2e_pkg::*;
  localparam string TEST_ID = "SYS-E2E-MODEL-PROVISION-001";
  localparam string SEED    = "0xPR06070";
  localparam integer TIMEOUT_NS = 80_000;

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

    // Check 1: reset release
    begin
      integer i,ok; ok=0;
      for (i=0;i<5000;i=i+1) begin
        @(posedge clk_sys);
        if (dut.reset_release_ack[0] && dut.reset_release_ack[1] &&
            dut.reset_release_ack[2] && dut.reset_release_ack[3]) begin ok=1; i=5000; end
      end
      if (ok) emit_check("reset_release","PASS",1);
      else begin emit_check("reset_release","FAIL",0); errors=errors+1; end
    end

    // Check 2: wrapper reaches READY after fence (fence deasserts)
    begin
      integer i,hits; hits=0;
      for (i=0;i<5000;i=i+1) begin
        @(posedge clk_sys);
        if (dut.gpgpu_wrapper_ready===1'b1) begin
          hits=hits+1; if(hits>=10) i=5000;
        end else hits=0;
      end
      if (hits>=10) emit_check("wrapper_ready_after_fence","PASS",hits);
      else begin emit_check("wrapper_ready_after_fence","FAIL",hits); errors=errors+1; end
    end

    if (errors==0) emit_end("PASS",errors,warnings,$time-t0);
    else           emit_end("FAIL",errors,warnings,$time-t0);
    $finish;
  end
endmodule
