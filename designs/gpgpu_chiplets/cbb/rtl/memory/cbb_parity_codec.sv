`default_nettype none

module cbb_parity_codec #(
  parameter int unsigned DataWidth = 64,
  parameter bit EvenParity = 1'b1
) (
  input  logic [DataWidth-1:0] data_i,
  input  logic                 parity_i,
  output logic                 parity_o,
  output logic                 error_o
);
  logic expected_total_parity;

  initial begin
    assert (DataWidth > 0)
      else $fatal(1, "cbb_parity_codec DataWidth must be positive");
  end

  always_comb begin
    expected_total_parity = EvenParity ? 1'b0 : 1'b1;
    parity_o = EvenParity ? ^data_i : ~^data_i;
    error_o  = ((^data_i) ^ parity_i) != expected_total_parity;
  end
endmodule

`default_nettype wire
