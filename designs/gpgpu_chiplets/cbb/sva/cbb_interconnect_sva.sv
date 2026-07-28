`default_nettype none

module cbb_stream_mux_sva #(
  parameter int unsigned DataWidth = 64
) (
  input logic                 clk_i,
  input logic                 rst_ni,
  input logic                 out_valid_o,
  input logic                 out_ready_i,
  input logic [DataWidth-1:0] out_data_o
);
  a_output_stable_when_stalled: assert property (@(posedge clk_i)
    disable iff (!rst_ni)
    out_valid_o && !out_ready_i |=> out_valid_o && $stable(out_data_o));
endmodule

module cbb_stream_demux_sva #(
  parameter int unsigned NumOutputs = 4,
  parameter int unsigned DataWidth = 64
) (
  input logic                                  clk_i,
  input logic                                  rst_ni,
  input logic [NumOutputs-1:0]                 out_valid_o,
  input logic [NumOutputs-1:0]                 out_ready_i,
  input logic [NumOutputs-1:0][DataWidth-1:0]  out_data_o
);
  a_output_valid_onehot0: assert property (@(posedge clk_i)
    disable iff (!rst_ni) $onehot0(out_valid_o));

  for (genvar o = 0; o < NumOutputs; o++) begin : gen_output_sva
    a_output_stable_when_stalled: assert property (@(posedge clk_i)
      disable iff (!rst_ni)
      out_valid_o[o] && !out_ready_i[o] |=>
          out_valid_o[o] && $stable(out_data_o[o]));
  end
endmodule

module cbb_axi_lite_register_slice_sva #(
  parameter int unsigned AddrWidth = 32,
  parameter int unsigned DataWidth = 32,
  localparam int unsigned StrbWidth = DataWidth / 8
) (
  input logic                 clk_i,
  input logic                 rst_ni,
  input logic                 decouple_i,
  input logic                 idle_o,
  input logic                 s_aw_ready_o,
  input logic                 s_w_ready_o,
  input logic                 s_ar_ready_o,
  input logic                 m_aw_valid_o,
  input logic                 m_aw_ready_i,
  input logic [AddrWidth-1:0] m_aw_addr_o,
  input logic [2:0]           m_aw_prot_o,
  input logic                 m_w_valid_o,
  input logic                 m_w_ready_i,
  input logic [DataWidth-1:0] m_w_data_o,
  input logic [StrbWidth-1:0] m_w_strb_o,
  input logic                 m_ar_valid_o,
  input logic                 m_ar_ready_i,
  input logic [AddrWidth-1:0] m_ar_addr_o,
  input logic [2:0]           m_ar_prot_o,
  input logic                 s_b_valid_o,
  input logic                 s_b_ready_i,
  input logic [1:0]           s_b_resp_o,
  input logic                 s_r_valid_o,
  input logic                 s_r_ready_i,
  input logic [DataWidth-1:0] s_r_data_o,
  input logic [1:0]           s_r_resp_o
);
  a_decoupled_idle_blocks_new_requests: assert property (@(posedge clk_i)
    disable iff (!rst_ni)
    decouple_i && idle_o |-> !s_aw_ready_o && !s_w_ready_o && !s_ar_ready_o);

  a_aw_stable: assert property (@(posedge clk_i) disable iff (!rst_ni)
    m_aw_valid_o && !m_aw_ready_i |=>
        m_aw_valid_o && $stable({m_aw_addr_o, m_aw_prot_o}));
  a_w_stable: assert property (@(posedge clk_i) disable iff (!rst_ni)
    m_w_valid_o && !m_w_ready_i |=>
        m_w_valid_o && $stable({m_w_data_o, m_w_strb_o}));
  a_ar_stable: assert property (@(posedge clk_i) disable iff (!rst_ni)
    m_ar_valid_o && !m_ar_ready_i |=>
        m_ar_valid_o && $stable({m_ar_addr_o, m_ar_prot_o}));
  a_b_stable: assert property (@(posedge clk_i) disable iff (!rst_ni)
    s_b_valid_o && !s_b_ready_i |=> s_b_valid_o && $stable(s_b_resp_o));
  a_r_stable: assert property (@(posedge clk_i) disable iff (!rst_ni)
    s_r_valid_o && !s_r_ready_i |=>
        s_r_valid_o && $stable({s_r_data_o, s_r_resp_o}));
endmodule

`default_nettype wire
