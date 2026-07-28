`default_nettype none

module cbb_integrity_tb_top (
  input  logic [31:0] data_i,
  input  logic [6:0]  code_i,
  output logic [6:0]  code_o,
  output logic [31:0] corrected_data_o,
  output logic [6:0]  syndrome_o,
  output logic        correctable_o,
  output logic        uncorrectable_o,
  output logic        poison_o,
  input  logic        parity_i,
  output logic        parity_o,
  output logic        parity_error_o
);
  cbb_secded_codec #(
    .DataWidth(32)
  ) u_secded (
    .data_i(data_i),
    .code_i(code_i),
    .code_o(code_o),
    .data_o(corrected_data_o),
    .syndrome_o(syndrome_o),
    .correctable_o(correctable_o),
    .uncorrectable_o(uncorrectable_o),
    .poison_o(poison_o)
  );

  cbb_parity_codec #(
    .DataWidth(32),
    .EvenParity(1'b1)
  ) u_parity (
    .data_i(data_i),
    .parity_i(parity_i),
    .parity_o(parity_o),
    .error_o(parity_error_o)
  );
endmodule

`default_nettype wire
