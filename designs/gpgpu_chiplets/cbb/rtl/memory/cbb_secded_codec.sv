// Generic extended-Hamming SECDED codec. It guarantees correction of one
// codeword bit and detection of two codeword bits. Higher multiplicities are
// outside the SECDED guarantee and must not be classified as signoff coverage.

`default_nettype none

module cbb_secded_codec #(
  parameter int unsigned DataWidth = 64,
  localparam int unsigned ParityWidth = cbb_ecc_pkg::secded_parity_width(DataWidth),
  localparam int unsigned EccWidth = ParityWidth + 1,
  localparam int unsigned HammingWidth = DataWidth + ParityWidth
) (
  input  logic [DataWidth-1:0] data_i,
  input  logic [EccWidth-1:0]  code_i,
  output logic [EccWidth-1:0]  code_o,
  output logic [DataWidth-1:0] data_o,
  output logic [EccWidth-1:0]  syndrome_o,
  output logic                 correctable_o,
  output logic                 uncorrectable_o,
  output logic                 poison_o
);
  function automatic bit is_power_of_two(input int unsigned value);
    return (value != 0) && ((value & (value - 1)) == 0);
  endfunction

  function automatic logic [EccWidth-1:0] encode_secded(
      input logic [DataWidth-1:0] data);
    logic [HammingWidth:1] hamming;
    logic parity;
    int unsigned data_index;

    hamming = '0;
    encode_secded = '0;
    data_index = 0;
    for (int unsigned enc_pos = 1; enc_pos <= HammingWidth; enc_pos++) begin
      if (!is_power_of_two(enc_pos)) begin
        hamming[enc_pos] = data[data_index];
        data_index++;
      end
    end

    for (int unsigned enc_parity_index = 0;
         enc_parity_index < ParityWidth; enc_parity_index++) begin
      parity = 1'b0;
      for (int unsigned enc_check_pos = 1;
           enc_check_pos <= HammingWidth; enc_check_pos++) begin
        if ((enc_check_pos & (1 << enc_parity_index)) != 0) begin
          parity ^= hamming[enc_check_pos];
        end
      end
      hamming[1 << enc_parity_index] = parity;
      encode_secded[enc_parity_index] = parity;
    end
    encode_secded[ParityWidth] = ^hamming;
  endfunction

  initial begin
    assert (DataWidth >= 2)
      else $fatal(1, "cbb_secded_codec DataWidth must be >= 2");
  end

  always_comb begin : p_decode
    logic [HammingWidth:1] received;
    logic [HammingWidth:1] corrected;
    logic [ParityWidth-1:0] syndrome;
    logic parity;
    logic overall_mismatch;
    int unsigned data_index;
    int unsigned syndrome_value;

    code_o          = encode_secded(data_i);
    data_o          = '0;
    syndrome_o      = '0;
    correctable_o   = 1'b0;
    uncorrectable_o = 1'b0;
    poison_o        = 1'b0;
    received        = '0;
    corrected       = '0;
    syndrome        = '0;
    data_index      = 0;

    for (int unsigned dec_pos = 1; dec_pos <= HammingWidth; dec_pos++) begin
      if (is_power_of_two(dec_pos)) begin
        for (int unsigned dec_parity_index = 0;
             dec_parity_index < ParityWidth; dec_parity_index++) begin
          if (dec_pos == (1 << dec_parity_index)) begin
            received[dec_pos] = code_i[dec_parity_index];
          end
        end
      end else begin
        received[dec_pos] = data_i[data_index];
        data_index++;
      end
    end

    for (int unsigned syndrome_index = 0;
         syndrome_index < ParityWidth; syndrome_index++) begin
      parity = 1'b0;
      for (int unsigned syndrome_pos = 1;
           syndrome_pos <= HammingWidth; syndrome_pos++) begin
        if ((syndrome_pos & (1 << syndrome_index)) != 0) begin
          parity ^= received[syndrome_pos];
        end
      end
      syndrome[syndrome_index] = parity;
    end

    overall_mismatch = (^received) ^ code_i[ParityWidth];
    syndrome_o = {overall_mismatch, syndrome};
    corrected = received;
    syndrome_value = int'($unsigned(syndrome));

    if (overall_mismatch) begin
      if (syndrome == '0) begin
        correctable_o = 1'b1;
      end else if (syndrome_value <= HammingWidth) begin
        corrected[syndrome_value] = ~corrected[syndrome_value];
        correctable_o = 1'b1;
      end else begin
        uncorrectable_o = 1'b1;
      end
    end else if (syndrome != '0) begin
      uncorrectable_o = 1'b1;
    end

    data_index = 0;
    for (int unsigned out_pos = 1; out_pos <= HammingWidth; out_pos++) begin
      if (!is_power_of_two(out_pos)) begin
        data_o[data_index] = corrected[out_pos];
        data_index++;
      end
    end
    poison_o = uncorrectable_o;
  end
endmodule

`default_nettype wire
