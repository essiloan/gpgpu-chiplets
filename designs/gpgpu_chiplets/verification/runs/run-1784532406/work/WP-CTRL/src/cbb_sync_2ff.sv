// cbb_sync_2ff.sv -- WP-CTRL simulation stub for jtag_tap_debug_gateway (M16)
// 2-FF synchroniser (parameterised width/stages). Port interface matches the CBB
// instantiated by jtag_tap_debug_gateway. Simulation-only; no frozen-RTL edit.
`default_nettype none
`timescale 1ns/1ps

module cbb_sync_2ff #(
  parameter int unsigned Width      = 1,
  parameter int unsigned Stages     = 2,
  parameter logic        ResetValue = 1'b0
) (
  input  logic             clk_dst_i,
  input  logic             rst_dst_ni,
  input  logic [Width-1:0] d_async_i,
  output logic [Width-1:0] q_sync_o
);
  logic [Width-1:0] stage [0:Stages-1];

  genvar s;
  generate
    for (s = 0; s < Stages; s++) begin : gen_stages
      always_ff @(posedge clk_dst_i or negedge rst_dst_ni) begin
        if (!rst_dst_ni)
          stage[s] <= {Width{ResetValue}};
        else if (s == 0)
          stage[s] <= d_async_i;
        else
          stage[s] <= stage[s-1];
      end
    end
  endgenerate

  assign q_sync_o = stage[Stages-1];
endmodule
`default_nettype wire
