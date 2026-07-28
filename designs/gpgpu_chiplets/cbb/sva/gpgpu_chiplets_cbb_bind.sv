//==============================================================================
// Default CBB bind deck for gpgpu_chiplets.
//
// Include this file only in verification/formal runs. Do not include it in
// synthesis file lists.
//==============================================================================

`include "gpgpu_chiplets_cbb_sva.sv"
`include "cbb_cdc_reset_sva.sv"
`include "cbb_interconnect_sva.sv"
`include "cbb_memory_sva.sv"

bind cbb_sync_fifo cbb_sync_fifo_sva #(
  .Width(Width),
  .Depth(Depth)
) u_cbb_sync_fifo_sva (
  .clk_i(clk_i),
  .rst_ni(rst_ni),
  .clr_i(clr_i),
  .wr_valid_i(wr_valid_i),
  .wr_ready_o(wr_ready_o),
  .rd_valid_o(rd_valid_o),
  .rd_ready_i(rd_ready_i),
  .rd_data_o(rd_data_o),
  .full_o(full_o),
  .empty_o(empty_o),
  .depth_o(depth_o)
);

bind cbb_skid_buffer cbb_valid_ready_sva #(
  .Width(Width)
) u_cbb_skid_buffer_sva (
  .clk_i(clk_i),
  .rst_ni(rst_ni),
  .valid_o(out_valid_o),
  .ready_i(out_ready_i),
  .data_o(out_data_o)
);

bind cbb_stream_register cbb_valid_ready_sva #(
  .Width(Width)
) u_cbb_stream_register_sva (
  .clk_i(clk_i),
  .rst_ni(rst_ni),
  .valid_o(valid_o),
  .ready_i(ready_i),
  .data_o(data_o)
);

bind cbb_fixed_priority_arbiter cbb_arbiter_sva #(
  .NumReq(NumReq)
) u_cbb_fixed_priority_arbiter_sva (
  .req_i(req_i),
  .mask_i(mask_i),
  .gnt_o(gnt_o),
  .grant_valid_o(grant_valid_o)
);

bind cbb_round_robin_arbiter cbb_arbiter_sva #(
  .NumReq(NumReq)
) u_cbb_round_robin_arbiter_sva (
  .req_i(req_i),
  .mask_i(mask_i),
  .gnt_o(gnt_o),
  .grant_valid_o(grant_valid_o)
);

bind cbb_credit_scoreboard cbb_credit_scoreboard_sva #(
  .MaxOutstanding(MaxOutstanding)
) u_cbb_credit_scoreboard_sva (
  .clk_i(clk_i),
  .rst_ni(rst_ni),
  .outstanding_o(outstanding_o),
  .idle_o(idle_o),
  .err_o(err_o)
);

bind cbb_req_ack_sync cbb_req_ack_sync_sva #(
  .DataWidth(DataWidth)
) u_cbb_req_ack_sync_sva (
  .clk_src_i(clk_src_i),
  .rst_src_ni(rst_src_ni),
  .ready_src_o(ready_src_o),
  .busy_src_o(busy_src_o),
  .ack_src_o(ack_src_o),
  .clk_dst_i(clk_dst_i),
  .rst_dst_ni(rst_dst_ni),
  .req_dst_o(req_dst_o),
  .ack_dst_i(ack_dst_i),
  .data_dst_o(data_dst_o)
);

bind cbb_reset_domain_controller cbb_reset_domain_controller_sva #(
  .NumDomains(NumDomains)
) u_cbb_reset_domain_controller_sva (
  .clk_ctrl_i(clk_ctrl_i),
  .rst_ctrl_ni(rst_ctrl_ni),
  .por_ni(por_ni),
  .clock_ready_i(clock_ready_i),
  .reset_req_no(reset_req_no),
  .reset_status_o(reset_status_o),
  .forced_reset_o(forced_reset_o),
  .busy_o(busy_o)
);

bind cbb_axi_lite_register_slice cbb_axi_lite_register_slice_sva #(
  .AddrWidth(AddrWidth),
  .DataWidth(DataWidth)
) u_cbb_axi_lite_register_slice_sva (.*);

bind cbb_sram_1p cbb_sram_1p_sva u_cbb_sram_1p_sva (
  .clk_i(clk_i),
  .rst_ni(rst_ni),
  .rvalid_o(rvalid_o),
  .err_o(err_o)
);

bind cbb_secded_codec cbb_secded_codec_sva #(
  .DataWidth(DataWidth)
) u_cbb_secded_codec_sva (
  .data_i(data_i),
  .code_i(code_i),
  .code_o(code_o),
  .data_o(data_o),
  .correctable_o(correctable_o),
  .uncorrectable_o(uncorrectable_o),
  .poison_o(poison_o)
);
