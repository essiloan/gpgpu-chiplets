// SPDX-License-Identifier: Apache-2.0
//
// memory_chiplet_top (M10) — memory chiplet system top. Mirrors the compute
// chiplet's HIPI endpoint. Integrates:
//   - M11 hipi_endpoint_memory (PL/DL/logic-PHY + CSR, symmetric to M04)
//   - M12 memory_proxy_model (wraps M13 DRAM_AXI_VIP)
//
// Per mas.md §1.1, memory_chiplet_top is a parallel top-level alongside
// chiplet_top. R-06 params are top-level on this top too.

`default_nettype none

module memory_chiplet_top #(
    parameter int PAIF_WIDTH           = 768,
    parameter int P_LEN                = 256,
    parameter int CN_WIDTH             = 5,
    parameter int NUM_HIP_LANES        = 72,
    parameter int ARQ_DEPTH            = 32,
    parameter int PAIF_PIPE_STAGES     = 4,
    parameter int CRC_PIPE_STAGES      = 2,
    parameter int HIPI_LINK_FREQ_MHZ   = 2000,
    parameter int HIPI_LANE_COUNT      = 72
) (
    input  logic                          mem_clk_p,         // external mem ref (~1 GHz)
    input  logic                          hipi_clk_p,        // HIPI logic-PHY ref (~2 GHz)
    input  logic                          hipi_sb_clk,       // 100 MHz
    input  logic                          por_n,

    // HIPI bumps (mirror side; cross-coupled to peer chiplet_top)
    output logic [NUM_HIP_LANES-1:0]      hipi_tx_p,
    output logic [NUM_HIP_LANES-1:0]      hipi_tx_n,
    input  logic [NUM_HIP_LANES-1:0]      hipi_rx_p,
    input  logic [NUM_HIP_LANES-1:0]      hipi_rx_n,

    // Sideband
    input  logic                          sideband_remote_presence,
    output logic                          sideband_remote_presence_out,
    input  logic                          sideband_cfg_req,
    output logic                          sideband_cfg_ack,

    // CSR (hipi_sb_clk domain; routed from M01 of peer in Phase-1 sim)
    input  logic                          hipi_csr_req_valid,
    input  logic                          hipi_csr_req_wr,
    input  logic [15:0]                   hipi_csr_req_addr,
    input  logic [31:0]                   hipi_csr_req_wdata,
    output logic                          hipi_csr_req_ready,
    output logic [31:0]                   hipi_csr_req_rdata,
    input  logic                          proxy_csr_req_valid,
    input  logic                          proxy_csr_req_wr,
    input  logic [19:0]                   proxy_csr_req_addr,
    input  logic [31:0]                   proxy_csr_req_wdata,
    output logic                          proxy_csr_req_ready,
    output logic [31:0]                   proxy_csr_req_rdata,

    // Status / IRQ
    output logic [2:0]                    link_state_out,
    output logic                          link_ready,
    output logic                          irq_link_fatal,
    output logic                          irq_link_degraded,
    output logic                          irq_mem_ecc_corrected,
    output logic                          irq_mem_ecc_fatal,
    output logic                          status_mem_init_done,
    output logic                          status_mem_ready
);

    // ----------------------------------------------------------------------
    // Clock derivation (Phase-1 behavioral)
    // ----------------------------------------------------------------------
    logic mem_clk, hipi_logic_clk;
    assign mem_clk        = mem_clk_p;
    assign hipi_logic_clk = hipi_clk_p;

    // Per-domain resets (Phase-1 simple: derive from por_n + a fixed delay)
    logic mem_rst_n, hipi_rst_n, hipi_sb_rst_n;
    assign mem_rst_n     = por_n;
    assign hipi_rst_n    = por_n;
    assign hipi_sb_rst_n = por_n;

    // ----------------------------------------------------------------------
    // M11 hipi_endpoint_memory
    // ----------------------------------------------------------------------
    // AXI5 between M11 master and M12 slave (Phase-1: simple back-to-back,
    // CDC by sync-fifo owned by the chiplet-level CDC integration)
    logic        m_aw_valid, m_aw_ready;
    logic [47:0] m_aw_addr;
    logic [7:0]  m_aw_id;
    logic [7:0]  m_aw_len;
    logic [2:0]  m_aw_size;
    logic [1:0]  m_aw_burst;
    logic        m_w_valid, m_w_ready;
    logic [127:0] m_w_data;
    logic [15:0]  m_w_strb;
    logic         m_w_last;
    logic         m_b_valid;
    logic [1:0]   m_b_resp;
    logic [7:0]   m_b_id;
    logic         m_b_ready;
    logic         m_ar_valid, m_ar_ready;
    logic [47:0]  m_ar_addr;
    logic [7:0]   m_ar_id;
    logic [7:0]   m_ar_len;
    logic [2:0]   m_ar_size;
    logic [1:0]   m_ar_burst;
    logic         m_r_valid;
    logic [127:0] m_r_data;
    logic [1:0]   m_r_resp;
    logic         m_r_last;
    logic [7:0]   m_r_id;
    logic         m_r_ready;

    hipi_endpoint_memory #(
        .PAIF_WIDTH          (PAIF_WIDTH),
        .P_LEN               (P_LEN),
        .CN_WIDTH            (CN_WIDTH),
        .NUM_LANES           (NUM_HIP_LANES),
        .ARQ_DEPTH           (ARQ_DEPTH),
        .AXI_ADDR_WIDTH      (48),
        .AXI_DATA_WIDTH      (128),
        .AXI_ID_WIDTH        (8),
        .PAIF_PIPE_STAGES    (PAIF_PIPE_STAGES),
        .CRC_PIPE_STAGES     (CRC_PIPE_STAGES),
        .HIPI_LINK_FREQ_MHZ  (HIPI_LINK_FREQ_MHZ),
        .HIPI_LANE_COUNT     (HIPI_LANE_COUNT)
    ) u_endpoint (
        .hipi_logic_clk               (hipi_logic_clk),
        .hipi_sb_clk                  (hipi_sb_clk),
        .rst_n                        (hipi_rst_n),
        .hipi_sb_rst_n                (hipi_sb_rst_n),
        .m_axi_aw_valid               (m_aw_valid),
        .m_axi_aw_addr                (m_aw_addr),
        .m_axi_aw_id                  (m_aw_id),
        .m_axi_aw_len                 (m_aw_len),
        .m_axi_aw_size                (m_aw_size),
        .m_axi_aw_burst               (m_aw_burst),
        .m_axi_aw_ready               (m_aw_ready),
        .m_axi_w_valid                (m_w_valid),
        .m_axi_w_data                 (m_w_data),
        .m_axi_w_strb                 (m_w_strb),
        .m_axi_w_last                 (m_w_last),
        .m_axi_w_ready                (m_w_ready),
        .m_axi_b_valid                (m_b_valid),
        .m_axi_b_resp                 (m_b_resp),
        .m_axi_b_id                   (m_b_id),
        .m_axi_b_ready                (m_b_ready),
        .m_axi_ar_valid               (m_ar_valid),
        .m_axi_ar_addr                (m_ar_addr),
        .m_axi_ar_id                  (m_ar_id),
        .m_axi_ar_len                 (m_ar_len),
        .m_axi_ar_size                (m_ar_size),
        .m_axi_ar_burst               (m_ar_burst),
        .m_axi_ar_ready               (m_ar_ready),
        .m_axi_r_valid                (m_r_valid),
        .m_axi_r_data                 (m_r_data),
        .m_axi_r_resp                 (m_r_resp),
        .m_axi_r_last                 (m_r_last),
        .m_axi_r_id                   (m_r_id),
        .m_axi_r_ready                (m_r_ready),
        .csr_req_valid                (hipi_csr_req_valid),
        .csr_req_wr                   (hipi_csr_req_wr),
        .csr_req_addr                 (hipi_csr_req_addr),
        .csr_req_wdata                (hipi_csr_req_wdata),
        .csr_req_ready                (hipi_csr_req_ready),
        .csr_req_rdata                (hipi_csr_req_rdata),
        .hipi_tx_p                    (hipi_tx_p),
        .hipi_tx_n                    (hipi_tx_n),
        .hipi_rx_p                    (hipi_rx_p),
        .hipi_rx_n                    (hipi_rx_n),
        .sideband_remote_presence     (sideband_remote_presence),
        .sideband_remote_presence_out (sideband_remote_presence_out),
        .sideband_cfg_req             (sideband_cfg_req),
        .sideband_cfg_ack             (sideband_cfg_ack),
        .link_state_out               (link_state_out),
        .link_ready                   (link_ready),
        .irq_link_fatal               (irq_link_fatal),
        .irq_link_degraded            (irq_link_degraded)
    );

    // ----------------------------------------------------------------------
    // M12 memory_proxy_model (wraps M13 DRAM_AXI_VIP)
    // ----------------------------------------------------------------------
    memory_proxy_model #(
        .BRIDGE_DATA_W  (128),
        .VIP_DATA_W     (1024),
        .BEAT_PER_LINE  (8),
        .AXI_ID_WIDTH   (8),
        .AXI_ADDR_WIDTH (48)
    ) u_proxy (
        .mem_clk              (mem_clk),
        .rst_n                (mem_rst_n),
        .s_axi_aw_valid       (m_aw_valid),
        .s_axi_aw_addr        (m_aw_addr),
        .s_axi_aw_id          (m_aw_id),
        .s_axi_aw_len         (m_aw_len),
        .s_axi_aw_size        (m_aw_size),
        .s_axi_aw_burst       (m_aw_burst),
        .s_axi_aw_ready       (m_aw_ready),
        .s_axi_w_valid        (m_w_valid),
        .s_axi_w_data         (m_w_data),
        .s_axi_w_strb         (m_w_strb),
        .s_axi_w_last         (m_w_last),
        .s_axi_w_ready        (m_w_ready),
        .s_axi_b_valid        (m_b_valid),
        .s_axi_b_resp         (m_b_resp),
        .s_axi_b_id           (m_b_id),
        .s_axi_b_ready        (m_b_ready),
        .s_axi_ar_valid       (m_ar_valid),
        .s_axi_ar_addr        (m_ar_addr),
        .s_axi_ar_id          (m_ar_id),
        .s_axi_ar_len         (m_ar_len),
        .s_axi_ar_size        (m_ar_size),
        .s_axi_ar_burst       (m_ar_burst),
        .s_axi_ar_ready       (m_ar_ready),
        .s_axi_r_valid        (m_r_valid),
        .s_axi_r_data         (m_r_data),
        .s_axi_r_resp         (m_r_resp),
        .s_axi_r_last         (m_r_last),
        .s_axi_r_id           (m_r_id),
        .s_axi_r_ready        (m_r_ready),
        .csr_req_valid        (proxy_csr_req_valid),
        .csr_req_wr           (proxy_csr_req_wr),
        .csr_req_addr         (proxy_csr_req_addr),
        .csr_req_wdata        (proxy_csr_req_wdata),
        .csr_req_ready        (proxy_csr_req_ready),
        .csr_req_rdata        (proxy_csr_req_rdata),
        .irq_mem_ecc_corrected(irq_mem_ecc_corrected),
        .irq_mem_ecc_fatal    (irq_mem_ecc_fatal),
        .status_mem_init_done (status_mem_init_done),
        .status_mem_ready     (status_mem_ready)
    );

endmodule

`default_nettype wire
