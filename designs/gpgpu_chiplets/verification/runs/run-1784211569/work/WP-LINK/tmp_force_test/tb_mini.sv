`timescale 1ns/1ps
module tb_mini;
  logic clk, rst_n;
  logic [3:0] q;
  initial clk = 0;
  always #5 clk = ~clk;
  dut_mini u_dut(.clk(clk),.rst_n(rst_n),.q(q));
  initial begin
    rst_n = 0; #12; rst_n = 1;
    #20;
    force tb_mini.u_dut.q = 4'hA;
    #20;
    release tb_mini.u_dut.q;
    #10;
    $display("q_after_release=%0d", q);
    $finish;
  end
endmodule
