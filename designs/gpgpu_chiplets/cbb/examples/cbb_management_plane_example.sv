// Illustrative wrapper-only integration. This is not a project top or MAS.

`default_nettype none

module cbb_management_plane_example (
  input  logic        clk_sys_i,
  input  logic        clk_gpgpu_i,
  input  logic        por_ni,
  input  logic [1:0]  sw_reset_req_i,
  input  logic [1:0]  fault_reset_req_i,
  input  logic [1:0]  domain_idle_i,
  input  logic [1:0]  clock_ready_i,
  input  logic [1:0]  clear_reset_status_i,
  input  logic        debug_req_i,
  input  logic [31:0] debug_data_i,
  output logic        debug_ready_o,
  output logic        debug_ack_o,
  output logic        debug_req_gpgpu_o,
  output logic [31:0] debug_data_gpgpu_o,
  input  logic        debug_ack_gpgpu_i,
  output logic [1:0]  reset_status_o,
  output logic [1:0]  forced_reset_o,
  output logic        rst_sys_ni,
  output logic        rst_gpgpu_ni
);
  logic [1:0] reset_req_n;
  logic [1:0] sw_cause;
  logic [1:0] fault_cause;
  logic [1:0] reset_busy;
  logic debug_busy;

  cbb_reset_domain_controller #(
    .NumDomains(2),
    .MinAssertCycles(4),
    .DrainTimeoutCycles(16)
  ) u_reset_controller (
    .clk_ctrl_i(clk_sys_i),
    .rst_ctrl_ni(por_ni),
    .por_ni(por_ni),
    .sw_reset_req_i(sw_reset_req_i),
    .fault_reset_req_i(fault_reset_req_i),
    .domain_idle_i(domain_idle_i),
    .clock_ready_i(clock_ready_i),
    .clear_status_i(clear_reset_status_i),
    .reset_req_no(reset_req_n),
    .reset_status_o(reset_status_o),
    .sw_cause_o(sw_cause),
    .fault_cause_o(fault_cause),
    .forced_reset_o(forced_reset_o),
    .busy_o(reset_busy)
  );

  cbb_reset_sync u_sys_reset_sync (
    .clk_i(clk_sys_i),
    .rst_async_ni(reset_req_n[0]),
    .rst_sync_ni(rst_sys_ni)
  );

  cbb_reset_sync u_gpgpu_reset_sync (
    .clk_i(clk_gpgpu_i),
    .rst_async_ni(reset_req_n[1]),
    .rst_sync_ni(rst_gpgpu_ni)
  );

  cbb_req_ack_sync #(
    .DataWidth(32),
    .SyncStages(2)
  ) u_debug_command_cdc (
    .clk_src_i(clk_sys_i),
    .rst_src_ni(rst_sys_ni),
    .req_src_i(debug_req_i),
    .data_src_i(debug_data_i),
    .ready_src_o(debug_ready_o),
    .busy_src_o(debug_busy),
    .ack_src_o(debug_ack_o),
    .clk_dst_i(clk_gpgpu_i),
    .rst_dst_ni(rst_gpgpu_ni),
    .req_dst_o(debug_req_gpgpu_o),
    .data_dst_o(debug_data_gpgpu_o),
    .ack_dst_i(debug_ack_gpgpu_i)
  );
endmodule

`default_nettype wire
