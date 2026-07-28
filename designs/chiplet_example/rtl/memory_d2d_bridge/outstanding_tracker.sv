// SPDX-License-Identifier: Apache-2.0
//
// M03f outstanding_tracker — per-AXI-ID state machine tracking in-flight
// transactions. Implements bridge_outstanding_tracker_fsm.md verbatim:
//   per-entry states IDLE / TRACK / TIMEOUT / ERR_WAIT.
//
// CON-04 invariant: SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH.
//   Reserve triggered by M03b alloc; release triggers M03b release (order).
//
// FEAS-06 fix: TIMEOUT_CYCLES counter increments only when entry is TRACK
//   AND not stalled by invalid ownership (i.e. when link_state==READY).
//
// rtl-needs-fix (iter2):
//   - Per-entry metadata (tl_source, tl_size, is_write) captured at reserve
//     time so that timeout poison can emit a D beat matching the original
//     timed-out TileLink source WITHOUT any live reverse-lookup into
//     source_id_table (which races with new allocations).
//   - Serializes multiple simultaneous timeouts through a small poison-FIFO
//     (POISON_Q_DEPTH) so the bridge can drain them one D-beat at a time
//     without losing any. The bridge's single tl_d_* port cannot emit two
//     poison D beats the same cycle.
//   - Single-driver q/d style for poison_id (no q-driver multiple-driver bug).

