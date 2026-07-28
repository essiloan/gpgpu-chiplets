`default_nettype none

module cbb_stream_demux #(
  parameter int unsigned NumOutputs = 4,
  parameter int unsigned DataWidth = 64,
  localparam int unsigned RouteWidth = (NumOutputs <= 1) ? 1 : $clog2(NumOutputs)
) (
  input  logic                                  in_valid_i,
  output logic                                  in_ready_o,
  input  logic [DataWidth-1:0]                  in_data_i,
  input  logic [RouteWidth-1:0]                 route_i,
  output logic [NumOutputs-1:0]                 out_valid_o,
  input  logic [NumOutputs-1:0]                 out_ready_i,
  output logic [NumOutputs-1:0][DataWidth-1:0]  out_data_o,
  output logic                                  route_error_o
);
  logic route_legal;

  initial begin
    assert (NumOutputs > 0)
      else $fatal(1, "cbb_stream_demux NumOutputs must be positive");
    assert (DataWidth > 0)
      else $fatal(1, "cbb_stream_demux DataWidth must be positive");
  end

  always_comb begin
    route_legal  = (int'($unsigned(route_i)) < NumOutputs);
    in_ready_o   = 1'b0;
    out_valid_o  = '0;
    out_data_o   = '0;
    route_error_o = 1'b0;

    if (route_legal) begin
      in_ready_o              = out_ready_i[route_i];
      out_valid_o[route_i]    = in_valid_i;
      out_data_o[route_i]     = in_data_i;
    end else begin
      route_error_o = in_valid_i;
    end
  end
endmodule

`default_nettype wire
