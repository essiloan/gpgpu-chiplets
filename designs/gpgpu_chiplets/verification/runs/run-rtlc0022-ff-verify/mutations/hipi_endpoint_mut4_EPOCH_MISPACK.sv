// =============================================================================
// Module:      hipi_endpoint
// Design:      gpgpu_chiplets
// Module ID:   M11
// Contract:    architecture/contracts/modules/io/m11_hipi_endpoint_contract.json
// Profile:     architecture/reports/hipi_unified_profile.json
// Req Trace:   SYS-064 SYS-065 SYS-076
//
// PARTIAL FAIL-CLOSED IMPLEMENTATION (~40% scope)
// ================================================
// IMPLEMENTED:
//   1. Lifecycle FSM: 9 states (RESET/SIDEBAND_ALIVE/LINK_PROFILE_CHK/TRAINING/
//      U0_MGMT_SERVICE/SW_COMPAT_CHECK/READY/RETRAIN/FATAL)
//   2. CRC9: poly x^9+x^5+x^4+x+1 (0x119 net = 0x133 w/ degree), seed all-ones
//   3. Counters: crc_error[13:0]>=8192, arq_replay[9:0]>=512,
//               arq_timeout[7:0]>=128, retrain[5:0]>=32,
//               flit_rx[63:0] + flit_tx[63:0] 64-bit saturating
//   4. PAIF 768-bit bus: ports declared, field layout STUB (fail-closed)
//   5. First-fault 168-bit envelope: hold-until-ack, CDC-09 ports present
//
// STUBBED (OI-HIPI-002/003/004 blockers; DUT_PARTIAL_IMPLEMENTATION=1):
//   - PAIF/Flit/CPIF field layout and serialization
//   - ARQ TX_NUM/DET_NUM/buffer depth
//   - PHY/lane/sideband/IO
//   - Width conversion 8:1 AXI / TC queue arbitration
//
// POLICY: lifecycle FSM BLOCKS READY state (data-plane blocked fail-closed).
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module hipi_endpoint_mut4_EPOCH_MISPACK #(
    parameter logic        DUT_PARTIAL_IMPLEMENTATION = 1'b1,
    parameter logic [9:0]  CRC9_POLY             = 10'h133,
    parameter logic [8:0]  CRC9_SEED             = 9'h1FF,
    parameter logic [9:0]  ARQ_REPLAY_THRESHOLD  = 10'd512,
    parameter logic [7:0]  ARQ_TIMEOUT_THRESHOLD = 8'd128,
    parameter logic [13:0] CRC_ERR_THRESHOLD     = 14'd8192,
    parameter logic [5:0]  RETRAIN_THRESHOLD     = 6'd32
) (
    input  logic            clk_hipi,
    input  logic            rst_hipi_n,
    // PAIF 768-bit (field layout STUB; fail-closed)
    output logic [767:0]    paif_tx_data,
    output logic            paif_tx_valid,
    input  logic            paif_tx_ready,
    input  logic [767:0]    paif_rx_data,
    input  logic            paif_rx_valid,
    output logic            paif_rx_ready,
    // Sideband (STUB per OI-HIPI-004)
    output logic            sideband_tx,
    input  logic            sideband_rx,
    // AXI4 mem to M12 — widths per contract
    output logic [125:0]    m_axi_mem_aw,
    output logic            m_axi_mem_aw_valid,
    input  logic            m_axi_mem_aw_ready,
    output logic [1177:0]   m_axi_mem_w,
    output logic            m_axi_mem_w_valid,
    input  logic            m_axi_mem_w_ready,
    input  logic [34:0]     m_axi_mem_b,
    input  logic            m_axi_mem_b_valid,
    output logic            m_axi_mem_b_ready,
    output logic [125:0]    m_axi_mem_ar,
    output logic            m_axi_mem_ar_valid,
    input  logic            m_axi_mem_ar_ready,
    input  logic [1059:0]   m_axi_mem_r,
    input  logic            m_axi_mem_r_valid,
    output logic            m_axi_mem_r_ready,
    // AXI4-Lite ctrl to M13
    output logic [66:0]     m_axil_ctrl_aw,
    output logic            m_axil_ctrl_aw_valid,
    input  logic            m_axil_ctrl_aw_ready,
    output logic [35:0]     m_axil_ctrl_w,
    output logic            m_axil_ctrl_w_valid,
    input  logic            m_axil_ctrl_w_ready,
    input  logic [1:0]      m_axil_ctrl_b,
    input  logic            m_axil_ctrl_b_valid,
    output logic            m_axil_ctrl_b_ready,
    output logic [66:0]     m_axil_ctrl_ar,
    output logic            m_axil_ctrl_ar_valid,
    input  logic            m_axil_ctrl_ar_ready,
    input  logic [33:0]     m_axil_ctrl_r,
    input  logic            m_axil_ctrl_r_valid,
    output logic            m_axil_ctrl_r_ready,
    // First-fault 168-bit (CDC-09 -> M01 u_ff_cdc_hipi)
    output logic [167:0]    first_fault_evt_payload_o,
    output logic            first_fault_evt_valid_o,
    input  logic            first_fault_evt_ack_i,
    // Epoch broadcast from M02 (sync to clk_hipi)
    input  logic [15:0]     event_epoch_i,
    // Status
    output logic [3:0]      link_state_o,
    output logic [63:0]     link_status_snapshot_o,
    // Fail-closed indicator
    output logic            fail_closed_paif_field_layout
);

    // =========================================================================
    // Lifecycle FSM — 9 states, 4-bit encoding
    // =========================================================================
    typedef enum logic [3:0] {
        ST_RESET            = 4'd0,
        ST_SIDEBAND_ALIVE   = 4'd1,
        ST_LINK_PROFILE_CHK = 4'd2,
        ST_TRAINING         = 4'd3,
        ST_U0_MGMT_SERVICE  = 4'd4,
        ST_SW_COMPAT_CHECK  = 4'd5,
        ST_READY            = 4'd6,
        ST_RETRAIN          = 4'd7,
        ST_FATAL            = 4'd8
    } lc_state_t;

    lc_state_t lc_state_q, lc_state_d;

    // =========================================================================
    // Counters (all use >= compare; widths per contract)
    // =========================================================================
    logic [13:0] crc_err_count_q;      // threshold 8192, compare >=
    logic [9:0]  arq_replay_count_q;   // threshold 512,  compare >=
    logic [7:0]  arq_timeout_count_q;  // threshold 128,  compare >=
    logic [5:0]  retrain_count_q;      // threshold 32,   compare >=
    logic [63:0] flit_rx_count_q;      // saturating
    logic        flit_rx_overflow_sticky_q;
    logic [63:0] flit_tx_count_q;      // saturating
    logic        flit_tx_overflow_sticky_q;

    logic crc_err_thresh_hit, arq_replay_thresh_hit;
    logic arq_timeout_thresh_hit, retrain_thresh_hit;

    assign crc_err_thresh_hit     = (crc_err_count_q     >= CRC_ERR_THRESHOLD);
    assign arq_replay_thresh_hit  = (arq_replay_count_q  >= ARQ_REPLAY_THRESHOLD);
    assign arq_timeout_thresh_hit = (arq_timeout_count_q >= ARQ_TIMEOUT_THRESHOLD);
    assign retrain_thresh_hit     = (retrain_count_q     >= RETRAIN_THRESHOLD);

    // =========================================================================
    // CRC9 serial LFSR — poly x^9+x^5+x^4+x+1
    // Taps at positions 0,1,4,5,9 of the generator
    // =========================================================================
    logic [8:0] crc9_state_q;
    logic       crc9_enable;
    logic       crc9_data_in;
    logic [8:0] crc9_next;

    always_comb begin : proc_crc9_next
        automatic logic fb;
        fb           = crc9_state_q[8] ^ crc9_data_in;
        crc9_next[8] = crc9_state_q[7];
        crc9_next[7] = crc9_state_q[6];
        crc9_next[6] = crc9_state_q[5];
        crc9_next[5] = crc9_state_q[4] ^ fb;   // x^5 tap
        crc9_next[4] = crc9_state_q[3] ^ fb;   // x^4 tap
        crc9_next[3] = crc9_state_q[2];
        crc9_next[2] = crc9_state_q[1];
        crc9_next[1] = crc9_state_q[0] ^ fb;   // x^1 tap
        crc9_next[0] = fb;                       // x^0 tap
    end

    // PAIF field layout blocked: tie data input to zero
    assign crc9_data_in = 1'b0;
    // CRC only active in READY (which is blocked by fail-closed policy)
    assign crc9_enable  = (lc_state_q == ST_READY);

    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin : proc_crc9
        if (!rst_hipi_n) crc9_state_q <= CRC9_SEED;
        else if (crc9_enable) crc9_state_q <= crc9_next;
    end

    // CRC error detection — STUB: no flit field layout yet
    logic crc9_rx_error;
    assign crc9_rx_error = 1'b0;

    // =========================================================================
    // Lifecycle FSM combinational next-state
    // =========================================================================
    always_comb begin : proc_lc_next
        lc_state_d = lc_state_q;
        unique case (lc_state_q)
            ST_RESET:            lc_state_d = ST_SIDEBAND_ALIVE;
            ST_SIDEBAND_ALIVE:   lc_state_d = ST_SIDEBAND_ALIVE;
            ST_LINK_PROFILE_CHK: lc_state_d = ST_LINK_PROFILE_CHK;
            ST_TRAINING:         lc_state_d = ST_TRAINING;
            ST_U0_MGMT_SERVICE:  lc_state_d = ST_U0_MGMT_SERVICE;
            ST_SW_COMPAT_CHECK:  lc_state_d = ST_SW_COMPAT_CHECK;
            ST_READY: begin
                if (crc_err_thresh_hit || arq_timeout_thresh_hit)
                    lc_state_d = ST_RETRAIN;
                else if (retrain_thresh_hit)
                    lc_state_d = ST_FATAL;
                else
                    lc_state_d = ST_READY;
            end
            ST_RETRAIN: begin
                if (retrain_thresh_hit) lc_state_d = ST_FATAL;
                else                    lc_state_d = ST_TRAINING;
            end
            ST_FATAL:  lc_state_d = ST_FATAL;
            default:   lc_state_d = ST_FATAL;
        endcase
        // FAIL-CLOSED: block any transition to READY when partial
        if (DUT_PARTIAL_IMPLEMENTATION && (lc_state_d == ST_READY))
            lc_state_d = ST_U0_MGMT_SERVICE;
    end

    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin : proc_lc_reg
        if (!rst_hipi_n) lc_state_q <= ST_RESET;
        else             lc_state_q <= lc_state_d;
    end

    // =========================================================================
    // Counter update registers
    // =========================================================================

    // crc_error_count: 14-bit, saturate, compare >=
    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin : proc_crc_err
        if (!rst_hipi_n)
            crc_err_count_q <= 14'd0;
        else if (lc_state_q == ST_RETRAIN || lc_state_q == ST_RESET)
            crc_err_count_q <= 14'd0;
        else if (crc9_rx_error && !crc_err_thresh_hit)
            crc_err_count_q <= crc_err_count_q + 14'd1;
    end

    // arq_replay_count: 10-bit, STUB — events not wired (OI-HIPI-003)
    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin : proc_arq_replay
        if (!rst_hipi_n)
            arq_replay_count_q <= 10'd0;
        else if (lc_state_q == ST_RETRAIN || lc_state_q == ST_RESET)
            arq_replay_count_q <= 10'd0;
    end

    // arq_timeout_count: 8-bit, STUB
    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin : proc_arq_timeout
        if (!rst_hipi_n)
            arq_timeout_count_q <= 8'd0;
        else if (lc_state_q == ST_RETRAIN || lc_state_q == ST_RESET)
            arq_timeout_count_q <= 8'd0;
    end

    // retrain_count: 6-bit, saturating
    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin : proc_retrain
        if (!rst_hipi_n) begin
            retrain_count_q <= 6'd0;
        end else begin
            // Increment when transitioning OUT of RETRAIN (one retrain event)
            if (lc_state_q == ST_RETRAIN && lc_state_d != ST_RETRAIN) begin
                if (!retrain_thresh_hit)
                    retrain_count_q <= retrain_count_q + 6'd1;
            end
        end
    end

    // flit_rx / flit_tx: 64-bit saturating — STUB (PAIF field layout blocked)
    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin : proc_flit_cnts
        if (!rst_hipi_n) begin
            flit_rx_count_q          <= 64'd0;
            flit_rx_overflow_sticky_q <= 1'b0;
            flit_tx_count_q          <= 64'd0;
            flit_tx_overflow_sticky_q <= 1'b0;
        end
        // no increment: flit events not wired (PAIF field layout blocked)
    end

    // =========================================================================
    // First-fault 168-bit envelope (canonical layout, first_fault_event.yaml)
    //   { event_epoch[167:152], launch_sequence[151:120],
    //     fault_code[119:112], requester_id[111:104], address[103:40],
    //     syndrome[39:8], reset_cause[7:0] }
    // M11 fills only the fields it owns; launch_sequence & reset_cause left 0
    // (filled at M01 aggregation). Both triggers are non-txn link events
    // (crc_err_thresh_hit, retrain_thresh_hit) -> reqid 0xFB (hipi_link).
    // =========================================================================
    // Canonical fault codes from producer_legs (M11 owns_fault_codes):
    //   0x11 HIP_CRC_RETRY_SUCCESS     on crc_err_thresh_hit
    //   0x21 HIP_ARQ_REPLAY_EXHAUSTED  on retrain_thresh_hit (sustained-CRC
    //                                    exhaustion -> DRAIN -> LINK_DOWN -> FATAL)
    localparam logic [7:0] FF_CODE_CRC_THRESH     = 8'h11;
    localparam logic [7:0] FF_CODE_RETRAIN_THRESH = 8'h21;

    logic        ff_pending_q;
    logic [167:0] ff_payload_q;
    logic        ff_trigger;
    logic [7:0]  ff_code_sel;

    always_comb begin : proc_ff_trigger
        ff_trigger  = 1'b0;
        ff_code_sel = 8'h00;
        if (!ff_pending_q) begin
            if (crc_err_thresh_hit) begin
                ff_trigger  = 1'b1;
                ff_code_sel = FF_CODE_CRC_THRESH;
            end else if (retrain_thresh_hit) begin
                ff_trigger  = 1'b1;
                ff_code_sel = FF_CODE_RETRAIN_THRESH;
            end
        end
    end

    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin : proc_ff
        if (!rst_hipi_n) begin
            ff_pending_q <= 1'b0;
            ff_payload_q <= '0;
        end else if (!ff_pending_q && ff_trigger) begin
            ff_pending_q <= 1'b1;
            // Canonical 168-bit envelope (MSB-first concatenation):
            //   event_epoch[167:152] = event_epoch_i (SYSTEM current_epoch)
            //   launch_sequence[151:120] = 0 (NOT M11-owned; M01/M08 fills)
            //   fault_code[119:112]    = ff_code_sel (0x11 or 0x21)
            //   requester_id[111:104]  = 0xFB (hipi_link, non-txn)
            //   address[103:40]        = 0 (link events are non-transactional)
            //   syndrome[39:8]         = {event_epoch[15:0], lc_state[3:0], 12'h0}
            //   reset_cause[7:0]       = 0 (NOT M11-owned; M01/M02 fills)
            ff_payload_q <= {
                16'h0000,             // [167:152] event_epoch ZEROED (MUT4)
                32'h0000_0000,        // [151:120] launch_sequence
                ff_code_sel,          // [119:112] fault_code (0x11 / 0x21)
                8'hFB,                // [111:104] requester_id: hipi_link
                64'd0,                // [103:40]  address
                {16'h0000,            // [39:24]   syndrome[31:16] = ZEROED (MUT4)
                 lc_state_q, 12'h0},  // [23:8]    syndrome[15:0]
                event_epoch_i,        // [15:0]    event_epoch MISPACKED (MUT4)
                8'h00                 // [7:0]     reset_cause
            };
        end else if (ff_pending_q && first_fault_evt_ack_i) begin
            ff_pending_q <= 1'b0;
        end
    end

    // =========================================================================
    // Output assignments
    // =========================================================================
    assign fail_closed_paif_field_layout = DUT_PARTIAL_IMPLEMENTATION;
    assign link_state_o                  = lc_state_q;
    assign first_fault_evt_payload_o     = ff_payload_q;
    assign first_fault_evt_valid_o       = ff_pending_q;

    assign link_status_snapshot_o = {
        flit_tx_overflow_sticky_q,   // [63]
        flit_rx_overflow_sticky_q,   // [62]
        1'b0,                        // [61]
        DUT_PARTIAL_IMPLEMENTATION,  // [60]
        retrain_thresh_hit,          // [59]
        arq_replay_thresh_hit,       // [58]
        arq_timeout_thresh_hit,      // [57]
        crc_err_thresh_hit,          // [56]
        retrain_count_q,             // [55:50]
        arq_timeout_count_q,         // [49:42]
        arq_replay_count_q,          // [41:32]
        crc_err_count_q,             // [31:18]
        2'b00,                       // [17:16]
        lc_state_q,                  // [15:12]
        12'h000                      // [11:0]
    };

    // PAIF: fail-closed
    assign paif_tx_data  = 768'h0;
    assign paif_tx_valid = 1'b0;
    assign paif_rx_ready = 1'b0;

    // Sideband: idle
    assign sideband_tx = 1'b1;

    // AXI4 mem: STUB — no transactions
    assign m_axi_mem_aw       = '0;
    assign m_axi_mem_aw_valid = 1'b0;
    assign m_axi_mem_w        = '0;
    assign m_axi_mem_w_valid  = 1'b0;
    assign m_axi_mem_b_ready  = 1'b0;
    assign m_axi_mem_ar       = '0;
    assign m_axi_mem_ar_valid = 1'b0;
    assign m_axi_mem_r_ready  = 1'b0;

    // AXI4-Lite ctrl: STUB
    assign m_axil_ctrl_aw       = '0;
    assign m_axil_ctrl_aw_valid = 1'b0;
    assign m_axil_ctrl_w        = '0;
    assign m_axil_ctrl_w_valid  = 1'b0;
    assign m_axil_ctrl_b_ready  = 1'b0;
    assign m_axil_ctrl_ar       = '0;
    assign m_axil_ctrl_ar_valid = 1'b0;
    assign m_axil_ctrl_r_ready  = 1'b0;

endmodule : hipi_endpoint_mut4_EPOCH_MISPACK
`default_nettype wire
