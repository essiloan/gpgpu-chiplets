`default_nettype none

module cbb_stream_router_tb_top (
  input  logic [2:0]        mux_valid_i,
  output logic [2:0]        mux_ready_o,
  input  logic [47:0]       mux_data_flat_i,
  input  logic [1:0]        mux_sel_i,
  output logic              mux_valid_o,
  input  logic              mux_ready_i,
  output logic [15:0]       mux_data_o,
  output logic              mux_error_o,
  input  logic              demux_valid_i,
  output logic              demux_ready_o,
  input  logic [15:0]       demux_data_i,
  input  logic [1:0]        demux_route_i,
  output logic [2:0]        demux_valid_o,
  input  logic [2:0]        demux_ready_i,
  output logic [47:0]       demux_data_flat_o,
  output logic              demux_error_o
);
  logic [2:0][15:0] mux_data;
  logic [2:0][15:0] demux_data;

  assign mux_data = mux_data_flat_i;
  assign demux_data_flat_o = demux_data;

  cbb_stream_mux #(
    .NumInputs(3),
    .DataWidth(16)
  ) u_mux (
    .in_valid_i(mux_valid_i),
    .in_ready_o(mux_ready_o),
    .in_data_i(mux_data),
    .sel_i(mux_sel_i),
    .out_valid_o(mux_valid_o),
    .out_ready_i(mux_ready_i),
    .out_data_o(mux_data_o),
    .route_error_o(mux_error_o)
  );

  cbb_stream_demux #(
    .NumOutputs(3),
    .DataWidth(16)
  ) u_demux (
    .in_valid_i(demux_valid_i),
    .in_ready_o(demux_ready_o),
    .in_data_i(demux_data_i),
    .route_i(demux_route_i),
    .out_valid_o(demux_valid_o),
    .out_ready_i(demux_ready_i),
    .out_data_o(demux_data),
    .route_error_o(demux_error_o)
  );
endmodule

`default_nettype wire
