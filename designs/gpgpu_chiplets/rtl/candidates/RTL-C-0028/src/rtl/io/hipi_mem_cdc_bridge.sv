// =============================================================================
// Module:      hipi_mem_cdc_bridge
// Design:      gpgpu_chiplets
// Module ID:   M12
// Contract:    architecture/contracts/modules/io/m12_hipi_mem_cdc_bridge_contract.json
// Req Trace:   SYS-064 SYS-071  RTLDEF-M12-001 RTLDEF-M12-005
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
// RTLDEF-M12-001 (RTL_FIX): the 5 channel FIFOs are the NAMED CBB
//   `cbb_async_fifo_gray` from the project CBB library
//   (designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv) — the private inline
//   async_gray_fifo (second reset/pointer/constraint set) is REMOVED. CBB is
//   instantiate-only (authoritative single CDC constraint/formal owner).
//   CBB ports: clk_w_i/rst_w_ni/w_valid_i/w_ready_o/w_data_i /
//              clk_r_i/rst_r_ni/r_valid_o/r_ready_i/r_data_o (params W/Depth/Sync).
//
// RTLDEF-M12-005 (RTL_FIX): drain must (a) BLOCK new ingress (AW/W/AR) and
//   (b) require ALL channels + downstream outstanding drained before
//   drain_complete. During drain (drain_request_i || dr_state!=IDLE):
//     - s_axi_{aw,w,ar}_ready forced 0 and no push into AW/W/AR FIFOs;
//     - drain_complete = aw/w/ar FIFO empty (mem-side r_valid_o=!empty, CDC-2ff
//       synced back to clk_hipi) && b/r FIFO empty (read side is clk_hipi) &&
//       wr_outstanding_q==0 (accepted-AW vs returned-B scoreboard, both clk_hipi
//       — captures writes still in flight downstream in M10). Watchdog
//       drain_count[5:0] >= 6'd32 bounds the wait -> DR_FAULT + first-fault.
//   fifo_overflow_count[7:0] >= 8'd128.
//
// CDC rules (contract):
//   - 2-FF synchronizer for Gray-code pointers (SYNC_STAGES=2) — inside the CBB.
//   - Multi-bit data path NEVER uses per-bit synchronizer.
//   - Level empty flags crossed mem->hipi via cbb_sync_2ff (1-bit, safe).
//   - Registered Gray pointer, per-bit single-transition guarantee.
//   - Epoch flush on reset.
//
// Clock/Reset: clk_hipi+rst_hipi_n / clk_mem+rst_mem_n (async assert)
// Synthesis:   Genus-synthesizable
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

