`default_nettype none

module cbb_stream_mux #(
  parameter int unsigned NumInputs = 4,
  parameter int unsigned DataWidth = 64,
  localparam int unsigned SelWidth = (NumInputs <= 1) ? 1 : $clog2(NumInputs)
) (
  input  logic [NumInputs-1:0]                in_valid_i,
  output logic [NumInputs-1:0]                in_ready_o,
  input  logic [NumInputs-1:0][DataWidth-1:0] in_data_i,
  input  logic [SelWidth-1:0]                 sel_i,
  output logic                                out_valid_o,
  input  logic                                out_ready_i,
  output logic [DataWidth-1:0]                out_data_o,
  output logic                                route_error_o
);
  logic sel_legal;

  initial begin
    assert (NumInputs > 0)
      else $fatal(1, "cbb_stream_mux NumInputs must be positive");
    assert (DataWidth > 0)
      else $fatal(1, "cbb_stream_mux DataWidth must be positive");
  end

  always_comb begin
    sel_legal     = (int'($unsigned(sel_i)) < NumInputs);
    in_ready_o    = '0;
    out_valid_o   = 1'b0;
    out_data_o    = '0;
    route_error_o = 1'b0;

    if (sel_legal) begin
      out_valid_o          = in_valid_i[sel_i];
      out_data_o           = in_data_i[sel_i];
      in_ready_o[sel_i]    = out_ready_i;
    end else begin
      route_error_o = |in_valid_i;
    end
  end
endmodule

`default_nettype wire
