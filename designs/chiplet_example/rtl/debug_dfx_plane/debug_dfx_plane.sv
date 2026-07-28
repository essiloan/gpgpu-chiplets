// SPDX-License-Identifier: Apache-2.0
//
// M06 debug_dfx_plane — JTAG TAP, trace buffer (4 KB FIFO), error injection
// mux, debug_lock CSR. Implements mas.md §2.9 and §5.7.1 `debug_dfx` block.
//
// Owner of the debug trace window (CON-05 CLOSED). Drives err_inject_* pulses
// toward M04b/M12/M11 per CSR write.

`default_nettype none

module debug_dfx_plane #(
    parameter int TRACE_FIFO_DEPTH = 256,    // 256 entries x 128b = 4 KB
    parameter int TRACE_DATA_W     = 128
) (
    input  logic        jtag_tck,
    input  logic        jtag_tms,
    input  logic        jtag_tdi,
    input  logic        jtag_trst_n,
    output logic        jtag_tdo,

    input  logic        hipi_sb_clk,
    input  logic        hipi_sb_rst_n,

    // CSR (hipi_sb_clk domain; routed from M01 control_plane_master)
    input  logic        csr_req_valid,
    input  logic        csr_req_wr,
    input  logic [15:0] csr_req_addr,
    input  logic [31:0] csr_req_wdata,
    output logic        csr_req_ready,
    output logic [31:0] csr_req_rdata,

    // Trace inputs (sampled from data plane)
    input  logic        trace_trigger_irq,
    input  logic        trace_trigger_link_error,
    input  logic [TRACE_DATA_W-1:0] trace_din,
    input  logic        trace_din_valid,

    // Error injection outputs
    output logic        err_inj_crc,
    output logic        err_inj_ecc_single,
    output logic        err_inj_ecc_double,
    output logic        err_inj_arq_drop,
    output logic        err_inj_mem_ecc,

    // Trace outputs
    output logic [TRACE_DATA_W-1:0] trace_dout,
    output logic        trace_valid
);

    // ----- debug_dfx CSR registers -----
    logic [31:0] debug_lock_q, debug_lock_d;
    logic [3:0]  trace_ctrl_q, trace_ctrl_d;
    logic [15:0] trace_status_q;
    logic [7:0]  err_inj_q,    err_inj_d;
    logic        unlocked;

    // 0xDEADBEEF unlocks; any other value locks
    assign unlocked = (debug_lock_q == 32'hDEADBEEF);

    always_comb begin
        debug_lock_d = debug_lock_q;
        trace_ctrl_d = trace_ctrl_q;
        err_inj_d    = err_inj_q;

        if (csr_req_valid && csr_req_wr && csr_req_ready) begin
            case (csr_req_addr[15:0])
                16'h0000: debug_lock_d = csr_req_wdata;
                16'h0004: if (unlocked) trace_ctrl_d = csr_req_wdata[3:0];
                16'h000C: if (unlocked) err_inj_d    = csr_req_wdata[7:0];
                default:  ;
            endcase
        end
    end

    always_ff @(posedge hipi_sb_clk or negedge hipi_sb_rst_n) begin
        if (!hipi_sb_rst_n) begin
            debug_lock_q <= 32'h0;
            trace_ctrl_q <= 4'h0;
            err_inj_q    <= 8'h0;
        end else begin
            debug_lock_q <= debug_lock_d;
            trace_ctrl_q <= trace_ctrl_d;
            err_inj_q    <= err_inj_d;
        end
    end

    // ----- Trace FIFO (Phase-1: simple ring buffer) -----
    logic [TRACE_DATA_W-1:0] trace_mem [TRACE_FIFO_DEPTH];
    logic [$clog2(TRACE_FIFO_DEPTH)-1:0] trace_wr_ptr_q, trace_rd_ptr_q;
    logic [15:0] trace_count_q, trace_count_d;
    logic        trace_fire;

    assign trace_fire = trace_ctrl_q[0] /* enable */ &&
                        ((trace_ctrl_q[1] && trace_trigger_irq) ||
                         (trace_ctrl_q[2] && trace_trigger_link_error) ||
                         trace_din_valid);

    always_ff @(posedge hipi_sb_clk or negedge hipi_sb_rst_n) begin
        if (!hipi_sb_rst_n) begin
            trace_wr_ptr_q <= '0;
            trace_rd_ptr_q <= '0;
            trace_count_q  <= '0;
        end else begin
            if (trace_fire && (trace_ctrl_q[3] /* circular */ || trace_count_q < TRACE_FIFO_DEPTH)) begin
                trace_mem[trace_wr_ptr_q] <= trace_din;
                trace_wr_ptr_q <= trace_wr_ptr_q + 1'b1;
                if (!trace_ctrl_q[3] || trace_count_q < TRACE_FIFO_DEPTH) begin
                    trace_count_q <= trace_count_q + 16'd1;
                end
            end
            // Read side: drain when host reads TRACE_STATUS (Phase-1 placeholder)
        end
    end

    assign trace_status_q = trace_count_q;
    assign trace_dout     = trace_mem[trace_rd_ptr_q];
    assign trace_valid    = (trace_count_q != 0);

    // ----- Error injection pulse generator (1-cycle pulse per CSR write) -----
    logic [7:0] err_inj_prev_q;
    always_ff @(posedge hipi_sb_clk or negedge hipi_sb_rst_n) begin
        if (!hipi_sb_rst_n) err_inj_prev_q <= '0;
        else                err_inj_prev_q <= err_inj_q;
    end

    assign err_inj_crc         = unlocked & (err_inj_q[0] & ~err_inj_prev_q[0]);
    assign err_inj_ecc_single  = unlocked & (err_inj_q[1] & ~err_inj_prev_q[1]);
    assign err_inj_ecc_double  = unlocked & (err_inj_q[2] & ~err_inj_prev_q[2]);
    assign err_inj_arq_drop    = unlocked & (err_inj_q[3] & ~err_inj_prev_q[3]);
    assign err_inj_mem_ecc     = unlocked & (err_inj_q[4] & ~err_inj_prev_q[4]);

    // ----- CSR read mux -----
    always_comb begin
        csr_req_rdata = 32'h0;
        case (csr_req_addr[15:0])
            16'h0000: csr_req_rdata = debug_lock_q;
            16'h0004: csr_req_rdata = {28'h0, trace_ctrl_q};
            16'h0008: csr_req_rdata = {16'h0, trace_status_q};
            16'h000C: csr_req_rdata = {24'h0, err_inj_q};
            default:  csr_req_rdata = 32'h0;
        endcase
    end
    assign csr_req_ready = 1'b1;

    // ----- JTAG passthrough (Phase-1: minimal; no scan chain yet) -----
    assign jtag_tdo = jtag_tdi;   // loopback placeholder

endmodule

`default_nettype wire
