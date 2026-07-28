// SPDX-License-Identifier: Apache-2.0
//
// M11 hipi_endpoint_memory — symmetric mirror of M04 hipi_endpoint_compute on
// the memory chiplet. Per mas.md §2.4 / §5.4, R-06 fallback params are kept
// top-level (PAIF_PIPE_STAGES, HIPI_LINK_FREQ_MHZ, HIPI_LANE_COUNT,
// CRC_PIPE_STAGES) so synthesis can apply fallback without RTL rewrite.
//
// rtl-needs-fix (iter2): this endpoint now drives a REAL AXI5 master toward
// memory_proxy_model (was tied to valid=0). The protocol_layer depacketizes
// incoming AW/W/AR flits from the link into m_axi_* requests and packetizes
// B/R responses from the proxy into return flits.

`default_nettype none

module hipi_endpoint_memory #(
    parameter int PAIF_WIDTH           = 768,
    parameter int P_LEN                = 256,
    parameter int CN_WIDTH             = 5,
    parameter int NUM_LANES            = 72,
    parameter int ARQ_DEPTH            = 32,
    parameter int AXI_ADDR_WIDTH       = 48,
    parameter int AXI_DATA_WIDTH       = 128,
    parameter int AXI_ID_WIDTH         = 8,
    parameter int PAIF_PIPE_STAGES     = 4,
    parameter int CRC_PIPE_STAGES      = 2,
    parameter int HIPI_LINK_FREQ_MHZ   = 2000,
    parameter int HIPI_LANE_COUNT      = 72
) (
    input  logic                          hipi_logic_clk,
    input  logic                          hipi_sb_clk,
    input  logic                          rst_n,
    input  logic                          hipi_sb_rst_n,

    // AXI5 master (toward memory_proxy_model — note direction flip vs M04)
    output logic                          m_axi_aw_valid,
    output logic [AXI_ADDR_WIDTH-1:0]     m_axi_aw_addr,
    output logic [AXI_ID_WIDTH-1:0]       m_axi_aw_id,
    output logic [7:0]                    m_axi_aw_len,
    output logic [2:0]                    m_axi_aw_size,
    output logic [1:0]                    m_axi_aw_burst,
    input  logic                          m_axi_aw_ready,

    output logic                          m_axi_w_valid,
    output logic [AXI_DATA_WIDTH-1:0]     m_axi_w_data,
    output logic [AXI_DATA_WIDTH/8-1:0]   m_axi_w_strb,
    output logic                          m_axi_w_last,
    input  logic                          m_axi_w_ready,

    input  logic                          m_axi_b_valid,
    input  logic [1:0]                    m_axi_b_resp,
    input  logic [AXI_ID_WIDTH-1:0]       m_axi_b_id,
    output logic                          m_axi_b_ready,

    output logic                          m_axi_ar_valid,
    output logic [AXI_ADDR_WIDTH-1:0]     m_axi_ar_addr,
    output logic [AXI_ID_WIDTH-1:0]       m_axi_ar_id,
    output logic [7:0]                    m_axi_ar_len,
    output logic [2:0]                    m_axi_ar_size,
    output logic [1:0]                    m_axi_ar_burst,
    input  logic                          m_axi_ar_ready,

    input  logic                          m_axi_r_valid,
    input  logic [AXI_DATA_WIDTH-1:0]     m_axi_r_data,
    input  logic [1:0]                    m_axi_r_resp,
    input  logic                          m_axi_r_last,
    input  logic [AXI_ID_WIDTH-1:0]       m_axi_r_id,
    output logic                          m_axi_r_ready,

    // CSR (hipi_sb_clk, AXI4-Lite subset)
    input  logic                          csr_req_valid,
    input  logic                          csr_req_wr,
    input  logic [15:0]                   csr_req_addr,
    input  logic [31:0]                   csr_req_wdata,
    output logic                          csr_req_ready,
    output logic [31:0]                   csr_req_rdata,

    // D2D bumps
    output logic [NUM_LANES-1:0]          hipi_tx_p,
    output logic [NUM_LANES-1:0]          hipi_tx_n,
    input  logic [NUM_LANES-1:0]          hipi_rx_p,
    input  logic [NUM_LANES-1:0]          hipi_rx_n,

    // Sideband
    input  logic                          sideband_remote_presence,
    output logic                          sideband_remote_presence_out,
    input  logic                          sideband_cfg_req,
    output logic                          sideband_cfg_ack,

    // Outputs to control_plane_master / irq_aggregator
    output logic [2:0]                    link_state_out,
    output logic                          link_ready,
    output logic                          irq_link_fatal,
    output logic                          irq_link_degraded
);

    // CSR
    logic        train_req;
    logic        link_reset;
    logic        fallback_enable;
    logic [15:0] training_status;
    logic        crc_error_pulse;

    hipi_csr_block u_csr (
        .clk                 (hipi_sb_clk),
        .rst_n               (hipi_sb_rst_n),
        .csr_req_valid       (csr_req_valid),
        .csr_req_wr          (csr_req_wr),
        .csr_req_addr        (csr_req_addr),
        .csr_req_wdata       (csr_req_wdata),
        .csr_req_ready       (csr_req_ready),
        .csr_req_rdata       (csr_req_rdata),
        .link_state_in       (link_state_out),
        .training_status_in  (training_status),
        .crc_error_pulse     (crc_error_pulse),
        .train_req           (train_req),
        .link_reset          (link_reset),
        .fallback_enable     (fallback_enable)
    );

    // Link layer
    logic        remote_presence_loss_pulse;
    logic        fatal_crc_pulse;
    logic        electrical_fault_pulse;
    logic [NUM_LANES-1:0] training_lanes_pass;
    logic        training_done_elec;

    hipi_link_layer #(
        .PAIF_PIPE_STAGES    (PAIF_PIPE_STAGES),
        .CRC_PIPE_STAGES     (CRC_PIPE_STAGES),
        .HIPI_LINK_FREQ_MHZ  (HIPI_LINK_FREQ_MHZ),
        .HIPI_LANE_COUNT     (HIPI_LANE_COUNT),
        .NUM_LANES           (NUM_LANES)
    ) u_link (
        .hipi_logic_clk              (hipi_logic_clk),
        .rst_n                       (rst_n),
        .hipi_sb_clk                 (hipi_sb_clk),
        .train_req                   (train_req),
        .link_reset                  (link_reset),
        .fallback_enable             (fallback_enable),
        .sideband_remote_presence    (sideband_remote_presence),
        .training_done_pulse         (training_done_elec),
        .training_lanes_pass         (training_lanes_pass),
        .fatal_crc_pulse             (fatal_crc_pulse),
        .electrical_fault_pulse      (electrical_fault_pulse),
        .link_state_out              (link_state_out),
        .training_status_out         (training_status),
        .crc_error_pulse             (crc_error_pulse),
        .link_ready                  (link_ready),
        .remote_presence_loss_pulse  (remote_presence_loss_pulse)
    );

    // Protocol layer — memory role. Slave-side (s_axi_*) is unused; master-
    // side (m_axi_*) drives the proxy. paif_rx carries request flits from the
    // compute endpoint; paif_tx carries B/R response flits back.
    logic        paif_tx_valid;
    logic [PAIF_WIDTH-1:0] paif_tx_data;
    logic        paif_tx_ready;
    logic        paif_rx_valid;
    logic [PAIF_WIDTH-1:0] paif_rx_data;
    logic        paif_rx_ready;

    hipi_protocol_layer #(
        .PAIF_WIDTH       (PAIF_WIDTH),
        .P_LEN            (P_LEN),
        .CN_WIDTH         (CN_WIDTH),
        .ARQ_DEPTH        (ARQ_DEPTH),
        .PAIF_PIPE_STAGES (PAIF_PIPE_STAGES),
        .AXI_ADDR_WIDTH   (AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH   (AXI_DATA_WIDTH),
        .AXI_ID_WIDTH     (AXI_ID_WIDTH)
    ) u_pl (
        .hipi_logic_clk   (hipi_logic_clk),
        .rst_n            (rst_n),
        // Slave side unused on memory endpoint
        .s_axi_aw_valid   (1'b0),
        .s_axi_aw_addr    ('0),
        .s_axi_aw_id      ('0),
        .s_axi_aw_len     ('0),
        .s_axi_aw_size    ('0),
        .s_axi_aw_burst   ('0),
        .s_axi_aw_ready   (),
        .s_axi_w_valid    (1'b0),
        .s_axi_w_data     ('0),
        .s_axi_w_strb     ('0),
        .s_axi_w_last     (1'b0),
        .s_axi_w_ready    (),
        .s_axi_b_valid    (),
        .s_axi_b_resp     (),
        .s_axi_b_id       (),
        .s_axi_b_ready    (1'b1),
        .s_axi_ar_valid   (1'b0),
        .s_axi_ar_addr    ('0),
        .s_axi_ar_id      ('0),
        .s_axi_ar_len     ('0),
        .s_axi_ar_size    ('0),
        .s_axi_ar_burst   ('0),
        .s_axi_ar_ready   (),
        .s_axi_r_valid    (),
        .s_axi_r_data     (),
        .s_axi_r_resp     (),
        .s_axi_r_last     (),
        .s_axi_r_id       (),
        .s_axi_r_ready    (1'b1),
        // Master side drives the proxy
        .m_axi_aw_valid   (m_axi_aw_valid),
        .m_axi_aw_addr    (m_axi_aw_addr),
        .m_axi_aw_id      (m_axi_aw_id),
        .m_axi_aw_len     (m_axi_aw_len),
        .m_axi_aw_size    (m_axi_aw_size),
        .m_axi_aw_burst   (m_axi_aw_burst),
        .m_axi_aw_ready   (m_axi_aw_ready),
        .m_axi_w_valid    (m_axi_w_valid),
        .m_axi_w_data     (m_axi_w_data),
        .m_axi_w_strb     (m_axi_w_strb),
        .m_axi_w_last     (m_axi_w_last),
        .m_axi_w_ready    (m_axi_w_ready),
        .m_axi_b_valid    (m_axi_b_valid),
        .m_axi_b_resp     (m_axi_b_resp),
        .m_axi_b_id       (m_axi_b_id),
        .m_axi_b_ready    (m_axi_b_ready),
        .m_axi_ar_valid   (m_axi_ar_valid),
        .m_axi_ar_addr    (m_axi_ar_addr),
        .m_axi_ar_id      (m_axi_ar_id),
        .m_axi_ar_len     (m_axi_ar_len),
        .m_axi_ar_size    (m_axi_ar_size),
        .m_axi_ar_burst   (m_axi_ar_burst),
        .m_axi_ar_ready   (m_axi_ar_ready),
        .m_axi_r_valid    (m_axi_r_valid),
        .m_axi_r_data     (m_axi_r_data),
        .m_axi_r_resp     (m_axi_r_resp),
        .m_axi_r_last     (m_axi_r_last),
        .m_axi_r_id       (m_axi_r_id),
        .m_axi_r_ready    (m_axi_r_ready),
        .paif_tx_valid    (paif_tx_valid),
        .paif_tx_data     (paif_tx_data),
        .paif_tx_ready    (paif_tx_ready),
        .paif_rx_valid    (paif_rx_valid),
        .paif_rx_data     (paif_rx_data),
        .paif_rx_ready    (paif_rx_ready)
    );

    // Logic PHY
    logic        cpif_tx_valid;
    logic [PAIF_WIDTH-1:0] cpif_tx_data;
    logic        cpif_tx_ready;
    logic        cpif_rx_valid;
    logic [PAIF_WIDTH-1:0] cpif_rx_data;
    logic        cpif_rx_ready;
    logic        deskew_done;
    logic        lane_repair_done;
    logic        logic_phy_ready;

    hipi_logic_phy #(
        .PAIF_WIDTH       (PAIF_WIDTH),
        .PAIF_PIPE_STAGES (PAIF_PIPE_STAGES)
    ) u_lphy (
        .hipi_logic_clk   (hipi_logic_clk),
        .hipi_sb_clk      (hipi_sb_clk),
        .rst_n            (rst_n),
        .hipi_sb_rst_n    (hipi_sb_rst_n),
        .paif_tx_valid    (paif_tx_valid),
        .paif_tx_data     (paif_tx_data),
        .paif_tx_ready    (paif_tx_ready),
        .paif_rx_valid    (paif_rx_valid),
        .paif_rx_data     (paif_rx_data),
        .paif_rx_ready    (paif_rx_ready),
        .cpif_tx_valid    (cpif_tx_valid),
        .cpif_tx_data     (cpif_tx_data),
        .cpif_tx_ready    (cpif_tx_ready),
        .cpif_rx_valid    (cpif_rx_valid),
        .cpif_rx_data     (cpif_rx_data),
        .cpif_rx_ready    (cpif_rx_ready),
        .deskew_done      (deskew_done),
        .lane_repair_done (lane_repair_done),
        .logic_phy_ready  (logic_phy_ready)
    );

    // Elec PHY
    logic        training_start;

    hipi_elec_phy_model #(
        .NUM_LANES   (NUM_LANES),
        .PAIF_WIDTH  (PAIF_WIDTH)
    ) u_ephy (
        .hipi_logic_clk               (hipi_logic_clk),
        .hipi_sb_clk                  (hipi_sb_clk),
        .rst_n                        (rst_n),
        .hipi_sb_rst_n                (hipi_sb_rst_n),
        .cpif_tx_valid                (cpif_tx_valid),
        .cpif_tx_data                 (cpif_tx_data),
        .cpif_tx_ready                (cpif_tx_ready),
        .cpif_rx_valid                (cpif_rx_valid),
        .cpif_rx_data                 (cpif_rx_data),
        .cpif_rx_ready                (cpif_rx_ready),
        .training_start               (training_start),
        .training_done                (training_done_elec),
        .lanes_pass                   (training_lanes_pass),
        .deskew_done                  (deskew_done),
        .lane_repair_done             (lane_repair_done),
        .hipi_tx_p                    (hipi_tx_p),
        .hipi_tx_n                    (hipi_tx_n),
        .hipi_rx_p                    (hipi_rx_p),
        .hipi_rx_n                    (hipi_rx_n),
        .sideband_remote_presence_in  (sideband_remote_presence),
        .sideband_remote_presence_out (sideband_remote_presence_out),
        .sideband_cfg_req             (sideband_cfg_req),
        .sideband_cfg_ack             (sideband_cfg_ack)
    );

    assign training_start = train_req;

    assign irq_link_fatal    = (link_state_out == 3'b100);
    assign irq_link_degraded = (link_state_out == 3'b011);

    assign fatal_crc_pulse        = 1'b0;
    assign electrical_fault_pulse = 1'b0;

endmodule

`default_nettype wire