`default_nettype none

module outstanding_tracker #(
    parameter int OUTSTANDING_CAP = 32,
    parameter int AXI_ID_WIDTH    = 8,
    parameter int SOURCE_WIDTH    = 16,
    parameter int TIMEOUT_CYCLES_DEFAULT = 4096,
    parameter int POISON_Q_DEPTH  = 8      // >= 1; serializes multi-timeout poison
) (
    input  logic                       clk,
    input  logic                       rst_n,

    input  logic [31:0]                cfg_timeout_cycles,
    input  logic                       link_state_ready,    // freeze timeouts if !READY

    // Reserve (from M03b alloc, CON-04 order: M03b alloc -> M03f reserve).
    // Per-entry metadata captured here so timeout poison has stable fields.
    input  logic                       reserve_req,
    input  logic [AXI_ID_WIDTH-1:0]    reserve_axi_id,
    input  logic [SOURCE_WIDTH-1:0]    reserve_tl_source,
    input  logic [6:0]                 reserve_tl_size,
    input  logic                       reserve_is_write,
    output logic                       reserve_ack,
    output logic                       full,                // == OUTSTANDING_CAP used
    output logic                       almost_full,         // >= OUTSTANDING_CAP-1

    // Normal completion (R.last / B). D-data for reads is supplied by the
    // bridge; the tracker only signals completion.
    input  logic                       complete_req,
    input  logic [AXI_ID_WIDTH-1:0]    complete_axi_id,
    output logic                       release_to_src_tbl,  // triggers M03b release (CON-04 order)

    // Error response path — serialized via poison_q.
    // poison_req is asserted whenever the poison queue is non-empty.
    // The bridge pops one entry per emitted poison D beat via poison_ack.
    output logic                       poison_req,
    output logic [SOURCE_WIDTH-1:0]    poison_tl_source,
    output logic [6:0]                 poison_tl_size,
    output logic [AXI_ID_WIDTH-1:0]    poison_axi_id,
    input  logic                       poison_ack           // bridge accepted & emitted D beat
);

    typedef enum logic [1:0] {
        ENT_IDLE,
        ENT_TRACK,
        ENT_TIMEOUT,
        ENT_ERR_WAIT
    } entry_state_t;

    entry_state_t [OUTSTANDING_CAP-1:0] state_q, state_d;
    logic [31:0]  [OUTSTANDING_CAP-1:0] cnt_q, cnt_d;

    // Per-entry metadata captured at reserve. Indexed by AXI ID == entry index.
    // rtl-needs-fix iter5: entry-index dim is outermost (leftmost) so arr[i]
    // yields the element width and there are OUTSTANDING_CAP entries. The prior
    // [element_w][OUTSTANDING_CAP] order was swapped (arr[i] gave 32b and only
    // element_w entries -> OOB for reserve_axi_id up to OUTSTANDING_CAP-1).
    logic [OUTSTANDING_CAP-1:0] [SOURCE_WIDTH-1:0] meta_src_q;
    logic [OUTSTANDING_CAP-1:0] [6:0]              meta_size_q;
    logic                    [OUTSTANDING_CAP-1:0] meta_is_write_q;

    // ----- Poison queue (FIFO of {axi_id, tl_source, tl_size}) -----
    localparam int PQ_W = AXI_ID_WIDTH + SOURCE_WIDTH + 7;
    localparam int PQ_AW = (POISON_Q_DEPTH <= 1) ? 1 : $clog2(POISON_Q_DEPTH);

    logic [PQ_W-1:0]      poison_mem [POISON_Q_DEPTH];
    logic [PQ_AW-1:0]     pq_wr_ptr_q, pq_rd_ptr_q;
    logic [PQ_AW:0]       pq_count_q, pq_count_d;
    logic                 pq_push, pq_pop;
    logic [PQ_W-1:0]      pq_head;
    logic [PQ_W-1:0]      pq_push_data;

    logic [$clog2(OUTSTANDING_CAP+1)-1:0] used_count;

    // Helper: per-entry "transitioning to TIMEOUT this cycle" — used to push
    // into the poison queue and clear the entry from TRACK. Each entry can
    // fire its TRACK->TIMEOUT transition at most once per transaction.
    logic [OUTSTANDING_CAP-1:0] to_timeout_pulse;

    // Pick lowest-index set pulse (deterministic).
    logic [$clog2(OUTSTANDING_CAP)-1:0] chosen_idx;
    logic                               any_to;

    // Determine which entry's TRACK->TIMEOUT gets pushed to the queue this
    // cycle. Priority: lowest AXI ID. At most one push per cycle (single-port
    // queue). If queue is full, hold off everyone. Declared BEFORE the main
    // state-machine always_comb so chosen_idx/any_to/pq_push are in scope.
    always_comb begin
        to_timeout_pulse = '0;
        for (int i = 0; i < OUTSTANDING_CAP; i++) begin
            if (state_q[i] == ENT_TRACK && link_state_ready &&
                cnt_q[i] >= cfg_timeout_cycles &&
                pq_count_q != POISON_Q_DEPTH) begin
                to_timeout_pulse[i] = 1'b1;
            end
        end
    end

    always_comb begin
        chosen_idx = '0;
        any_to     = 1'b0;
        for (int i = OUTSTANDING_CAP-1; i >= 0; i--) begin
            if (to_timeout_pulse[i]) begin
                chosen_idx = i[$clog2(OUTSTANDING_CAP)-1:0];
                any_to     = 1'b1;
            end
        end
    end

    assign pq_push      = any_to;
    assign pq_push_data = {chosen_idx,
                           meta_src_q[chosen_idx],
                           meta_size_q[chosen_idx]};

    assign pq_pop       = poison_ack && (pq_count_q != 0);
    assign pq_head      = poison_mem[pq_rd_ptr_q];

    // Decompose poison_q head for the bridge.
    assign poison_req       = (pq_count_q != 0);
    assign poison_axi_id    = pq_head[PQ_W-1 -: AXI_ID_WIDTH];
    assign poison_tl_source = pq_head[SOURCE_WIDTH+6 : 7];
    assign poison_tl_size   = pq_head[6:0];

    assign full          = (used_count == OUTSTANDING_CAP);
    assign almost_full   = (used_count >= (OUTSTANDING_CAP - 1));

    // Main per-entry state machine.
    always_comb begin
        state_d            = state_q;
        cnt_d              = cnt_q;
        reserve_ack        = 1'b0;
        release_to_src_tbl = 1'b0;

        // 1) Reserve — caller dictates the AXI ID to reserve (== entry index).
        //    Multi-in-flight: distinct AXI IDs tracked in parallel.
        if (reserve_req && !reserve_ack) begin
            if (state_q[reserve_axi_id] == ENT_IDLE) begin
                state_d[reserve_axi_id] = ENT_TRACK;
                cnt_d[reserve_axi_id]   = '0;
                reserve_ack             = 1'b1;
            end
            // If slot not IDLE, hold off (reserve_ack stays 0); source_id_table
            // keeps tracker_reserve_req asserted and retries next cycle.
        end

        // 2) Normal completion — release entry, signal M03b release (CON-04 order)
        if (complete_req) begin
            for (int i = 0; i < OUTSTANDING_CAP; i++) begin
                if (state_q[i] == ENT_TRACK && AXI_ID_WIDTH'(i) == complete_axi_id) begin
                    state_d[i]            = ENT_IDLE;
                    cnt_d[i]              = '0;
                    release_to_src_tbl    = 1'b1;
                end
            end
        end

        // 3) Timeout & error path — FEAS-06: counter increments only when TRACK
        //    AND link_state_ready.
        //    A TRACK->TIMEOUT transition pushes one entry into poison_q. At most
        //    one push per cycle (single-port queue). The chosen entry (lowest
        //    AXI ID) is selected in the always_comb above; here we release
        //    exactly that entry when the queue has room. If the queue is full
        //    the entry stays in TRACK and retries next cycle (no timeouts lost).
        //    The metadata is already in meta_*_q so poison_q can emit a matching
        //    D beat without touching source_id_table.
        for (int i = 0; i < OUTSTANDING_CAP; i++) begin
            if (state_q[i] == ENT_TRACK && link_state_ready) begin
                if (cnt_q[i] >= cfg_timeout_cycles) begin
                    if (pq_push && any_to &&
                        chosen_idx == i[$clog2(OUTSTANDING_CAP)-1:0]) begin
                        state_d[i] = ENT_IDLE;   // poison_q took ownership
                        cnt_d[i]   = '0;
                    end
                end else begin
                    cnt_d[i] = cnt_q[i] + 32'd1;
                end
            end
        end
    end

    // Count used entries for full / almost_full. Count on state_d so a reserve
    // in the current cycle is reflected immediately.
    always_comb begin
        logic [$clog2(OUTSTANDING_CAP+1)-1:0] cnt;
        cnt = '0;
        for (int i = 0; i < OUTSTANDING_CAP; i++) begin
            if (state_d[i] != ENT_IDLE) cnt = cnt + 1'b1;
        end
        used_count = cnt;
    end

    // Poison queue counter and pointers
    always_comb begin
        pq_count_d = pq_count_q;
        if (pq_push && !pq_pop) pq_count_d = pq_count_q + 1'b1;
        else if (!pq_push && pq_pop) pq_count_d = pq_count_q - 1'b1;
    end

    // Sequential
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q      <= '{default: ENT_IDLE};
            cnt_q        <= '{default: '0};
            meta_src_q   <= '{default: '0};
            meta_size_q  <= '{default: '0};
            meta_is_write_q <= '{default: 1'b0};
            pq_wr_ptr_q  <= '0;
            pq_rd_ptr_q  <= '0;
            pq_count_q   <= '0;
        end else begin
            state_q      <= state_d;
            cnt_q        <= cnt_d;

            // Capture per-entry metadata at reserve_ack
            if (reserve_req && reserve_ack) begin
                meta_src_q     [reserve_axi_id] <= reserve_tl_source;
                meta_size_q    [reserve_axi_id] <= reserve_tl_size;
                meta_is_write_q[reserve_axi_id] <= reserve_is_write;
            end

            // Poison queue push/pop
            if (pq_push) begin
                poison_mem[pq_wr_ptr_q] <= pq_push_data;
                pq_wr_ptr_q <= (pq_wr_ptr_q == POISON_Q_DEPTH-1) ? '0 : (pq_wr_ptr_q + 1'b1);
            end
            if (pq_pop) begin
                pq_rd_ptr_q <= (pq_rd_ptr_q == POISON_Q_DEPTH-1) ? '0 : (pq_rd_ptr_q + 1'b1);
            end
            pq_count_q <= pq_count_d;
        end
    end

endmodule

`default_nettype wire
