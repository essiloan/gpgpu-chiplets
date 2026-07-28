// SPDX-License-Identifier: Apache-2.0
//
// M04a / M11a hipi_protocol_layer — converts the upstream AXI5 5-channel
// interface into HIPI Packet/Flit at the PAIF boundary (P_LEN=256, CN=5b).
//
// Phase-1 behavioral bidirectional tunnel (rtl-needs-fix):
//   * On the COMPUTE endpoint the AXI port is a slave (s_axi_*) fed by the
//     bridge. AW/W/AR are packetized into PAIF flits and pushed to paif_tx;
//     paif_rx flits are depacketized into B/R returned to the bridge.
//   * On the MEMORY endpoint the AXI port is a master (m_axi_*) driving the
//     memory_proxy_model. paif_rx flits are depacketized into AW/W/AR requests
//     toward the proxy; B/R replies from the proxy are packetized into
//     paif_tx flits back toward the compute endpoint.
//
// Channel-tagged flit (PAIF_WIDTH = 768). Field packing (LSB-first):
//   [  2 : 0 ] channel (0=AW 1=W 2=B 3=AR 4=R)
//   [ 10 : 3 ] axi_id
//   [ 58 : 11] addr (48b)            (AW/AR only)
//   [ 66 : 59] len (8b)              (AW/AR only)
//   [ 69 : 67] size (3b)             (AW/AR only)
//   [ 71 : 70] burst (2b)            (AW/AR only)
//   [199 : 72] data (128b)           (W/R only)
//   [215 :200] strb (16b)            (W only)
//   [216    ]  last                  (W/R only)
//   [218 :217] resp (2b)             (B/R only)
//   [768 :219] reserved zero-pad
//
// Parameterized PAIF_WIDTH (E-05), PAIF_PIPE_STAGES (R-06).

