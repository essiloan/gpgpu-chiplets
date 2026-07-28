// SPDX-License-Identifier: Apache-2.0
//
// M04d / M11d hipi_csr — host-visible CSR block for HIPI endpoints.
// Implements mas.md §5.7.1 `hipi_csr` (local 0x4000, host global
// 0xFF00_0000_4000..7FFF).
//
//   0x00 LINK_STATE          3b RO   from hipi_link_layer FSM
//   0x04 LINK_CTRL           4b RW   bit0 train_req, bit1 link_reset, bit2 fallback_enable
//   0x08 TRAINING_STATUS    16b RO   per-lane bitmap
//   0x0C LINK_ERROR_COUNTER 16b RC   saturating CRC-9 failures

`default_nettype none

module hipi_csr_block (
    input  logic        clk,        // hipi_sb_clk
    input  logic        rst_n,
    input  logic        csr_req_valid,
    input  logic        csr_req_wr,
    input  logic [15:0] csr_req_addr,
    input  logic [31:0] csr_req_wdata,
    output logic        csr_req_ready,
    output logic [31:0] csr_req_rdata,

    // From link layer FSM
    input  logic [2:0]  link_state_in,
    input  logic [15:0] training_status_in,
    input  logic        crc_error_pulse,    // 1-cycle pulse per CRC failure

    // To link layer
    output logic        train_req,
    output logic        link_reset,
    output logic        fallback_enable
);

    logic [3:0]  link_ctrl_q, link_ctrl_d;
    logic [15:0] err_cnt_q, err_cnt_d;

    always_comb begin
        link_ctrl_d = link_ctrl_q;
        err_cnt_d   = err_cnt_q;

        // RC: saturating counter, write-any-to-clear
        if (crc_error_pulse && err_cnt_q != 16'hFFFF) begin
            err_cnt_d = err_cnt_q + 16'd1;
        end

        if (csr_req_valid && csr_req_wr && csr_req_ready) begin
            case (csr_req_addr[15:0])
                16'h0004: link_ctrl_d = csr_req_wdata[3:0];
                16'h000C: err_cnt_d   = 16'h0;        // write-any-to-clear
                default:  ;
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            link_ctrl_q <= 4'h0;
            err_cnt_q   <= 16'h0;
        end else begin
            link_ctrl_q <= link_ctrl_d;
            err_cnt_q   <= err_cnt_d;
        end
    end

    always_comb begin
        csr_req_rdata = 32'h0;
        case (csr_req_addr[15:0])
            16'h0000: csr_req_rdata = {29'h0, link_state_in};
            16'h0004: csr_req_rdata = {28'h0, link_ctrl_q};
            16'h0008: csr_req_rdata = {16'h0, training_status_in};
            16'h000C: csr_req_rdata = {16'h0, err_cnt_q};
            default:  csr_req_rdata = 32'h0;
        endcase
    end

    assign csr_req_ready   = 1'b1;
    assign train_req       = link_ctrl_q[0];
    assign link_reset      = link_ctrl_q[1];
    assign fallback_enable = link_ctrl_q[2];

endmodule

`default_nettype wire
