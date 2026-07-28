`default_nettype none

module cbb_req_ack_sync_sva #(
  parameter int unsigned DataWidth = 32
) (
  input logic                 clk_src_i,
  input logic                 rst_src_ni,
  input logic                 ready_src_o,
  input logic                 busy_src_o,
  input logic                 ack_src_o,
  input logic                 clk_dst_i,
  input logic                 rst_dst_ni,
  input logic                 req_dst_o,
  input logic                 ack_dst_i,
  input logic [DataWidth-1:0] data_dst_o
);
  a_ready_busy_complement: assert property (@(posedge clk_src_i)
    ready_src_o == !busy_src_o);

  a_ack_is_single_cycle: assert property (@(posedge clk_src_i)
    disable iff (!rst_src_ni) ack_src_o |=> !ack_src_o);

  a_data_stable_until_destination_ack: assert property (@(posedge clk_dst_i)
    disable iff (!rst_dst_ni)
    req_dst_o && !ack_dst_i |=> req_dst_o && $stable(data_dst_o));
endmodule

module cbb_reset_domain_controller_sva #(
  parameter int unsigned NumDomains = 4
) (
  input logic                  clk_ctrl_i,
  input logic                  rst_ctrl_ni,
  input logic                  por_ni,
  input logic [NumDomains-1:0] clock_ready_i,
  input logic [NumDomains-1:0] reset_req_no,
  input logic [NumDomains-1:0] reset_status_o,
  input logic [NumDomains-1:0] forced_reset_o,
  input logic [NumDomains-1:0] busy_o
);
  for (genvar d = 0; d < NumDomains; d++) begin : gen_domain_sva
    a_asserted_reset_is_busy: assert property (@(posedge clk_ctrl_i)
      disable iff (!rst_ctrl_ni || !por_ni)
      !reset_req_no[d] |-> busy_o[d]);

    a_clock_loss_asserts_reset: assert property (@(posedge clk_ctrl_i)
      disable iff (!rst_ctrl_ni || !por_ni)
      !clock_ready_i[d] |=> !reset_req_no[d]);

    a_forced_reset_is_logged: assert property (@(posedge clk_ctrl_i)
      disable iff (!rst_ctrl_ni || !por_ni)
      forced_reset_o[d] |-> reset_status_o[d]);
  end
endmodule

`default_nettype wire
