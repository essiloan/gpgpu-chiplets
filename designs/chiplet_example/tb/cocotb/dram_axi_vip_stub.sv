// SPDX-License-Identifier: Apache-2.0
//
// TB-side stub of the frozen DRAM_AXI_VIP, used ONLY by the cocotb
// memory_proxy_model integration TB. The frozen designs/chiplet/rtl/dram/
// DRAM_AXI_VIP.sv uses transaction_t struct resets that verilator 5.050
// mis-codegens (assigns an unsigned 0U to a struct typed signal). Since
// the frozen VIP is read-only, this stub provides a minimal functional model
// with the IDENTICAL port list so memory_proxy_model's integrator glue
// (CSR + addr_decode_48to28 + axi_burst_reshape + VIP-wrapper wiring) can be
// exercised under verilator.
//
// Scope: single outstanding read + write, 1x1024b single-beat (len=0, size=7)
// matching how memory_proxy_model drives it via axi_burst_reshape. Backing
// store is an associative array indexed by addr>>7 (128-byte line granularity).
// This stub does NOT model the frozen VIP's read/write latency CSRs (those
// are exercised via the proxy_csr_block unit TB); it returns data immediately
// so the integration TB can verify round-trip wiring.
`timescale 1ns/1ps

module DRAM_AXI_VIP #(
    parameter int CLK_PERIOD_NS   = 1,
    parameter int DATA_WIDTH      = 1024,
    parameter int STRB_WIDTH      = DATA_WIDTH / 8,
    parameter int ID_WIDTH        = 8,
    parameter longint MEM_SIZE_B  = 268435456,
    parameter int ADDR_WIDTH      = $clog2(MEM_SIZE_B),
    parameter int MEM_DEPTH       = MEM_SIZE_B / (DATA_WIDTH / 8),
    parameter int READ_LATENCY    = 50,
    parameter int WRITE_LATENCY   = 20,
    parameter int BURST_MAX       = 256,
    parameter bit ERROR_INJECT    = 0,
    parameter int ERROR_RATE_PPM  = 0
)(
    input  logic                   clk,
    input  logic                   rst_n,

    input  logic                   aw_valid,
    output logic                   aw_ready,
    input  logic [ADDR_WIDTH-1:0]  aw_addr,
    input  logic [ID_WIDTH-1:0]    aw_id,
    input  logic [7:0]             aw_len,
    input  logic [2:0]             aw_size,
    input  logic [1:0]             aw_burst,

    input  logic                   w_valid,
    output logic                   w_ready,
    input  logic [DATA_WIDTH-1:0]  w_data,
    input  logic [STRB_WIDTH-1:0]  w_strb,
    input  logic                   w_last,

    output logic                   b_valid,
    input  logic                   b_ready,
    output logic [1:0]             b_resp,
    output logic [ID_WIDTH-1:0]    b_id,

    input  logic                   ar_valid,
    output logic                   ar_ready,
    input  logic [ADDR_WIDTH-1:0]  ar_addr,
    input  logic [ID_WIDTH-1:0]    ar_id,
    input  logic [7:0]             ar_len,
    input  logic [2:0]             ar_size,
    input  logic [1:0]             ar_burst,

    output logic                   r_valid,
    input  logic                   r_ready,
    output logic [DATA_WIDTH-1:0]  r_data,
    output logic [1:0]             r_resp,
    output logic                   r_last,
    output logic [ID_WIDTH-1:0]    r_id,

    output logic                   mem_ready,
    output logic [31:0]            mem_usage
);
    // Backing store: small directed set of lines (the integration TB writes
    // only a handful of distinct addresses). verilator 5.050 cannot place a
    // 1024-bit-wide VlAssocArray inside an anonymous aggregate, so we use a
    // fixed-size array indexed by the low bits of addr>>7.
    localparam int NUM_LINES = 64;
    logic [DATA_WIDTH-1:0] mem_storage [NUM_LINES];

    // ----- Write path: accept AW + W (single beat, len=0), emit B -----
    typedef enum logic [1:0] { W_IDLE, W_W, W_B } w_state_t;
    w_state_t wstate;
    logic [ADDR_WIDTH-1:0] w_addr_q;
    logic [ID_WIDTH-1:0]   w_id_q;
    logic [DATA_WIDTH-1:0] w_data_q;
    logic [STRB_WIDTH-1:0] w_strb_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wstate <= W_IDLE;
        end else begin
            unique case (wstate)
                W_IDLE: begin
                    if (aw_valid && aw_ready) begin
                        w_addr_q <= aw_addr;
                        w_id_q   <= aw_id;
                        wstate   <= W_W;
                    end
                end
                W_W: begin
                    if (w_valid && w_ready) begin
                        // store line (single-beat; full-line write since reshape
                        // always sends full strb for the 1024b beat)
                        mem_storage[(w_addr_q >> 7) % NUM_LINES] <= w_data;
                        w_data_q <= w_data;
                        w_strb_q <= w_strb;
                        wstate   <= W_B;
                    end
                end
                W_B: begin
                    if (b_valid && b_ready) wstate <= W_IDLE;
                end
            endcase
        end
    end

    always_comb begin
        aw_ready = (wstate == W_IDLE);
        w_ready  = (wstate == W_W);
        b_valid  = (wstate == W_B);
        b_resp   = 2'b00;  // OKAY
        b_id     = w_id_q;
    end

    // ----- Read path: accept AR, emit R (single beat, len=0) -----
    typedef enum logic [1:0] { R_IDLE, R_RESP } r_state_t;
    r_state_t rstate;
    logic [ADDR_WIDTH-1:0] r_addr_q;
    logic [ID_WIDTH-1:0]   r_id_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rstate <= R_IDLE;
        end else begin
            unique case (rstate)
                R_IDLE: begin
                    if (ar_valid && ar_ready) begin
                        r_addr_q <= ar_addr;
                        r_id_q   <= ar_id;
                        rstate   <= R_RESP;
                    end
                end
                R_RESP: begin
                    if (r_valid && r_ready) rstate <= R_IDLE;
                end
            endcase
        end
    end

    always_comb begin
        ar_ready = (rstate == R_IDLE);
        r_valid  = (rstate == R_RESP);
        r_data   = mem_storage[(r_addr_q >> 7) % NUM_LINES];
        r_resp   = 2'b00;
        r_last   = 1'b1;  // single beat
        r_id     = r_id_q;
    end

    assign mem_ready = rst_n;
    assign mem_usage = 32'h0;

endmodule
