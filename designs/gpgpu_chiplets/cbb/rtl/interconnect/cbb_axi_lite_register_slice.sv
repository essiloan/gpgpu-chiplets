// AXI4-Lite one-read/one-write register slice with drain-then-block decoupling.
// AW and W are captured independently and joined before downstream issue.

`default_nettype none

module cbb_axi_lite_register_slice #(
  parameter int unsigned AddrWidth = 32,
  parameter int unsigned DataWidth = 32,
  localparam int unsigned StrbWidth = DataWidth / 8
) (
  input  logic                   clk_i,
  input  logic                   rst_ni,
  input  logic                   decouple_i,
  output logic                   idle_o,
  output logic                   err_decoupled_o,

  input  logic                   s_aw_valid_i,
  output logic                   s_aw_ready_o,
  input  logic [AddrWidth-1:0]   s_aw_addr_i,
  input  logic [2:0]             s_aw_prot_i,
  input  logic                   s_w_valid_i,
  output logic                   s_w_ready_o,
  input  logic [DataWidth-1:0]   s_w_data_i,
  input  logic [StrbWidth-1:0]   s_w_strb_i,
  output logic                   s_b_valid_o,
  input  logic                   s_b_ready_i,
  output logic [1:0]             s_b_resp_o,
  input  logic                   s_ar_valid_i,
  output logic                   s_ar_ready_o,
  input  logic [AddrWidth-1:0]   s_ar_addr_i,
  input  logic [2:0]             s_ar_prot_i,
  output logic                   s_r_valid_o,
  input  logic                   s_r_ready_i,
  output logic [DataWidth-1:0]   s_r_data_o,
  output logic [1:0]             s_r_resp_o,

  output logic                   m_aw_valid_o,
  input  logic                   m_aw_ready_i,
  output logic [AddrWidth-1:0]   m_aw_addr_o,
  output logic [2:0]             m_aw_prot_o,
  output logic                   m_w_valid_o,
  input  logic                   m_w_ready_i,
  output logic [DataWidth-1:0]   m_w_data_o,
  output logic [StrbWidth-1:0]   m_w_strb_o,
  input  logic                   m_b_valid_i,
  output logic                   m_b_ready_o,
  input  logic [1:0]             m_b_resp_i,
  output logic                   m_ar_valid_o,
  input  logic                   m_ar_ready_i,
  output logic [AddrWidth-1:0]   m_ar_addr_o,
  output logic [2:0]             m_ar_prot_o,
  input  logic                   m_r_valid_i,
  output logic                   m_r_ready_o,
  input  logic [DataWidth-1:0]   m_r_data_i,
  input  logic [1:0]             m_r_resp_i
);
  logic                 aw_present_q;
  logic                 w_present_q;
  logic                 aw_sent_q;
  logic                 w_sent_q;
  logic                 b_present_q;
  logic [AddrWidth-1:0] aw_addr_q;
  logic [2:0]           aw_prot_q;
  logic [DataWidth-1:0] w_data_q;
  logic [StrbWidth-1:0] w_strb_q;
  logic [1:0]           b_resp_q;

  logic                 ar_present_q;
  logic                 ar_sent_q;
  logic                 r_present_q;
  logic [AddrWidth-1:0] ar_addr_q;
  logic [2:0]           ar_prot_q;
  logic [DataWidth-1:0] r_data_q;
  logic [1:0]           r_resp_q;

  logic write_idle;
  logic read_idle;
  logic allow_missing_aw;
  logic allow_missing_w;

  initial begin
    assert (AddrWidth > 0)
      else $fatal(1, "cbb_axi_lite_register_slice AddrWidth must be positive");
    assert ((DataWidth == 32) || (DataWidth == 64))
      else $fatal(1, "cbb_axi_lite_register_slice DataWidth must be 32 or 64");
  end

  always_comb begin
    write_idle = !(aw_present_q || w_present_q || aw_sent_q ||
                   w_sent_q || b_present_q);
    read_idle  = !(ar_present_q || ar_sent_q || r_present_q);
    idle_o     = write_idle && read_idle;

    allow_missing_aw = w_present_q && !aw_present_q &&
                       !aw_sent_q && !w_sent_q && !b_present_q;
    allow_missing_w  = aw_present_q && !w_present_q &&
                       !aw_sent_q && !w_sent_q && !b_present_q;

    s_aw_ready_o = !aw_present_q &&
                   ((write_idle && !decouple_i) || allow_missing_aw);
    s_w_ready_o  = !w_present_q &&
                   ((write_idle && !decouple_i) || allow_missing_w);
    s_ar_ready_o = read_idle && !decouple_i;

    m_aw_valid_o = aw_present_q && w_present_q && !aw_sent_q;
    m_aw_addr_o  = aw_addr_q;
    m_aw_prot_o  = aw_prot_q;
    m_w_valid_o  = aw_present_q && w_present_q && !w_sent_q;
    m_w_data_o   = w_data_q;
    m_w_strb_o   = w_strb_q;
    m_b_ready_o  = aw_sent_q && w_sent_q && !b_present_q;

    s_b_valid_o = b_present_q;
    s_b_resp_o  = b_resp_q;

    m_ar_valid_o = ar_present_q && !ar_sent_q;
    m_ar_addr_o  = ar_addr_q;
    m_ar_prot_o  = ar_prot_q;
    m_r_ready_o  = ar_sent_q && !r_present_q;

    s_r_valid_o = r_present_q;
    s_r_data_o  = r_data_q;
    s_r_resp_o  = r_resp_q;

    err_decoupled_o = decouple_i &&
        ((s_aw_valid_i && !s_aw_ready_o) ||
         (s_w_valid_i && !s_w_ready_o) ||
         (s_ar_valid_i && !s_ar_ready_o));
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      aw_present_q <= 1'b0;
      w_present_q  <= 1'b0;
      aw_sent_q    <= 1'b0;
      w_sent_q     <= 1'b0;
      b_present_q  <= 1'b0;
      aw_addr_q    <= '0;
      aw_prot_q    <= '0;
      w_data_q     <= '0;
      w_strb_q     <= '0;
      b_resp_q     <= '0;
      ar_present_q <= 1'b0;
      ar_sent_q    <= 1'b0;
      r_present_q  <= 1'b0;
      ar_addr_q    <= '0;
      ar_prot_q    <= '0;
      r_data_q     <= '0;
      r_resp_q     <= '0;
    end else begin
      if (s_aw_valid_i && s_aw_ready_o) begin
        aw_present_q <= 1'b1;
        aw_addr_q    <= s_aw_addr_i;
        aw_prot_q    <= s_aw_prot_i;
      end
      if (s_w_valid_i && s_w_ready_o) begin
        w_present_q <= 1'b1;
        w_data_q    <= s_w_data_i;
        w_strb_q    <= s_w_strb_i;
      end
      if (m_aw_valid_o && m_aw_ready_i) begin
        aw_sent_q <= 1'b1;
      end
      if (m_w_valid_o && m_w_ready_i) begin
        w_sent_q <= 1'b1;
      end
      if (m_b_valid_i && m_b_ready_o) begin
        b_present_q <= 1'b1;
        b_resp_q    <= m_b_resp_i;
      end
      if (s_b_valid_o && s_b_ready_i) begin
        aw_present_q <= 1'b0;
        w_present_q  <= 1'b0;
        aw_sent_q    <= 1'b0;
        w_sent_q     <= 1'b0;
        b_present_q  <= 1'b0;
      end

      if (s_ar_valid_i && s_ar_ready_o) begin
        ar_present_q <= 1'b1;
        ar_addr_q    <= s_ar_addr_i;
        ar_prot_q    <= s_ar_prot_i;
      end
      if (m_ar_valid_o && m_ar_ready_i) begin
        ar_sent_q <= 1'b1;
      end
      if (m_r_valid_i && m_r_ready_o) begin
        r_present_q <= 1'b1;
        r_data_q    <= m_r_data_i;
        r_resp_q    <= m_r_resp_i;
      end
      if (s_r_valid_o && s_r_ready_i) begin
        ar_present_q <= 1'b0;
        ar_sent_q    <= 1'b0;
        r_present_q  <= 1'b0;
      end
    end
  end
endmodule

`default_nettype wire