`default_nettype none

module hipi_protocol_layer #(
    parameter int PAIF_WIDTH          = 768,
    parameter int P_LEN               = 256,
    parameter int CN_WIDTH            = 5,
    parameter int ARQ_DEPTH           = 32,
    parameter int PAIF_PIPE_STAGES    = 4,
    parameter int AXI_ADDR_WIDTH      = 48,
    parameter int AXI_DATA_WIDTH      = 128,
    parameter int AXI_ID_WIDTH        = 8
) (
    input  logic                          hipi_logic_clk,
    input  logic                          rst_n,

    // AXI5 slave (toward upstream: bridge on compute side, M12 on memory side)
    input  logic                          s_axi_aw_valid,
    input  logic [AXI_ADDR_WIDTH-1:0]     s_axi_aw_addr,
    input  logic [AXI_ID_WIDTH-1:0]       s_axi_aw_id,
    input  logic [7:0]                    s_axi_aw_len,
    input  logic [2:0]                    s_axi_aw_size,
    input  logic [1:0]                    s_axi_aw_burst,
    output logic                          s_axi_aw_ready,

    input  logic                          s_axi_w_valid,
    input  logic [AXI_DATA_WIDTH-1:0]     s_axi_w_data,
    input  logic [AXI_DATA_WIDTH/8-1:0]   s_axi_w_strb,
    input  logic                          s_axi_w_last,
    output logic                          s_axi_w_ready,

    output logic                          s_axi_b_valid,
    output logic [1:0]                    s_axi_b_resp,
    output logic [AXI_ID_WIDTH-1:0]       s_axi_b_id,
    input  logic                          s_axi_b_ready,

    input  logic                          s_axi_ar_valid,
    input  logic [AXI_ADDR_WIDTH-1:0]     s_axi_ar_addr,
    input  logic [AXI_ID_WIDTH-1:0]       s_axi_ar_id,
    input  logic [7:0]                    s_axi_ar_len,
    input  logic [2:0]                    s_axi_ar_size,
    input  logic [1:0]                    s_axi_ar_burst,
    output logic                          s_axi_ar_ready,

    output logic                          s_axi_r_valid,
    output logic [AXI_DATA_WIDTH-1:0]     s_axi_r_data,
    output logic [1:0]                    s_axi_r_resp,
    output logic                          s_axi_r_last,
    output logic [AXI_ID_WIDTH-1:0]       s_axi_r_id,
    input  logic                          s_axi_r_ready,

    // AXI5 master (toward downstream: memory_proxy_model on memory side).
    // Only meaningful when ROLE==MEMORY; on COMPUTE these ports are tied off
    // by the parent.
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

    // PAIF interface (to/from hipi_link_layer / hipi_logic_phy).
    output logic                          paif_tx_valid,
    output logic [PAIF_WIDTH-1:0]         paif_tx_data,
    input  logic                          paif_tx_ready,
    input  logic                          paif_rx_valid,
    input  logic [PAIF_WIDTH-1:0]         paif_rx_data,
    output logic                          paif_rx_ready
);

    // ------------------------------------------------------------------
    // Flit field slicing helpers (parameters must match the comments above)
    // ------------------------------------------------------------------
    localparam int F_CHAN_LB = 0;
    localparam int F_CHAN_W  = 3;
    localparam int F_ID_LB   = F_CHAN_LB + F_CHAN_W;            // 3
    localparam int F_ID_W    = AXI_ID_WIDTH;                    // 8
    localparam int F_ADDR_LB = F_ID_LB + F_ID_W;                // 11
    localparam int F_ADDR_W  = AXI_ADDR_WIDTH;                  // 48
    localparam int F_LEN_LB  = F_ADDR_LB + F_ADDR_W;            // 59
    localparam int F_LEN_W   = 8;
    localparam int F_SIZE_LB = F_LEN_LB + F_LEN_W;              // 67
    localparam int F_SIZE_W  = 3;
    localparam int F_BRST_LB = F_SIZE_LB + F_SIZE_W;            // 70
    localparam int F_BRST_W  = 2;
    localparam int F_DATA_LB = F_BRST_LB + F_BRST_W;            // 72
    localparam int F_DATA_W  = AXI_DATA_WIDTH;                  // 128
    localparam int F_STRB_LB = F_DATA_LB + F_DATA_W;            // 200
    localparam int F_STRB_W  = AXI_DATA_WIDTH/8;                // 16
    localparam int F_LAST_LB = F_STRB_LB + F_STRB_W;            // 216
    localparam int F_RESP_LB = F_LAST_LB + 1;                   // 217
    localparam int F_RESP_W  = 2;

    localparam logic [F_CHAN_W-1:0] CHAN_AW = 3'd0;
    localparam logic [F_CHAN_W-1:0] CHAN_W  = 3'd1;
    localparam logic [F_CHAN_W-1:0] CHAN_B  = 3'd2;
    localparam logic [F_CHAN_W-1:0] CHAN_AR = 3'd3;
    localparam logic [F_CHAN_W-1:0] CHAN_R  = 3'd4;

    // ------------------------------------------------------------------
    // TX arbitration: round-robin across the 5 channel sources.
    // Compute: sources are AW/W/AR (slave inputs). Memory: sources are
    // B/R (master inputs). We pick the same set of 5 candidate slots but
    // only the role-appropriate ones can fire.
    // ------------------------------------------------------------------
    typedef enum logic [2:0] {
        TX_AW, TX_W, TX_B, TX_AR, TX_R
    } tx_chan_t;

    logic [2:0] tx_rr_q, tx_rr_d;

    // Candidate valid/ready per channel source (what we'd send if picked)
    logic c_aw_send, c_w_send, c_b_send, c_ar_send, c_r_send;
    logic c_aw_match, c_w_match, c_b_match, c_ar_match, c_r_match;

    assign c_aw_match = c_aw_send && (tx_rr_q == TX_AW);
    assign c_w_match  = c_w_send  && (tx_rr_q == TX_W);
    assign c_b_match  = c_b_send  && (tx_rr_q == TX_B);
    assign c_ar_match = c_ar_send && (tx_rr_q == TX_AR);
    assign c_r_match  = c_r_send  && (tx_rr_q == TX_R);

    logic tx_any;  // some candidate matched the RR slot
    assign tx_any  = c_aw_match | c_w_match | c_b_match | c_ar_match | c_r_match;

    // paif_tx is asserted only when the current RR slot has a candidate. The
    // RR pointer self-advances every cycle when the current slot is empty so
    // the arbiter scans across all 5 slots and never deadlocks on an empty
    // slot. When a slot is transmitting (paif_tx_valid && paif_tx_ready) the
    // pointer advances to the next slot, giving strict round-robin fairness.
    logic tx_accept;
    assign tx_accept = paif_tx_valid && paif_tx_ready;

    always_comb begin
        tx_rr_d = tx_rr_q;
        if (tx_accept) begin
            tx_rr_d = tx_rr_q + 3'd1;
        end else if (!tx_any) begin
            // Current slot empty — scan to next slot to look for a candidate.
            tx_rr_d = tx_rr_q + 3'd1;
        end
    end

    always_ff @(posedge hipi_logic_clk or negedge rst_n) begin
        if (!rst_n) tx_rr_q <= '0;
        else        tx_rr_q <= tx_rr_d;
    end

    // ------------------------------------------------------------------
    // Compute-side (AXI slave) accept logic + memory-side (AXI master) drive.
    // A single set of channel-source candidates feeds the TX arbiter.
    // ------------------------------------------------------------------
    // ---- AW source: on COMPUTE, accept from s_axi_aw.
    assign c_aw_send    = s_axi_aw_valid;
    assign s_axi_aw_ready = c_aw_match && paif_tx_ready;

    // ---- W source: COMPUTE accepts from s_axi_w.
    assign c_w_send     = s_axi_w_valid;
    assign s_axi_w_ready = c_w_match && paif_tx_ready;

    // ---- AR source: COMPUTE accepts from s_axi_ar.
    assign c_ar_send    = s_axi_ar_valid;
    assign s_axi_ar_ready = c_ar_match && paif_tx_ready;

    // ---- B source: MEMORY accepts from m_axi_b (responses to forward back).
    assign c_b_send     = m_axi_b_valid;

    // ---- R source: MEMORY accepts from m_axi_r.
    assign c_r_send     = m_axi_r_valid;

    // ------------------------------------------------------------------
    // paif_tx packer
    // ------------------------------------------------------------------
    always_comb begin
        paif_tx_valid = tx_any;
        paif_tx_data  = '0;

        if (c_aw_match) begin
            paif_tx_data[F_CHAN_LB +: F_CHAN_W] = CHAN_AW;
            paif_tx_data[F_ID_LB   +: F_ID_W  ] = s_axi_aw_id;
            paif_tx_data[F_ADDR_LB +: F_ADDR_W] = s_axi_aw_addr;
            paif_tx_data[F_LEN_LB  +: F_LEN_W ] = s_axi_aw_len;
            paif_tx_data[F_SIZE_LB +: F_SIZE_W] = s_axi_aw_size;
            paif_tx_data[F_BRST_LB +: F_BRST_W] = s_axi_aw_burst;
        end else if (c_w_match) begin
            paif_tx_data[F_CHAN_LB +: F_CHAN_W] = CHAN_W;
            paif_tx_data[F_ID_LB   +: F_ID_W  ] = '0;  // W carries no id in AXI
            paif_tx_data[F_DATA_LB +: F_DATA_W] = s_axi_w_data;
            paif_tx_data[F_STRB_LB +: F_STRB_W] = s_axi_w_strb;
            paif_tx_data[F_LAST_LB]             = s_axi_w_last;
        end else if (c_b_match) begin
            paif_tx_data[F_CHAN_LB +: F_CHAN_W] = CHAN_B;
            paif_tx_data[F_ID_LB   +: F_ID_W  ] = m_axi_b_id;
            paif_tx_data[F_RESP_LB +: F_RESP_W] = m_axi_b_resp;
        end else if (c_ar_match) begin
            paif_tx_data[F_CHAN_LB +: F_CHAN_W] = CHAN_AR;
            paif_tx_data[F_ID_LB   +: F_ID_W  ] = s_axi_ar_id;
            paif_tx_data[F_ADDR_LB +: F_ADDR_W] = s_axi_ar_addr;
            paif_tx_data[F_LEN_LB  +: F_LEN_W ] = s_axi_ar_len;
            paif_tx_data[F_SIZE_LB +: F_SIZE_W] = s_axi_ar_size;
            paif_tx_data[F_BRST_LB +: F_BRST_W] = s_axi_ar_burst;
        end else if (c_r_match) begin
            paif_tx_data[F_CHAN_LB +: F_CHAN_W] = CHAN_R;
            paif_tx_data[F_ID_LB   +: F_ID_W  ] = m_axi_r_id;
            paif_tx_data[F_DATA_LB +: F_DATA_W] = m_axi_r_data;
            paif_tx_data[F_RESP_LB +: F_RESP_W] = m_axi_r_resp;
            paif_tx_data[F_LAST_LB]             = m_axi_r_last;
        end
    end

    // ------------------------------------------------------------------
    // paif_rx depacketizer
    // ------------------------------------------------------------------
    logic [F_CHAN_W-1:0] rx_chan;
    assign rx_chan = paif_rx_data[F_CHAN_LB +: F_CHAN_W];

    // Per-channel accept toward the appropriate destination
    logic rx_to_s_b, rx_to_s_r;     // COMPUTE: drive slave-side B/R outputs
    logic rx_to_m_aw, rx_to_m_w, rx_to_m_ar;  // MEMORY: drive master-side outputs

    always_comb begin
        paif_rx_ready = 1'b0;
        rx_to_s_b     = 1'b0;
        rx_to_s_r     = 1'b0;
        rx_to_m_aw    = 1'b0;
        rx_to_m_w     = 1'b0;
        rx_to_m_ar    = 1'b0;

        if (paif_rx_valid) begin
            unique case (rx_chan)
                CHAN_B: begin
                    // COMPUTE returns B to bridge
                    rx_to_s_b = 1'b1;
                    paif_rx_ready = s_axi_b_ready;
                end
                CHAN_R: begin
                    // COMPUTE returns R to bridge
                    rx_to_s_r = 1'b1;
                    paif_rx_ready = s_axi_r_ready;
                end
                CHAN_AW: begin
                    // MEMORY issues AW to proxy
                    rx_to_m_aw = 1'b1;
                    paif_rx_ready = m_axi_aw_ready;
                end
                CHAN_W: begin
                    // MEMORY issues W to proxy
                    rx_to_m_w = 1'b1;
                    paif_rx_ready = m_axi_w_ready;
                end
                CHAN_AR: begin
                    // MEMORY issues AR to proxy
                    rx_to_m_ar = 1'b1;
                    paif_rx_ready = m_axi_ar_ready;
                end
                default: begin
                    paif_rx_ready = 1'b1;  // drop unknown
                end
            endcase
        end
    end

    // COMPUTE-side B/R outputs
    always_comb begin
        s_axi_b_valid = paif_rx_valid && rx_to_s_b;
        s_axi_b_id    = paif_rx_data[F_ID_LB   +: F_ID_W];
        s_axi_b_resp  = paif_rx_data[F_RESP_LB +: F_RESP_W];

        s_axi_r_valid = paif_rx_valid && rx_to_s_r;
        s_axi_r_id    = paif_rx_data[F_ID_LB   +: F_ID_W];
        s_axi_r_data  = paif_rx_data[F_DATA_LB +: F_DATA_W];
        s_axi_r_resp  = paif_rx_data[F_RESP_LB +: F_RESP_W];
        s_axi_r_last  = paif_rx_data[F_LAST_LB];
    end

    // MEMORY-side AW/W/AR master outputs (driven by depacketized flits) and
    // B/R master-side ready (accept responses to forward back over the link).
    // Single always_comb owns all m_axi_* outputs (xmelab MULAXX fix).
    always_comb begin
        m_axi_aw_valid = paif_rx_valid && rx_to_m_aw;
        m_axi_aw_id    = paif_rx_data[F_ID_LB   +: F_ID_W];
        m_axi_aw_addr  = paif_rx_data[F_ADDR_LB +: F_ADDR_W];
        m_axi_aw_len   = paif_rx_data[F_LEN_LB  +: F_LEN_W];
        m_axi_aw_size  = paif_rx_data[F_SIZE_LB +: F_SIZE_W];
        m_axi_aw_burst = paif_rx_data[F_BRST_LB +: F_BRST_W];

        m_axi_w_valid = paif_rx_valid && rx_to_m_w;
        m_axi_w_data  = paif_rx_data[F_DATA_LB +: F_DATA_W];
        m_axi_w_strb  = paif_rx_data[F_STRB_LB +: F_STRB_W];
        m_axi_w_last  = paif_rx_data[F_LAST_LB];

        m_axi_ar_valid = paif_rx_valid && rx_to_m_ar;
        m_axi_ar_id    = paif_rx_data[F_ID_LB   +: F_ID_W];
        m_axi_ar_addr  = paif_rx_data[F_ADDR_LB +: F_ADDR_W];
        m_axi_ar_len   = paif_rx_data[F_LEN_LB  +: F_LEN_W];
        m_axi_ar_size  = paif_rx_data[F_SIZE_LB +: F_SIZE_W];
        m_axi_ar_burst = paif_rx_data[F_BRST_LB +: F_BRST_W];

        m_axi_b_ready = c_b_match && paif_tx_ready;
        m_axi_r_ready = c_r_match && paif_tx_ready;
    end

endmodule

`default_nettype wire
