`default_nettype none

module cbb_sram_1p_sva (
  input logic clk_i,
  input logic rst_ni,
  input logic rvalid_o,
  input logic err_o
);
  a_error_has_no_read_data: assert property (@(posedge clk_i)
    disable iff (!rst_ni) err_o |-> !rvalid_o);
endmodule

module cbb_secded_codec_sva #(
  parameter int unsigned DataWidth = 64,
  localparam int unsigned EccWidth = cbb_ecc_pkg::secded_ecc_width(DataWidth)
) (
  input logic [DataWidth-1:0] data_i,
  input logic [EccWidth-1:0]  code_i,
  input logic [EccWidth-1:0]  code_o,
  input logic [DataWidth-1:0] data_o,
  input logic                 correctable_o,
  input logic                 uncorrectable_o,
  input logic                 poison_o
);
  always_comb begin
    a_mutually_exclusive_classification:
      assert (!(correctable_o && uncorrectable_o));
    a_poison_matches_uncorrectable:
      assert (poison_o == uncorrectable_o);
    if (code_i == code_o) begin
      a_clean_round_trip: assert (data_o == data_i);
      a_clean_has_no_error: assert (!correctable_o && !uncorrectable_o);
    end
  end
endmodule

`default_nettype wire
