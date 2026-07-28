`default_nettype none
`timescale 1ns/1ps
module dut_mini(input logic clk, input logic rst_n, output logic [3:0] q);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) q <= 4'd0;
    else        q <= q + 1;
endmodule
`default_nettype wire
