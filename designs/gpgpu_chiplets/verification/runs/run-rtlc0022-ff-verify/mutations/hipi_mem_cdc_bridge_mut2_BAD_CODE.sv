// =============================================================================
// Module:      hipi_mem_cdc_bridge
// Design:      gpgpu_chiplets
// Module ID:   M12
// Contract:    architecture/contracts/modules/io/m12_hipi_mem_cdc_bridge_contract.json
// Req Trace:   SYS-064 SYS-071
//
// Description: CDC bridge from clk_hipi to clk_mem for HIPI bulk AXI4 memory
//   traffic.  5 async FIFOs (one per AXI4 channel) using Gray-code pointer
//   synchronization (2-FF sync stages per contract CDC-03).
//
//   Channel widths and depths (from contract fifo_params):
//     AW: width=126,  depth=16,  dir=hipi->mem
//     W:  width=1178, depth=128, dir=hipi->mem
//     B:  width=35,   depth=16,  dir=mem->hipi
//     AR: width=126,  depth=16,  dir=hipi->mem
//     R:  width=1060, depth=128, dir=mem->hipi
//
//   First-fault 168-bit envelope from HIPI side (CDC-09 -> M01 u_ff_cdc_hipi).
//   drain_count[5:0] >= 6'd32  (C3F: widened from [4:0], >= NOT ==)
//   fifo_overflow_count[7:0] >= 8'd128
//
// CDC rules (contract):
//   - 2-FF synchronizer for Gray-code pointers (SYNC_STAGES=2)
//   - Multi-bit data path NEVER uses per-bit synchronizer
//   - Registered Gray pointer, per-bit single-transition guarantee
//   - Epoch flush on reset
//
// Clock/Reset: clk_hipi+rst_hipi_n / clk_mem+rst_mem_n (async assert)
// Synthesis:   Genus-synthesizable
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

