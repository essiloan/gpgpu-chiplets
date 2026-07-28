// SPDX-License-Identifier: Apache-2.0
//
// M03b source_id_table — TileLink 16b source <-> AXI 8b ID remap (C-04 fix).
// 32-entry CAM with two-stage pipeline (F2a hash + slice / F2b linear probe)
// per mas.md §5.5 FEAS-02 fix and source_id_table_alloc_fsm.md.
//
// Invariant (CON-04): SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH.
//   M03b ALLOC must precede M03f reserve; M03b RELEASE must follow M03f release.

`default_nettype none

module source_id_table #(
    parameter int SOURCE_WIDTH       = 16,
    parameter int AXI_ID_WIDTH       = 8,
    parameter int SRC_ID_TABLE_DEPTH = 32
) (
    input  logic                      clk,
    input  logic                      rst_n,

    // ----- Alloc interface (from bridge M03a controller) -----
    input  logic                      alloc_req,
    input  logic [SOURCE_WIDTH-1:0]   alloc_source,
    output logic                      alloc_ack,        // 1-cycle pulse on commit
    output logic                      alloc_full,       // sticky-full -> tl_a_ready=0
    output logic [AXI_ID_WIDTH-1:0]   alloc_axi_id,
    // outstanding_tracker reserve handshake (CON-04: alloc -> reserve)
    output logic                      tracker_reserve_req,
    input  logic                      tracker_reserve_ack,

    // ----- Release interface (M03f -> M03b order) -----
    input  logic                      release_req,
    input  logic [AXI_ID_WIDTH-1:0]   release_axi_id,

    // ----- Reverse lookup on R/B return -----
    input  logic                      rev_lookup_req,
    input  logic [AXI_ID_WIDTH-1:0]   rev_lookup_axi_id,
    output logic                      rev_lookup_hit,
    output logic [SOURCE_WIDTH-1:0]   rev_lookup_source
);

    typedef struct packed {
        logic                        occupied;
        logic [SOURCE_WIDTH-1:0]     source;
        logic [AXI_ID_WIDTH-1:0]     axi_id;
    } entry_t;

    entry_t [SRC_ID_TABLE_DEPTH-1:0] table_q, table_d;

    // free_idx_q was a linear last_commit+1 pointer that was never checked for
    // occupancy and did not track releases — rtl-needs-fix iter6 removed it and
    // replaced the fake "full scan" with a real combinational full-table
    // first-free-slot search (found_fullscan / free_idx_fullscan) below.
    logic [SOURCE_WIDTH-1:0]               src_latched_q;

    typedef enum logic [1:0] {
        ST_IDLE,
        ST_F2A_HASH,
        ST_F2B_MATCH,
        ST_FULL
    } state_t;

    state_t state_q, state_d;

    // ----- Hash function (FEAS-02 fix) -----
    function automatic logic [$clog2(SRC_ID_TABLE_DEPTH)-1:0]
        hash_to_slice(input logic [7:0] key);
        hash_to_slice = key[7:3];   // top 5 bits as slice center (DEPTH=32)
    endfunction

    logic [$clog2(SRC_ID_TABLE_DEPTH)-1:0] slice_center;
    logic                                  slice_full;
    logic                                  found_in_slice;
    logic [$clog2(SRC_ID_TABLE_DEPTH)-1:0] free_idx_in_slice;
    logic                                  retry_full_q, retry_full_d;

    // ----- Slice occupancy for current src_latched_q -----
    always_comb begin
        slice_center = hash_to_slice(src_latched_q[15:8]);
        slice_full   = 1'b1;
        for (int i = 0; i < 16; i++) begin
            automatic int idx = (int'(slice_center) + i - 8 + SRC_ID_TABLE_DEPTH) % SRC_ID_TABLE_DEPTH;
            slice_full = slice_full & table_q[idx].occupied;
        end
    end

    // ----- First-free-slot search inside the 16-entry slice -----
    always_comb begin
        found_in_slice    = 1'b0;
        free_idx_in_slice = '0;
        for (int i = 0; i < 16; i++) begin
            automatic int idx = (int'(slice_center) + i - 8 + SRC_ID_TABLE_DEPTH) % SRC_ID_TABLE_DEPTH;
            if (!table_q[idx].occupied && !found_in_slice) begin
                found_in_slice    = 1'b1;
                free_idx_in_slice = idx[$clog2(SRC_ID_TABLE_DEPTH)-1:0];
            end
        end
    end

    // ----- Full-table first-free-slot search (slow-path retry, FEAS-02 fix) -----
    // Reachable only when the 16-entry hash slice is saturated but the table
    // still has free slots elsewhere. Mirrors the slice-search pattern but
    // scans all SRC_ID_TABLE_DEPTH entries. rtl-needs-fix iter6: this REPLACES
    // the previous fake scan that committed into free_idx_q without checking
    // occupancy (silent source-ID overwrite + false alloc_ack when full).
    logic                                  found_fullscan;
    logic [$clog2(SRC_ID_TABLE_DEPTH)-1:0] free_idx_fullscan;
    always_comb begin
        found_fullscan    = 1'b0;
        free_idx_fullscan = '0;
        for (int i = 0; i < SRC_ID_TABLE_DEPTH; i++) begin
            if (!table_q[i].occupied && !found_fullscan) begin
                found_fullscan    = 1'b1;
                free_idx_fullscan = i[$clog2(SRC_ID_TABLE_DEPTH)-1:0];
            end
        end
    end

    // ----- F2a/F2b FSM (FEAS-02 fix; iter6 real full-scan retry) -----
    always_comb begin
        table_d             = table_q;
        alloc_ack           = 1'b0;
        alloc_axi_id        = '0;
        tracker_reserve_req = 1'b0;
        state_d             = state_q;
        retry_full_d        = retry_full_q;

        case (state_q)
            ST_IDLE: begin
                if (alloc_req) begin
                    state_d = ST_F2A_HASH;
                end
            end

            ST_F2A_HASH: begin
                if (slice_full && !retry_full_q) begin
                    retry_full_d = 1'b1;   // fallback to full scan
                end
                state_d = ST_F2B_MATCH;
            end

            ST_F2B_MATCH: begin
                // Commit ONLY if a free slot was actually found. The chosen
                // slot comes from the slice search when that succeeded; if the
                // slice was saturated (retry_full_q), from the real full-table
                // scan. If neither found a free slot the table is genuinely
                // full -> backpressure via ST_FULL (alloc_full), no commit,
                // no alloc_ack pulse. (rtl-needs-fix iter6)
                if (found_in_slice || (retry_full_q && found_fullscan)) begin
                    logic [$clog2(SRC_ID_TABLE_DEPTH)-1:0] chosen;
                    chosen = '0;
                    if (found_in_slice) begin
                        chosen = free_idx_in_slice;
                    end else begin
                        chosen = free_idx_fullscan;
                    end
                    tracker_reserve_req = 1'b1;
                    if (tracker_reserve_ack) begin
                        table_d[chosen].occupied = 1'b1;
                        table_d[chosen].source   = src_latched_q;
                        table_d[chosen].axi_id   = AXI_ID_WIDTH'(chosen);
                        alloc_ack                = 1'b1;
                        alloc_axi_id             = AXI_ID_WIDTH'(chosen);
                        retry_full_d             = 1'b0;
                        state_d                  = ST_IDLE;
                    end
                end else begin
                    // No free slot in slice AND (no retry pending OR full scan
                    // also failed) -> table genuinely full: backpressure.
                    state_d = ST_FULL;
                end
            end

            ST_FULL: begin
                // Exit backpressure as soon as ANY slot is free again (slice
                // search will then re-resolve in F2B_MATCH). found_fullscan
                // observes table_q combinationally, so this is single-cycle.
                if (found_fullscan) state_d = ST_F2B_MATCH;
            end

            default: state_d = ST_IDLE;
        endcase

        // Release path (M03f -> M03b release, after D channel completion)
        if (release_req) begin
            for (int i = 0; i < SRC_ID_TABLE_DEPTH; i++) begin
                if (table_d[i].occupied && (table_d[i].axi_id == release_axi_id)) begin
                    table_d[i].occupied = 1'b0;
                end
            end
        end
    end

    assign alloc_full = (state_q == ST_FULL);

    // ----- Reverse lookup (R/B return) -----
    always_comb begin
        rev_lookup_hit    = 1'b0;
        rev_lookup_source = '0;
        for (int i = 0; i < SRC_ID_TABLE_DEPTH; i++) begin
            if (table_q[i].occupied && (table_q[i].axi_id == rev_lookup_axi_id)) begin
                rev_lookup_hit    = 1'b1;
                rev_lookup_source = table_q[i].source;
            end
        end
    end

    // ----- Sequential -----
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            table_q       <= '{default: '0};
            state_q       <= ST_IDLE;
            retry_full_q  <= 1'b0;
        end else begin
            table_q       <= table_d;
            state_q       <= state_d;
            retry_full_q  <= retry_full_d;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            src_latched_q <= '0;
        end else if (state_q == ST_IDLE && alloc_req) begin
            src_latched_q <= alloc_source;
        end
    end

endmodule

`default_nettype wire
