// SPDX-License-Identifier: Apache-2.0
//
// M12a axi_burst_reshape — converts bridge-side 8x128b AXI5 burst (len=7, size=4)
// to VIP-side 1x1024b single-beat transaction (len=0, size=7). Bidirectional.
//
// Reference: mas.md §2.6.1 + write_path.md §"M12a axi_burst_reshape".
// FEAS-01 fix: replaces phantom C-01 `aw_size 7<->5 fixup` (VIP functionally
// ignores aw_size but is still driven size=7 for AXI protocol checker).
//
// Burst contract (CON-02 fix) is fixed; no CSR switch needed.
//
// rtl-needs-fix: split AW/AR decoded addresses so the read path uses
// decoded_ar_addr (was sharing decoded_aw_addr); single-driver q/d style for
// all write-address latches.

`default_nettype none

module axi_burst_reshape #(
    parameter int BRIDGE_DATA_W = 128,
    parameter int VIP_DATA_W    = 1024,
    parameter int BEAT_PER_LINE = 8
) (
    input  logic                          clk,
    input  logic                          rst_n,

    // ===== Bridge side (8x128b AXI5 burst; len=7, size=4) =====
    // AW
    input  logic                          b_aw_valid,
    input  logic [47:0]                   b_aw_addr,
    input  logic [7:0]                    b_aw_id,
    input  logic [1:0]                    b_aw_burst,
    output logic                          b_aw_ready,
    // W
    input  logic                          b_w_valid,
    input  logic [BRIDGE_DATA_W-1:0]      b_w_data,
    input  logic [BRIDGE_DATA_W/8-1:0]    b_w_strb,
    input  logic                          b_w_last,
    output logic                          b_w_ready,
    // B
    output logic                          b_b_valid,
    output logic [1:0]                    b_b_resp,
    output logic [7:0]                    b_b_id,
    input  logic                          b_b_ready,

    // AR
    input  logic                          b_ar_valid,
    input  logic [47:0]                   b_ar_addr,
    input  logic [7:0]                    b_ar_id,
    input  logic [1:0]                    b_ar_burst,
    output logic                          b_ar_ready,
    // R
    output logic                          b_r_valid,
    output logic [BRIDGE_DATA_W-1:0]      b_r_data,
    output logic [1:0]                    b_r_resp,
    output logic                          b_r_last,
    output logic [7:0]                    b_r_id,
    input  logic                          b_r_ready,

    // ===== VIP side (1x1024b single-beat; len=0, size=7) =====
    // 28b VIP address comes from upstream addr_decode_48to28; AW and AR each
    // receive their own decoded address (rtl-needs-fix split).
    output logic                          v_aw_valid,
    output logic [27:0]                   v_aw_addr,
    output logic [7:0]                    v_aw_id,
    output logic [7:0]                    v_aw_len,    // always 0
    output logic [2:0]                    v_aw_size,   // always 7
    output logic [1:0]                    v_aw_burst,
    input  logic                          v_aw_ready,
    output logic                          v_w_valid,
    output logic [VIP_DATA_W-1:0]         v_w_data,
    output logic [VIP_DATA_W/8-1:0]       v_w_strb,
    output logic                          v_w_last,
    input  logic                          v_w_ready,
    input  logic                          v_b_valid,
    input  logic [1:0]                    v_b_resp,
    input  logic [7:0]                    v_b_id,
    output logic                          v_b_ready,

    output logic                          v_ar_valid,
    output logic [27:0]                   v_ar_addr,
    output logic [7:0]                    v_ar_id,
    output logic [7:0]                    v_ar_len,
    output logic [2:0]                    v_ar_size,
    output logic [1:0]                    v_ar_burst,
    input  logic                          v_ar_ready,
    input  logic                          v_r_valid,
    input  logic [VIP_DATA_W-1:0]         v_r_data,
    input  logic [1:0]                    v_r_resp,
    input  logic                          v_r_last,
    input  logic [7:0]                    v_r_id,
    output logic                          v_r_ready,

    // 48b->28b decode results supplied by M12b addr_decode_48to28.
    // AW and AR are decoded independently so the read path is not corrupted
    // by an in-flight write address (rtl-needs-fix).
    input  logic [27:0]                   decoded_aw_addr_in,
    input  logic [27:0]                   decoded_ar_addr_in
);

    // ---------- Write direction: collect 8 beats, emit 1x1024b ----------
    typedef enum logic [2:0] {
        W_IDLE,
        W_RECV,
        W_EMIT_AW,
        W_EMIT_W,
        W_RECV_B
    } w_state_t;

    w_state_t                    wstate_q, wstate_d;
    logic [VIP_DATA_W-1:0]       wbuf_q, wbuf_d;
    logic [VIP_DATA_W/8-1:0]     sbuf_q, sbuf_d;
    logic [2:0]                  wbeat_q, wbeat_d;
    logic [27:0]                 w_aw_addr_q, w_aw_addr_d;
    logic [7:0]                  w_aw_id_q, w_aw_id_d;
    logic [1:0]                  w_aw_burst_q, w_aw_burst_d;

    always_comb begin
        wstate_d     = wstate_q;
        wbeat_d      = wbeat_q;
        wbuf_d       = wbuf_q;
        sbuf_d       = sbuf_q;
        w_aw_addr_d  = w_aw_addr_q;
        w_aw_id_d    = w_aw_id_q;
        w_aw_burst_d = w_aw_burst_q;
        b_aw_ready   = 1'b0;
        b_w_ready    = 1'b0;
        b_b_valid    = 1'b0;
        b_b_resp     = 2'b00;
        b_b_id       = w_aw_id_q;
        v_aw_valid   = 1'b0;
        v_aw_addr    = w_aw_addr_q;
        v_aw_id      = w_aw_id_q;
        v_aw_len     = 8'd0;          // CON-02 fix: VIP side len=0
        v_aw_size    = 3'd7;          // CON-02 fix: VIP side size=7
        v_aw_burst   = w_aw_burst_q;
        v_w_valid    = 1'b0;
        v_w_data     = wbuf_q;
        v_w_strb     = sbuf_q;
        v_w_last     = 1'b1;
        v_b_ready    = 1'b1;

        case (wstate_q)
            W_IDLE: begin
                b_aw_ready = 1'b1;
                if (b_aw_valid && b_aw_ready) begin
                    w_aw_addr_d  = decoded_aw_addr_in;
                    w_aw_id_d    = b_aw_id;
                    w_aw_burst_d = b_aw_burst;
                    wbeat_d      = '0;
                    wstate_d     = W_RECV;
                end
            end
            W_RECV: begin
                b_w_ready = 1'b1;
                if (b_w_valid && b_w_ready) begin
                    wbuf_d[(128*wbeat_q) +: 128] = b_w_data;
                    sbuf_d[(16*wbeat_q)  +: 16]  = b_w_strb;
                    if (b_w_last) begin
                        wstate_d = W_EMIT_AW;
                    end else begin
                        wbeat_d  = wbeat_q + 3'd1;
                    end
                end
            end
            W_EMIT_AW: begin
                v_aw_valid = 1'b1;
                if (v_aw_ready) wstate_d = W_EMIT_W;
            end
            W_EMIT_W: begin
                v_w_valid = 1'b1;
                if (v_w_ready) wstate_d = W_RECV_B;
            end
            W_RECV_B: begin
                if (v_b_valid) begin
                    b_b_valid = 1'b1;
                    b_b_id    = v_b_id;
                    b_b_resp  = v_b_resp;
                    if (b_b_ready) wstate_d = W_IDLE;
                end
            end
            default: wstate_d = W_IDLE;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wstate_q     <= W_IDLE;
            wbeat_q      <= '0;
            wbuf_q       <= '0;
            sbuf_q       <= '0;
            w_aw_addr_q  <= '0;
            w_aw_id_q    <= '0;
            w_aw_burst_q <= '0;
        end else begin
            wstate_q     <= wstate_d;
            wbeat_q      <= wbeat_d;
            wbuf_q       <= wbuf_d;
            sbuf_q       <= sbuf_d;
            w_aw_addr_q  <= w_aw_addr_d;
            w_aw_id_q    <= w_aw_id_d;
            w_aw_burst_q <= w_aw_burst_d;
        end
    end

    // ---------- Read direction: VIP returns 1x1024b, reshape to 8x128b ----------
    typedef enum logic [1:0] { R_IDLE, R_AR, R_RCV, R_EMIT } r_state_t;
    r_state_t              rstate_q, rstate_d;
    logic [VIP_DATA_W-1:0] rbuf_q, rbuf_d;
    logic [2:0]            rbeat_q, rbeat_d;
    logic [7:0]            r_ar_id_q, r_ar_id_d;
    logic [1:0]            r_ar_burst_q, r_ar_burst_d;
    logic [27:0]           r_ar_addr_q, r_ar_addr_d;
    logic [7:0]            r_r_id_q, r_r_id_d;

    always_comb begin
        rstate_d      = rstate_q;
        rbeat_d       = rbeat_q;
        rbuf_d        = rbuf_q;
        r_ar_id_d     = r_ar_id_q;
        r_ar_burst_d  = r_ar_burst_q;
        r_ar_addr_d   = r_ar_addr_q;
        r_r_id_d      = r_r_id_q;
        b_ar_ready    = 1'b0;
        b_r_valid     = 1'b0;
        b_r_data      = rbuf_q[(128*rbeat_q) +: 128];
        b_r_resp      = 2'b00;
        b_r_last      = (rbeat_q == 3'd7);
        b_r_id        = r_r_id_q;
        v_ar_valid    = 1'b0;
        v_ar_addr     = r_ar_addr_q;   // uses AR-decoded addr (rtl-needs-fix)
        v_ar_id       = r_ar_id_q;
        v_ar_len      = 8'd0;
        v_ar_size     = 3'd7;
        v_ar_burst    = r_ar_burst_q;
        v_r_ready     = 1'b1;

        case (rstate_q)
            R_IDLE: begin
                b_ar_ready = 1'b1;
                if (b_ar_valid && b_ar_ready) begin
                    r_ar_id_d    = b_ar_id;
                    r_ar_burst_d = b_ar_burst;
                    r_ar_addr_d  = decoded_ar_addr_in;
                    rstate_d     = R_AR;
                end
            end
            R_AR: begin
                v_ar_valid = 1'b1;
                if (v_ar_ready) rstate_d = R_RCV;
            end
            R_RCV: begin
                if (v_r_valid) begin
                    rbuf_d  = v_r_data;
                    r_r_id_d = v_r_id;
                    rstate_d = R_EMIT;
                    rbeat_d  = '0;
                end
            end
            R_EMIT: begin
                b_r_valid = 1'b1;
                if (b_r_ready) begin
                    if (rbeat_q == 3'd7) rstate_d = R_IDLE;
                    else                 rbeat_d  = rbeat_q + 3'd1;
                end
            end
            default: rstate_d = R_IDLE;
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rstate_q     <= R_IDLE;
            rbeat_q      <= '0;
            rbuf_q       <= '0;
            r_ar_id_q    <= '0;
            r_r_id_q     <= '0;
            r_ar_burst_q <= '0;
            r_ar_addr_q  <= '0;
        end else begin
            rstate_q     <= rstate_d;
            rbeat_q      <= rbeat_d;
            rbuf_q       <= rbuf_d;
            r_ar_id_q    <= r_ar_id_d;
            r_r_id_q     <= r_r_id_d;
            r_ar_burst_q <= r_ar_burst_d;
            r_ar_addr_q  <= r_ar_addr_d;
        end
    end

endmodule

`default_nettype wire