// ---------------------------------------------------------------------------
// hipi_mem_cdc_bridge: top module
// ---------------------------------------------------------------------------
module hipi_mem_cdc_bridge_mut2_BAD_CODE (
    input  logic          clk_hipi,
    input  logic          rst_hipi_n,
    input  logic          clk_mem,
    input  logic          rst_mem_n,
    // Slave AXI4 (from M11, clk_hipi domain)
    input  logic [125:0]  s_axi_aw,
    input  logic          s_axi_aw_valid,
    output logic          s_axi_aw_ready,
    input  logic [1177:0] s_axi_w,
    input  logic          s_axi_w_valid,
    output logic          s_axi_w_ready,
    output logic [34:0]   s_axi_b,
    output logic          s_axi_b_valid,
    input  logic          s_axi_b_ready,
    input  logic [125:0]  s_axi_ar,
    input  logic          s_axi_ar_valid,
    output logic          s_axi_ar_ready,
    output logic [1059:0] s_axi_r,
    output logic          s_axi_r_valid,
    input  logic          s_axi_r_ready,
    // Master AXI4 (to M10, clk_mem domain)
    output logic [125:0]  m_axi_aw,
    output logic          m_axi_aw_valid,
    input  logic          m_axi_aw_ready,
    output logic [1177:0] m_axi_w,
    output logic          m_axi_w_valid,
    input  logic          m_axi_w_ready,
    input  logic [34:0]   m_axi_b,
    input  logic          m_axi_b_valid,
    output logic          m_axi_b_ready,
    output logic [125:0]  m_axi_ar,
    output logic          m_axi_ar_valid,
    input  logic          m_axi_ar_ready,
    input  logic [1059:0] m_axi_r,
    input  logic          m_axi_r_valid,
    output logic          m_axi_r_ready,
    // First-fault (CDC-09, clk_hipi -> M01)
    output logic [167:0]  first_fault_evt_payload_o,
    output logic          first_fault_evt_valid_o,
    input  logic          first_fault_evt_ack_i,
    input  logic [15:0]   event_epoch_i,
    input  logic          drain_request_i
);

    // =========================================================================
    // FIFO instance wires
    // =========================================================================
    logic          aw_push_en,  aw_push_full,  aw_pop_en,  aw_pop_empty;
    logic [125:0]  aw_pop_data;
    logic          w_push_en,   w_push_full,   w_pop_en,   w_pop_empty;
    logic [1177:0] w_pop_data;
    logic          b_push_en,   b_push_full,   b_pop_en,   b_pop_empty;
    logic [34:0]   b_pop_data;
    logic [34:0]   b_push_data_w;   // mem->hipi: B payload
    logic          ar_push_en,  ar_push_full,  ar_pop_en,  ar_pop_empty;
    logic [125:0]  ar_pop_data;
    logic          r_push_en,   r_push_full,   r_pop_en,   r_pop_empty;
    logic [1059:0] r_pop_data;
    logic [1059:0] r_push_data_w;   // mem->hipi: R payload

    // =========================================================================
    // AXI4 hipi-side interface wiring
    // =========================================================================
    assign aw_push_en     = s_axi_aw_valid && !aw_push_full;
    assign s_axi_aw_ready = !aw_push_full;
    assign w_push_en      = s_axi_w_valid  && !w_push_full;
    assign s_axi_w_ready  = !w_push_full;
    assign b_pop_en       = !b_pop_empty   && s_axi_b_ready;
    assign s_axi_b        = b_pop_data;
    assign s_axi_b_valid  = !b_pop_empty;
    assign ar_push_en     = s_axi_ar_valid && !ar_push_full;
    assign s_axi_ar_ready = !ar_push_full;
    assign r_pop_en       = !r_pop_empty   && s_axi_r_ready;
    assign s_axi_r        = r_pop_data;
    assign s_axi_r_valid  = !r_pop_empty;

    // =========================================================================
    // AXI4 mem-side interface wiring
    // =========================================================================
    assign aw_pop_en       = !aw_pop_empty && m_axi_aw_ready;
    assign m_axi_aw        = aw_pop_data;
    assign m_axi_aw_valid  = !aw_pop_empty;
    assign w_pop_en        = !w_pop_empty  && m_axi_w_ready;
    assign m_axi_w         = w_pop_data;
    assign m_axi_w_valid   = !w_pop_empty;
    assign b_push_en       = m_axi_b_valid && !b_push_full;
    assign b_push_data_w   = m_axi_b;
    assign m_axi_b_ready   = !b_push_full;
    assign ar_pop_en       = !ar_pop_empty && m_axi_ar_ready;
    assign m_axi_ar        = ar_pop_data;
    assign m_axi_ar_valid  = !ar_pop_empty;
    assign r_push_en       = m_axi_r_valid && !r_push_full;
    assign r_push_data_w   = m_axi_r;
    assign m_axi_r_ready   = !r_push_full;

    // Push data wires for mem->hipi FIFOs (declared above in FIFO wires section)

    // =========================================================================
    // FIFO instantiations (5x cbb_async_fifo_gray per contract CDC-03)
    // Using local async_gray_fifo module below
    // =========================================================================
    // AW: 126-bit x 16-deep, hipi->mem
    async_gray_fifo #(.WIDTH(126), .DEPTH(16), .SYNC_STAGES(2)) u_fifo_aw (
        .wclk(clk_hipi), .wrst_n(rst_hipi_n), .rclk(clk_mem),  .rrst_n(rst_mem_n),
        .push_en(aw_push_en), .push_data(s_axi_aw), .push_full(aw_push_full),
        .pop_en(aw_pop_en),   .pop_data(aw_pop_data), .pop_empty(aw_pop_empty)
    );
    // W: 1178-bit x 128-deep, hipi->mem
    async_gray_fifo #(.WIDTH(1178), .DEPTH(128), .SYNC_STAGES(2)) u_fifo_w (
        .wclk(clk_hipi), .wrst_n(rst_hipi_n), .rclk(clk_mem),  .rrst_n(rst_mem_n),
        .push_en(w_push_en), .push_data(s_axi_w), .push_full(w_push_full),
        .pop_en(w_pop_en),   .pop_data(w_pop_data), .pop_empty(w_pop_empty)
    );
    // B: 35-bit x 16-deep, mem->hipi
    async_gray_fifo #(.WIDTH(35), .DEPTH(16), .SYNC_STAGES(2)) u_fifo_b (
        .wclk(clk_mem),  .wrst_n(rst_mem_n),  .rclk(clk_hipi), .rrst_n(rst_hipi_n),
        .push_en(b_push_en), .push_data(b_push_data_w), .push_full(b_push_full),
        .pop_en(b_pop_en),   .pop_data(b_pop_data),     .pop_empty(b_pop_empty)
    );
    // AR: 126-bit x 16-deep, hipi->mem
    async_gray_fifo #(.WIDTH(126), .DEPTH(16), .SYNC_STAGES(2)) u_fifo_ar (
        .wclk(clk_hipi), .wrst_n(rst_hipi_n), .rclk(clk_mem),  .rrst_n(rst_mem_n),
        .push_en(ar_push_en), .push_data(s_axi_ar), .push_full(ar_push_full),
        .pop_en(ar_pop_en),   .pop_data(ar_pop_data), .pop_empty(ar_pop_empty)
    );
    // R: 1060-bit x 128-deep, mem->hipi
    async_gray_fifo #(.WIDTH(1060), .DEPTH(128), .SYNC_STAGES(2)) u_fifo_r (
        .wclk(clk_mem),  .wrst_n(rst_mem_n),  .rclk(clk_hipi), .rrst_n(rst_hipi_n),
        .push_en(r_push_en), .push_data(r_push_data_w), .push_full(r_push_full),
        .pop_en(r_pop_en),   .pop_data(r_pop_data),     .pop_empty(r_pop_empty)
    );

    // =========================================================================
    // Overflow detection (HIPI domain — all push-side overflow)
    // =========================================================================
    logic fifo_overflow_pulse;
    assign fifo_overflow_pulse =
        (s_axi_aw_valid && aw_push_full) ||
        (s_axi_w_valid  && w_push_full)  ||
        (m_axi_b_valid  && b_push_full)  ||
        (s_axi_ar_valid && ar_push_full) ||
        (m_axi_r_valid  && r_push_full);

    // =========================================================================
    // Counters (clk_hipi domain)
    // =========================================================================
    logic [5:0] drain_count_q;
    logic [7:0] fifo_overflow_count_q;

    logic drain_threshold_hit;
    logic fifo_overflow_threshold;
    assign drain_threshold_hit     = (drain_count_q           >= 6'd32);
    assign fifo_overflow_threshold = (fifo_overflow_count_q   >= 8'd128);

    // =========================================================================
    // Drain FSM (clk_hipi domain)
    // =========================================================================
    typedef enum logic [1:0] {
        DR_IDLE  = 2'b00,
        DR_DRAIN = 2'b01,
        DR_FAULT = 2'b10
    } drain_state_t;

    drain_state_t dr_state_q, dr_state_d;

    // Drain complete: all hipi->mem push FIFOs empty (visible in pop domain,
    // but conservatively use push-domain view via full/empty)
    logic drain_complete;
    assign drain_complete = aw_pop_empty && w_pop_empty && ar_pop_empty;

    always_comb begin : proc_drain_next
        dr_state_d = dr_state_q;
        case (dr_state_q)
            DR_IDLE:  if (drain_request_i)   dr_state_d = DR_DRAIN;
            DR_DRAIN: if (drain_threshold_hit) dr_state_d = DR_FAULT;
                      else if (drain_complete) dr_state_d = DR_IDLE;
            DR_FAULT: dr_state_d = DR_FAULT;
            default:  dr_state_d = DR_IDLE;
        endcase
    end

    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n) begin
            dr_state_q    <= DR_IDLE;
            drain_count_q <= 6'd0;
        end else begin
            dr_state_q <= dr_state_d;
            if (dr_state_q == DR_DRAIN && !drain_complete)
                drain_count_q <= (drain_count_q >= 6'd63) ? 6'd63 : drain_count_q + 6'd1;
            else if (dr_state_q == DR_IDLE)
                drain_count_q <= 6'd0;
        end
    end

    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n)
            fifo_overflow_count_q <= 8'd0;
        else if (fifo_overflow_pulse)
            fifo_overflow_count_q <= (fifo_overflow_count_q == 8'hFF) ?
                                      8'hFF : fifo_overflow_count_q + 8'd1;
    end

    // =========================================================================
    // First-fault event (CDC-09, clk_hipi -> M01 u_ff_cdc_hipi)
    // =========================================================================
    logic         ff_active_q;
    logic [167:0] ff_payload_q;
    logic         ff_trigger;

    assign ff_trigger = !ff_active_q && (
        (dr_state_d == DR_FAULT && dr_state_q != DR_FAULT) ||
        fifo_overflow_threshold
    );

    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n) begin
            ff_active_q  <= 1'b0;
            ff_payload_q <= 168'h0;
        end else if (ff_trigger) begin
            ff_active_q             <= 1'b1;
            ff_payload_q            <= 168'h0;
            ff_payload_q[167:152]   <= event_epoch_i;
            // Canonical 168-bit envelope layout (first_fault_event.yaml):
            //   { event_epoch[167:152], launch_sequence[151:120],
            //     fault_code[119:112], requester_id[111:104], address[103:40],
            //     syndrome[39:8], reset_cause[7:0] }
            // M12 owns ONLY 0x35 (EPOCH_HANDOFF_STALE) for any drain/overflow
            // fault; disambiguated by reqid 0xF5 + syndrome (hipi-side leg).
            // launch_sequence/reset_cause left 0 (filled at M01 aggregation).
            ff_payload_q[151:120]   <= 32'h0000_0000;   // launch_sequence: NOT M12-owned
            ff_payload_q[119:112]   <= 8'h05;           // MUT2: UNAUTHORIZED CODE (0x05 not in any producer)
            ff_payload_q[111:104]   <= 8'hF5;           // requester_id: epoch_handoff (non-txn)
            ff_payload_q[103:40]    <= 64'd0;           // address: 0 for M12 (not tied to AXI addr)
            // syndrome: {reserved[3:0]=0, side=1'b1, leg_id=3'b010 (M12 hipi-side),
            //             stuck_epoch=8'h00, new_epoch=8'h00, old_epoch=8'h00}
            // MSB->LSB: 0000 1 010 00000000 00000000 00000000 = 0x0A00_0000
            ff_payload_q[39:8]      <= 32'h0A00_0000;
            ff_payload_q[7:0]       <= 8'h00;           // reset_cause: NOT M12-owned
        end else if (ff_active_q && first_fault_evt_ack_i) begin
            ff_active_q <= 1'b0;
        end
    end

    assign first_fault_evt_payload_o = ff_payload_q;
    assign first_fault_evt_valid_o   = ff_active_q;

endmodule : hipi_mem_cdc_bridge_mut2_BAD_CODE


// =============================================================================
// async_gray_fifo — Gray-pointer async FIFO
// 2-FF sync on both pointer directions; data in register array.
// =============================================================================
module async_gray_fifo #(
    parameter int unsigned WIDTH       = 8,
    parameter int unsigned DEPTH       = 16,
    parameter int unsigned SYNC_STAGES = 2
) (
    input  logic              wclk,
    input  logic              wrst_n,
    input  logic              rclk,
    input  logic              rrst_n,
    input  logic              push_en,
    input  logic [WIDTH-1:0]  push_data,
    output logic              push_full,
    input  logic              pop_en,
    output logic [WIDTH-1:0]  pop_data,
    output logic              pop_empty
);
    localparam int ABITS = $clog2(DEPTH);

    logic [WIDTH-1:0] mem_q [0:DEPTH-1];

    logic [ABITS:0] wptr_bin_q, wptr_bin_d;
    logic [ABITS:0] wptr_gray_q;
    logic [ABITS:0] wptr_gray_sync_q [0:SYNC_STAGES-1];

    logic [ABITS:0] rptr_bin_q, rptr_bin_d;
    logic [ABITS:0] rptr_gray_q;
    logic [ABITS:0] rptr_gray_sync_q [0:SYNC_STAGES-1];

    function automatic logic [ABITS:0] bin2gray(input logic [ABITS:0] b);
        bin2gray = b ^ (b >> 1);
    endfunction

    function automatic logic [ABITS:0] gray2bin(input logic [ABITS:0] g);
        logic [ABITS:0] b;
        int i;
        b[ABITS] = g[ABITS];
        for (i = ABITS-1; i >= 0; i = i - 1)
            b[i] = b[i+1] ^ g[i];
        gray2bin = b;
    endfunction

    logic [ABITS:0] rptr_bin_synced;
    logic [ABITS:0] wptr_bin_synced;
    assign rptr_bin_synced = gray2bin(rptr_gray_sync_q[SYNC_STAGES-1]);
    assign wptr_bin_synced = gray2bin(wptr_gray_sync_q[SYNC_STAGES-1]);

    logic [ABITS:0] used_wside;
    assign used_wside  = wptr_bin_q - rptr_bin_synced;
    assign push_full   = (used_wside >= DEPTH[ABITS:0]);
    assign pop_empty   = (rptr_bin_q == wptr_bin_synced);

    always_comb begin
        wptr_bin_d = wptr_bin_q;
        if (push_en && !push_full) wptr_bin_d = wptr_bin_q + {{ABITS{1'b0}}, 1'b1};
    end
    always_ff @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wptr_bin_q  <= '0;
            wptr_gray_q <= '0;
        end else begin
            wptr_bin_q  <= wptr_bin_d;
            wptr_gray_q <= bin2gray(wptr_bin_d);
        end
    end

    always_comb begin
        rptr_bin_d = rptr_bin_q;
        if (pop_en && !pop_empty) rptr_bin_d = rptr_bin_q + {{ABITS{1'b0}}, 1'b1};
    end
    always_ff @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rptr_bin_q  <= '0;
            rptr_gray_q <= '0;
        end else begin
            rptr_bin_q  <= rptr_bin_d;
            rptr_gray_q <= bin2gray(rptr_bin_d);
        end
    end

    genvar gi;
    generate
        for (gi = 0; gi < SYNC_STAGES; gi++) begin : gen_rptr_sync
            always_ff @(posedge wclk or negedge wrst_n) begin
                if (!wrst_n) rptr_gray_sync_q[gi] <= '0;
                else if (gi == 0) rptr_gray_sync_q[gi] <= rptr_gray_q;
                else              rptr_gray_sync_q[gi] <= rptr_gray_sync_q[gi-1];
            end
        end
        for (gi = 0; gi < SYNC_STAGES; gi++) begin : gen_wptr_sync
            always_ff @(posedge rclk or negedge rrst_n) begin
                if (!rrst_n) wptr_gray_sync_q[gi] <= '0;
                else if (gi == 0) wptr_gray_sync_q[gi] <= wptr_gray_q;
                else              wptr_gray_sync_q[gi] <= wptr_gray_sync_q[gi-1];
            end
        end
    endgenerate

    always_ff @(posedge wclk) begin
        if (push_en && !push_full)
            mem_q[wptr_bin_q[ABITS-1:0]] <= push_data;
    end

    assign pop_data = mem_q[rptr_bin_q[ABITS-1:0]];

endmodule : async_gray_fifo

`default_nettype wire
// End of hipi_mem_cdc_bridge.sv
