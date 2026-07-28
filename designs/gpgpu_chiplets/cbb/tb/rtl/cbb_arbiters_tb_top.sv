`default_nettype none

module cbb_arbiters_tb_top (
  input  logic       clk_i,
  input  logic       rst_ni,
  input  logic [3:0] req_i,
  input  logic [3:0] mask_i,
  input  logic       consume_i,
  output logic [3:0] fixed_low_gnt_o,
  output logic [3:0] fixed_high_gnt_o,
  output logic [3:0] rr_gnt_o,
  output logic [1:0] rr_idx_o,
  output logic       rr_valid_o
);
  logic fixed_low_valid;
  logic fixed_high_valid;
  logic [1:0] fixed_low_idx;
  logic [1:0] fixed_high_idx;

  cbb_fixed_priority_arbiter #(
    .NumReq(4),
    .HighIndexPriority(1'b0)
  ) u_fixed_low (
    .req_i(req_i),
    .mask_i(mask_i),
    .gnt_o(fixed_low_gnt_o),
    .grant_valid_o(fixed_low_valid),
    .grant_idx_o(fixed_low_idx)
  );

  cbb_fixed_priority_arbiter #(
    .NumReq(4),
    .HighIndexPriority(1'b1)
  ) u_fixed_high (
    .req_i(req_i),
    .mask_i(mask_i),
    .gnt_o(fixed_high_gnt_o),
    .grant_valid_o(fixed_high_valid),
    .grant_idx_o(fixed_high_idx)
  );

  cbb_round_robin_arbiter #(
    .NumReq(4)
  ) u_round_robin (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .req_i(req_i),
    .mask_i(mask_i),
    .consume_i(consume_i),
    .gnt_o(rr_gnt_o),
    .grant_valid_o(rr_valid_o),
    .grant_idx_o(rr_idx_o)
  );
endmodule

`default_nettype wire
