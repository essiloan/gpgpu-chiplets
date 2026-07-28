`default_nettype none

module cbb_flow_control_tb_top (
  input  logic        clk_i,
  input  logic        rst_ni,
  input  logic        clk_aux_i,
  input  logic        rst_aux_ni,
  input  logic        rst_async_ni,

  input  logic        skid_valid_i,
  output logic        skid_ready_o,
  input  logic [15:0] skid_data_i,
  output logic        skid_valid_o,
  input  logic        skid_ready_i,
  output logic [15:0] skid_data_o,

  input  logic        reg_valid_i,
  output logic        reg_ready_o,
  input  logic [15:0] reg_data_i,
  output logic        reg_valid_o,
  input  logic        reg_ready_i,
  output logic [15:0] reg_data_o,

  input  logic        credit_clear_i,
  input  logic        credit_alloc_i,
  input  logic [2:0]  credit_alloc_id_i,
  input  logic        credit_free_i,
  input  logic [2:0]  credit_free_id_i,
  output logic        credit_can_alloc_o,
  output logic [2:0]  credit_outstanding_o,
  output logic        credit_idle_o,
  output logic        credit_err_o,

  input  logic        pulse_src_i,
  output logic        pulse_dst_o,
  output logic        rst_sync_ni
);
  cbb_skid_buffer #(
    .Width(16)
  ) u_skid (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .in_valid_i(skid_valid_i),
    .in_ready_o(skid_ready_o),
    .in_data_i(skid_data_i),
    .out_valid_o(skid_valid_o),
    .out_ready_i(skid_ready_i),
    .out_data_o(skid_data_o)
  );

  cbb_stream_register #(
    .Width(16)
  ) u_stream_register (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .valid_i(reg_valid_i),
    .ready_o(reg_ready_o),
    .data_i(reg_data_i),
    .valid_o(reg_valid_o),
    .ready_i(reg_ready_i),
    .data_o(reg_data_o)
  );

  cbb_credit_scoreboard #(
    .MaxOutstanding(4),
    .IdWidth(3)
  ) u_credit_scoreboard (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .clear_i(credit_clear_i),
    .alloc_valid_i(credit_alloc_i),
    .alloc_id_i(credit_alloc_id_i),
    .free_valid_i(credit_free_i),
    .free_id_i(credit_free_id_i),
    .can_alloc_o(credit_can_alloc_o),
    .outstanding_o(credit_outstanding_o),
    .idle_o(credit_idle_o),
    .err_o(credit_err_o)
  );

  cbb_pulse_toggle_sync #(
    .SyncStages(2)
  ) u_pulse_sync (
    .clk_src_i(clk_i),
    .rst_src_ni(rst_ni),
    .pulse_src_i(pulse_src_i),
    .clk_dst_i(clk_aux_i),
    .rst_dst_ni(rst_aux_ni),
    .pulse_dst_o(pulse_dst_o)
  );

  cbb_reset_sync #(
    .Stages(2)
  ) u_reset_sync (
    .clk_i(clk_aux_i),
    .rst_async_ni(rst_async_ni),
    .rst_sync_ni(rst_sync_ni)
  );
endmodule

`default_nettype wire