// ---------------------------------------------------------------------------
// hipi_mem_cdc_bridge: top module
// cbb_async_fifo_gray + cbb_sync_2ff provided by the CBB library:
//   designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv  (instantiate-only)
// ---------------------------------------------------------------------------
module hipi_mem_cdc_bridge (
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
    // Per-channel CBB FIFO handshake wires
    //   *_w_ready = CBB write-side ready (= !full), independent of drain block.
    //   *_r_valid = CBB read-side  valid (= !empty).
    // =========================================================================
    logic          aw_w_ready, aw_r_valid;
    logic [125:0]  aw_r_data;
    logic          w_w_ready,  w_r_valid;
    logic [1177:0] w_r_data;
    logic          b_w_ready,  b_r_valid;
    logic [34:0]   b_r_data;
    logic          ar_w_ready, ar_r_valid;
    logic [125:0]  ar_r_data;
    logic          r_w_ready,  r_r_valid;
    logic [1059:0] r_r_data;

    // =========================================================================
    // Drain / ingress-block control (RTLDEF-M12-005)
    // ingress_block asserts the moment a drain is requested and stays asserted
    // until the drain FSM returns to IDLE (covers DR_DRAIN and DR_FAULT). While
    // asserted, NO new AW/W/AR is admitted (ready=0, no FIFO push) so the
    // request path can only drain. Response channels (B/R) are NEVER blocked.
    // =========================================================================
    logic ingress_block;

    // =========================================================================
    // AXI4 hipi-side interface wiring (slave; clk_hipi)
    //   AW/W/AR push into CBB write side, gated by ingress_block.
    //   B/R pop from CBB read side (never blocked).
    // =========================================================================
    logic aw_push_vld, w_push_vld, ar_push_vld;
    assign aw_push_vld    = s_axi_aw_valid && !ingress_block;
    assign s_axi_aw_ready = aw_w_ready     && !ingress_block;
    assign w_push_vld     = s_axi_w_valid  && !ingress_block;
    assign s_axi_w_ready  = w_w_ready      && !ingress_block;
    assign ar_push_vld    = s_axi_ar_valid && !ingress_block;
    assign s_axi_ar_ready = ar_w_ready     && !ingress_block;

    assign s_axi_b       = b_r_data;
    assign s_axi_b_valid = b_r_valid;
    assign s_axi_r       = r_r_data;
    assign s_axi_r_valid = r_r_valid;

    // =========================================================================
    // AXI4 mem-side interface wiring (master; clk_mem)
    // =========================================================================
    assign m_axi_aw       = aw_r_data;
    assign m_axi_aw_valid = aw_r_valid;
    assign m_axi_w        = w_r_data;
    assign m_axi_w_valid  = w_r_valid;
    assign m_axi_b_ready  = b_w_ready;
    assign m_axi_ar       = ar_r_data;
    assign m_axi_ar_valid = ar_r_valid;
    assign m_axi_r_ready  = r_w_ready;

    // =========================================================================
    // FIFO instantiations — 5x cbb_async_fifo_gray (RTLDEF-M12-001, CDC-03)
    // Named CBB from the project library; instantiate-only.
    // =========================================================================
    // AW: 126-bit x 16-deep, hipi->mem
    cbb_async_fifo_gray #(.Width(126), .Depth(16), .SyncStages(2)) u_fifo_aw (
        .clk_w_i(clk_hipi), .rst_w_ni(rst_hipi_n),
        .w_valid_i(aw_push_vld), .w_ready_o(aw_w_ready), .w_data_i(s_axi_aw),
        .clk_r_i(clk_mem),  .rst_r_ni(rst_mem_n),
        .r_valid_o(aw_r_valid), .r_ready_i(m_axi_aw_ready), .r_data_o(aw_r_data)
    );
    // W: 1178-bit x 128-deep, hipi->mem
    cbb_async_fifo_gray #(.Width(1178), .Depth(128), .SyncStages(2)) u_fifo_w (
        .clk_w_i(clk_hipi), .rst_w_ni(rst_hipi_n),
        .w_valid_i(w_push_vld), .w_ready_o(w_w_ready), .w_data_i(s_axi_w),
        .clk_r_i(clk_mem),  .rst_r_ni(rst_mem_n),
        .r_valid_o(w_r_valid), .r_ready_i(m_axi_w_ready), .r_data_o(w_r_data)
    );
    // B: 35-bit x 16-deep, mem->hipi
    cbb_async_fifo_gray #(.Width(35), .Depth(16), .SyncStages(2)) u_fifo_b (
        .clk_w_i(clk_mem),  .rst_w_ni(rst_mem_n),
        .w_valid_i(m_axi_b_valid), .w_ready_o(b_w_ready), .w_data_i(m_axi_b),
        .clk_r_i(clk_hipi), .rst_r_ni(rst_hipi_n),
        .r_valid_o(b_r_valid), .r_ready_i(s_axi_b_ready), .r_data_o(b_r_data)
    );
    // AR: 126-bit x 16-deep, hipi->mem
    cbb_async_fifo_gray #(.Width(126), .Depth(16), .SyncStages(2)) u_fifo_ar (
        .clk_w_i(clk_hipi), .rst_w_ni(rst_hipi_n),
        .w_valid_i(ar_push_vld), .w_ready_o(ar_w_ready), .w_data_i(s_axi_ar),
        .clk_r_i(clk_mem),  .rst_r_ni(rst_mem_n),
        .r_valid_o(ar_r_valid), .r_ready_i(m_axi_ar_ready), .r_data_o(ar_r_data)
    );
    // R: 1060-bit x 128-deep, mem->hipi
    cbb_async_fifo_gray #(.Width(1060), .Depth(128), .SyncStages(2)) u_fifo_r (
        .clk_w_i(clk_mem),  .rst_w_ni(rst_mem_n),
        .w_valid_i(m_axi_r_valid), .w_ready_o(r_w_ready), .w_data_i(m_axi_r),
        .clk_r_i(clk_hipi), .rst_r_ni(rst_hipi_n),
        .r_valid_o(r_r_valid), .r_ready_i(s_axi_r_ready), .r_data_o(r_r_data)
    );

    // =========================================================================
    // Overflow detection (push attempted while CBB write side not ready).
    // Semantically equivalent to the pre-existing per-channel overflow pulse;
    // uses the raw CBB w_ready (not the drain-gated ready) so a blocked ingress
    // is NOT miscounted as an overflow.
    // =========================================================================
    logic fifo_overflow_pulse;
    assign fifo_overflow_pulse =
        (aw_push_vld    && !aw_w_ready) ||
        (w_push_vld     && !w_w_ready)  ||
        (m_axi_b_valid  && !b_w_ready)  ||
        (ar_push_vld    && !ar_w_ready) ||
        (m_axi_r_valid  && !r_w_ready);

    // =========================================================================
    // CDC: request-FIFO empty flags (read side is clk_mem) synchronized back
    // into clk_hipi for the drain-complete decision. r_valid_o=!empty; we sync
    // the 1-bit empty level (safe single-bit 2FF, NOT a multi-bit bus).
    // B/R FIFO read sides are already clk_hipi -> use r_valid directly.
    // =========================================================================
    logic aw_empty_mem, w_empty_mem, ar_empty_mem;
    assign aw_empty_mem = !aw_r_valid;
    assign w_empty_mem  = !w_r_valid;
    assign ar_empty_mem = !ar_r_valid;

    logic aw_empty_sync, w_empty_sync, ar_empty_sync;
    cbb_sync_2ff #(.Width(1), .Stages(2), .ResetValue(1'b1)) u_sync_aw_empty (
        .clk_dst_i(clk_hipi), .rst_dst_ni(rst_hipi_n),
        .d_async_i(aw_empty_mem), .q_sync_o(aw_empty_sync)
    );
    cbb_sync_2ff #(.Width(1), .Stages(2), .ResetValue(1'b1)) u_sync_w_empty (
        .clk_dst_i(clk_hipi), .rst_dst_ni(rst_hipi_n),
        .d_async_i(w_empty_mem), .q_sync_o(w_empty_sync)
    );
    cbb_sync_2ff #(.Width(1), .Stages(2), .ResetValue(1'b1)) u_sync_ar_empty (
        .clk_dst_i(clk_hipi), .rst_dst_ni(rst_hipi_n),
        .d_async_i(ar_empty_mem), .q_sync_o(ar_empty_sync)
    );

    // =========================================================================
    // Write-outstanding scoreboard (clk_hipi) — RTLDEF-M12-005 "downstream
    // outstanding" for the WRITE path. Counts accepted AW (slave handshake)
    // minus returned B (delivered to M11). Captures writes still in flight in
    // M10 after the AW FIFO has emptied. Saturating (fail-safe: a stuck count
    // never falsely reads 0 -> drain never falsely completes; watchdog bounds).
    // =========================================================================
    localparam int unsigned WR_OUTS_W = 9;   // 0..511 >> 16(AW depth)+in-flight
    logic [WR_OUTS_W-1:0] wr_outstanding_q;
    logic aw_accept, b_deliver;
    assign aw_accept = s_axi_aw_valid && s_axi_aw_ready;   // gated by ingress_block
    assign b_deliver = b_r_valid     && s_axi_b_ready;

    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n) begin
            wr_outstanding_q <= '0;
        end else begin
            unique case ({aw_accept, b_deliver})
                2'b10: wr_outstanding_q <= (wr_outstanding_q == {WR_OUTS_W{1'b1}}) ?
                                            wr_outstanding_q : wr_outstanding_q + 1'b1;
                2'b01: wr_outstanding_q <= (wr_outstanding_q == '0) ?
                                            '0 : wr_outstanding_q - 1'b1;
                default: wr_outstanding_q <= wr_outstanding_q;
            endcase
        end
    end

    // =========================================================================
    // Counters (clk_hipi domain)
    // =========================================================================
    logic [5:0] drain_count_q;
    logic [7:0] fifo_overflow_count_q;

    logic drain_threshold_hit;
    logic fifo_overflow_threshold;
    assign drain_threshold_hit     = (drain_count_q         >= 6'd32);
    assign fifo_overflow_threshold = (fifo_overflow_count_q >= 8'd128);

    // =========================================================================
    // Drain FSM (clk_hipi domain)
    // =========================================================================
    typedef enum logic [1:0] {
        DR_IDLE  = 2'b00,
        DR_DRAIN = 2'b01,
        DR_FAULT = 2'b10
    } drain_state_t;

    drain_state_t dr_state_q, dr_state_d;

    // drain_complete: ALL channels empty (request FIFOs synced from clk_mem,
    // response FIFOs read-side native clk_hipi) AND no write outstanding
    // downstream. (RTLDEF-M12-005: was previously only the request FIFOs.)
    logic drain_complete;
    assign drain_complete = aw_empty_sync && w_empty_sync && ar_empty_sync &&
                            !b_r_valid    && !r_r_valid   &&
                            (wr_outstanding_q == '0);

    // Ingress block: from the request pulse and while not IDLE (DRAIN+FAULT).
    assign ingress_block = drain_request_i || (dr_state_q != DR_IDLE);

    always_comb begin : proc_drain_next
        dr_state_d = dr_state_q;
        case (dr_state_q)
            DR_IDLE:  if (drain_request_i)     dr_state_d = DR_DRAIN;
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
            ff_payload_q[119:112]   <= 8'h35;           // EPOCH_HANDOFF_STALE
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

endmodule : hipi_mem_cdc_bridge

`default_nettype wire
// End of hipi_mem_cdc_bridge.sv
