// SPDX-License-Identifier: Apache-2.0
//
// M03d width_adapter_1024_128 — converts the GPU's 1024b TileLink data beat
// into 8 × 128b AXI5 beats (write path), and the reverse on read return.
// Also splits the 128b mask into 8 × 16b w_strb beats.
//
// Reference: mas.md §5.2 BEAT_PER_LINE=8, §5.5 timing table, write_path.md F4.
// Burst contract (CON-02): bridge side emits len=7, size=4 (8 beats × 128b).
// Each cache line (1024b) → 8 beats; `w_last` is asserted on beat index 7.

`default_nettype none

module width_adapter_1024_128 (
    input  logic         clk,
    input  logic         rst_n,

    // ===== Write path: 1024b GPU -> 8x128b AXI W beats =====
    input  logic         wr_start,
    input  logic [1023:0] wr_data_1024,
    input  logic [127:0]  wr_mask_128,
    output logic         wr_busy,

    output logic         w_valid_o,
    output logic [127:0] w_data_o,
    output logic [15:0]  w_strb_o,
    output logic         w_last_o,
    input  logic         w_ready_i,
    output logic         w_done
);

    localparam int BEAT_PER_LINE = 8;     // mas.md §5.2 BEAT_PER_LINE
    localparam int BEAT_W        = 128;
    localparam int STRB_W        = 16;

    logic [2:0]            beat_idx_q, beat_idx_d;
    logic                  active_q, active_d;
    logic [BEAT_PER_LINE-1:0][BEAT_W-1:0]  data_buf;
    logic [BEAT_PER_LINE-1:0][STRB_W-1:0]  strb_buf;

    // Latch the 1024b + 128b on wr_start (single cycle).
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_buf <= '0;
            strb_buf <= '0;
        end else if (wr_start && !active_q) begin
            data_buf <= wr_data_1024;
            strb_buf <= wr_mask_128;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            beat_idx_q <= 3'd0;
            active_q   <= 1'b0;
        end else begin
            if (wr_start && !active_q) begin
                active_q   <= 1'b1;
                beat_idx_q <= 3'd0;
            end else if (active_q && w_valid_o && w_ready_i) begin
                if (w_last_o) begin
                    active_q   <= 1'b0;
                    beat_idx_q <= 3'd0;
                end else begin
                    beat_idx_q <= beat_idx_q + 3'd1;
                end
            end
        end
    end

    assign active_d   = active_q;
    assign wr_busy    = active_q | wr_start;
    assign w_valid_o  = active_q;
    assign w_data_o   = data_buf[beat_idx_q];
    assign w_strb_o   = strb_buf[beat_idx_q];
    assign w_last_o   = active_q && (beat_idx_q == 3'd7);
    assign w_done     = active_q && w_last_o && w_ready_i;

endmodule

`default_nettype wire
