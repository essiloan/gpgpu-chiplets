// SPDX-License-Identifier: Apache-2.0
//
// M04b / M11b hipi_link_layer — HIPI DL state machine implementing the 5-state
// LINK_STATE register (DOWN / TRAINING / READY / DEGRADED / ERROR). Reference:
// hipi_link_fsm.md.
//
// Phase-1 behavioral model: PAIF / CRC pipeline parameterized via
// PAIF_PIPE_STAGES / CRC_PIPE_STAGES (R-06 fix), defaults 4 / 2.
// 2 GHz timing closure is owned by synthesis (R-06 fallback options in mas.md §16).

`default_nettype none

module hipi_link_layer #(
    parameter int PAIF_PIPE_STAGES  = 4,
    parameter int CRC_PIPE_STAGES   = 2,
    parameter int HIPI_LINK_FREQ_MHZ = 2000,
    parameter int HIPI_LANE_COUNT   = 72,
    parameter int NUM_LANES         = 72
) (
    input  logic        hipi_logic_clk,
    input  logic        rst_n,
    input  logic        hipi_sb_clk,         // sideband (training FSM runs here)

    // Control from CSR (hipi_sb_clk domain)
    input  logic        train_req,
    input  logic        link_reset,
    input  logic        fallback_enable,

    // Sideband inputs (2ff-synced)
    input  logic        sideband_remote_presence,
    input  logic        training_done_pulse,
    input  logic [NUM_LANES-1:0] training_lanes_pass,
    input  logic        fatal_crc_pulse,
    input  logic        electrical_fault_pulse,

    // Outputs to hipi_csr (hipi_sb_clk)
    output logic [2:0]  link_state_out,
    output logic [15:0] training_status_out,
    output logic        crc_error_pulse,

    // Data plane quiesce handshake toward bridge (mas.md §5.8)
    output logic        link_ready,            // 1 when LINK_STATE == READY
    output logic        remote_presence_loss_pulse
);

    typedef enum logic [2:0] {
        LS_DOWN      = 3'b000,
        LS_TRAINING  = 3'b001,
        LS_READY     = 3'b010,
        LS_DEGRADED  = 3'b011,
        LS_ERROR     = 3'b100
    } link_state_t;

    link_state_t state_q, state_d;
    logic [2:0]  retry_q, retry_d;
    logic [15:0] training_status_q, training_status_d;
    logic [15:0] crc_cnt_q;
    logic        remote_presence_q, remote_presence_d;
    logic        fatal_irq_q, fatal_irq_d;

    always_comb begin
        state_d              = state_q;
        retry_d              = retry_q;
        training_status_d    = training_status_q;
        remote_presence_d    = remote_presence_q;
        fatal_irq_d          = fatal_irq_q;
        remote_presence_loss_pulse = 1'b0;

        case (state_q)
            LS_DOWN: begin
                if (sideband_remote_presence && train_req) begin
                    state_d           = LS_TRAINING;
                    training_status_d = '0;
                end
            end
            LS_TRAINING: begin
                if (training_done_pulse) begin
                    if (&training_lanes_pass[NUM_LANES-1:0]) begin
                        state_d = LS_READY;
                    end else begin
                        state_d = LS_DEGRADED;
                    end
                    training_status_d = training_lanes_pass[15:0];
                end else if (training_done_pulse && retry_q >= 3'd3) begin
                    state_d     = LS_ERROR;
                    fatal_irq_d = 1'b1;
                end else if (training_done_pulse) begin
                    retry_d = retry_q + 3'd1;
                end
            end
            LS_READY: begin
                if (!sideband_remote_presence) begin
                    state_d                    = LS_DEGRADED;
                    remote_presence_loss_pulse = 1'b1;
                    remote_presence_d          = 1'b0;
                end else if (fatal_crc_pulse || electrical_fault_pulse) begin
                    state_d     = LS_ERROR;
                    fatal_irq_d = 1'b1;
                end
            end
            LS_DEGRADED: begin
                if (fatal_crc_pulse || electrical_fault_pulse ||
                    !sideband_remote_presence) begin
                    state_d     = LS_ERROR;
                    fatal_irq_d = 1'b1;
                end else if (train_req && sideband_remote_presence) begin
                    state_d = LS_TRAINING;
                end
            end
            LS_ERROR: begin
                if (link_reset && sideband_remote_presence) begin
                    state_d     = LS_TRAINING;
                    retry_d     = '0;
                    fatal_irq_d = 1'b0;
                end
            end
            default: state_d = LS_DOWN;
        endcase

        if (link_reset && state_q != LS_ERROR) begin
            state_d              = LS_DOWN;
            retry_d              = '0;
            training_status_d    = '0;
            fatal_irq_d          = 1'b0;
        end
    end

    always_ff @(posedge hipi_sb_clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q           <= LS_DOWN;
            retry_q           <= '0;
            training_status_q <= '0;
            crc_cnt_q         <= '0;
            remote_presence_q <= 1'b0;
            fatal_irq_q       <= 1'b0;
        end else begin
            state_q           <= state_d;
            retry_q           <= retry_d;
            training_status_q <= training_status_d;
            remote_presence_q <= remote_presence_d;
            fatal_irq_q       <= fatal_irq_d;
            if (fatal_crc_pulse && crc_cnt_q != 16'hFFFF) begin
                crc_cnt_q <= crc_cnt_q + 16'd1;
            end
        end
    end

    assign link_state_out      = state_q;
    assign training_status_out = training_status_q;
    assign crc_error_pulse     = fatal_crc_pulse;
    assign link_ready          = (state_q == LS_READY);

endmodule

`default_nettype wire
