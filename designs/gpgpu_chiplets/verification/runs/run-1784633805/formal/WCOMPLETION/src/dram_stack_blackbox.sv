// =============================================================================
// dram_stack_blackbox.sv
// M15 — DRAM Stack Behavioral Blackbox (MEM1G_4H sparse storage model)
// Design: gpgpu_chiplets
// Contract: architecture/contracts/modules/memory/m15_dram_stack_blackbox.json
// Flow: ARCH-gpgpu_chiplets-1784103017
// SystemVerilog 2012
//
// BEHAVIORAL MODEL — not a product DRAM implementation.
// NOT HBM/Wide-I/O/DFI compliant; NOT silicon timing evidence;
// NOT physical TSV/package evidence; NOT manufacturing test/yield evidence.
//
// Implements DRAM_MODEL_V0_COMPAT profile:
//   read_row_hit=24, read_row_miss=48, write_commit=20,
//   direction_turnaround=4, refresh_block=32 cycles
// Sparse associative storage — no 1 GiB array allocation.
// =============================================================================

`default_nettype none

module dram_stack_blackbox #(
    parameter int unsigned DATA_DIE_COUNT     = 4,
    parameter int unsigned BANK_GROUPS_PER_DIE= 2,
    parameter int unsigned BANKS_PER_GROUP    = 8,
    parameter int unsigned TOTAL_BANKS        = 64,
    parameter int unsigned ROWS_PER_BANK      = 1024,
    parameter int unsigned COLUMNS_PER_ROW    = 1024,
    parameter int unsigned USER_PAYLOAD_BITS  = 1024,
    parameter int unsigned BYTE_MASK_BITS     = 128,
    parameter int unsigned ECC_CHECK_BITS     = 72,
    // DRAM_MODEL_V0_COMPAT latency parameters
    parameter int unsigned READ_ROW_HIT_LAT   = 24,
    parameter int unsigned READ_ROW_MISS_LAT  = 48,
    parameter int unsigned WRITE_COMMIT_LAT   = 20,
    parameter int unsigned DIR_TURNAROUND_LAT = 4,
    parameter int unsigned REFRESH_BLOCK_CYC  = 32,
    parameter int unsigned REFRESH_DEADLINE   = 3900,
    // Storage model: sparse array depth (max simultaneous lines addressable)
    parameter int unsigned SPARSE_DEPTH       = 256
) (
    // -------------------------------------------------------------------------
    // Clock / reset
    // -------------------------------------------------------------------------
    input  logic        clk_mem,
    input  logic        rst_mem_n,   // async active-low

    // -------------------------------------------------------------------------
    // TSV command interface from M14 (cmd_valid/cmd_ready handshake)
    // -------------------------------------------------------------------------
    input  logic        cmd_valid,
    output logic        cmd_ready,
    input  logic [3:0]  cmd_op,
    input  logic [1:0]  cmd_layer,
    input  logic        cmd_group,
    input  logic [9:0]  cmd_row,
    input  logic [9:0]  cmd_column,
    input  logic [7:0]  cmd_bank_en,
    input  logic [7:0]  cmd_tag,
    input  logic [3:0]  cmd_epoch,

    // Write data from M14
    input  logic [1023:0] wdata,
    input  logic [127:0]  wmask,
    input  logic [71:0]   wcheck,

    // Read data to M14
    output logic [1023:0] rdata,
    output logic [71:0]   rcheck,
    output logic          rvalid,
    output logic [7:0]    rtag,

    // Status / alert to M14
    output logic          status_valid,
    output logic [7:0]    status,

    // Thermal fault injection outputs
    output logic          temp_warn,
    output logic          temp_crit
);

// =============================================================================
// Local parameters
// =============================================================================

    // Command opcodes (must match M14)
    localparam logic [3:0] OP_NOP       = 4'h0;
    localparam logic [3:0] OP_READ      = 4'h1;
    localparam logic [3:0] OP_WRITE     = 4'h2;
    localparam logic [3:0] OP_REFRESH   = 4'h3;
    localparam logic [3:0] OP_ACTIVATE  = 4'h4;
    localparam logic [3:0] OP_PRECHARGE = 4'h5;
    localparam logic [3:0] OP_SCRUB     = 4'h6;

    // Status encoding in status[7:0]
    localparam logic [7:0] STATUS_RESET    = 8'h00;
    localparam logic [7:0] STATUS_INIT     = 8'h01;
    localparam logic [7:0] STATUS_READY    = 8'h02;
    localparam logic [7:0] STATUS_QUIESCED = 8'h03;
    localparam logic [7:0] STATUS_DEGRADED = 8'h04;
    localparam logic [7:0] STATUS_FAILED   = 8'hFF;

    // FSM states
    typedef enum logic [2:0] {
        BS_RESET    = 3'b000,
        BS_INIT     = 3'b001,
        BS_READY    = 3'b010,
        BS_QUIESCED = 3'b011,
        BS_DEGRADED = 3'b100,
        BS_FAILED   = 3'b101
    } bb_state_t;

    // Sparse storage entry
    typedef struct packed {
        logic          valid;         // line initialized
        logic [1:0]    layer;
        logic          group;
        logic [9:0]    row;
        logic [9:0]    col;
        logic [1023:0] data;
        logic [71:0]   check;
        logic          fault_inject;  // bit-flip injection pending
    } sparse_entry_t;

    localparam int unsigned SPARSE_IDX_W = $clog2(SPARSE_DEPTH);

// =============================================================================
// Internal state
// =============================================================================

    // FSM
    bb_state_t bb_state_q, bb_state_d;

    // Init counter
    logic [11:0] init_ctr_q;

    // Sparse storage (behavioral — no real 1 GiB allocation)
    sparse_entry_t store_q [0:SPARSE_DEPTH-1];

    // Latency pipeline for read/write returns
    // Each entry: {valid, op, tag, countdown, layer, group, row, col}
    localparam int unsigned LAT_PIPE_DEPTH = 64;
    logic          lat_valid_q  [0:LAT_PIPE_DEPTH-1];
    logic [3:0]    lat_op_q     [0:LAT_PIPE_DEPTH-1];
    logic [7:0]    lat_tag_q    [0:LAT_PIPE_DEPTH-1];
    logic [7:0]    lat_cnt_q    [0:LAT_PIPE_DEPTH-1];
    logic [1:0]    lat_layer_q  [0:LAT_PIPE_DEPTH-1];
    logic          lat_group_q  [0:LAT_PIPE_DEPTH-1];
    logic [9:0]    lat_row_q    [0:LAT_PIPE_DEPTH-1];
    logic [9:0]    lat_col_q    [0:LAT_PIPE_DEPTH-1];

    // Return data pipeline (filled when latency expires)
    logic [1023:0] ret_data_q;
    logic [71:0]   ret_check_q;
    logic          ret_valid_q;
    logic [7:0]    ret_tag_q;
    logic          ret_uninit_q;  // uninitialized read fault

    // Refresh state per layer
    logic [11:0] refresh_timer_q   [0:3];  // countdown
    logic [3:0] refresh_active_q;
    logic [5:0]  refresh_block_q;           // block cycles remaining

    // Mandatory counters
    // refresh_overdue_count [5:0], threshold=32, >= (contract §counters)
    logic [5:0]  refresh_overdue_count_q;
    // fault_inject_count [7:0], saturating
    logic [7:0]  fault_inject_count_q;

    // Free slot pointer in lat pipe (simple linear search)
    logic [5:0]  lat_free_slot;
    logic        lat_free_valid;
    // RTL-C-0019 (M15 completion scheduler — fix simultaneous-expiration drop):
    // lat_due_q marks an entry whose countdown has expired and is awaiting
    // serialized emission; rr_base_q is the round-robin arbiter's rotating base.
    logic        lat_due_q [0:LAT_PIPE_DEPTH-1];
    logic [$clog2(LAT_PIPE_DEPTH)-1:0] rr_base_q;

    // Per-bank open-row tracking (simplified: 1 open row per layer/group combo)
    logic [9:0]  open_row_q [0:3][0:1];  // [layer][group]
    logic        row_open_q [0:3][0:1];  // whether a row is open

    // Status / thermal injection registers
    logic [7:0]  status_q;
    logic        status_valid_q;
    logic        temp_warn_q;
    logic        temp_crit_q;
    logic [7:0]  thermal_inject_ctr_q;   // counts cycles to auto-clear thermal injection

    integer k_bb;  // loop variable

// =============================================================================
// Free lat-pipe slot finder
// =============================================================================
    always_comb begin : lat_free_enc
        lat_free_slot  = 6'h0;
        lat_free_valid = 1'b0;
        for (int i = LAT_PIPE_DEPTH-1; i >= 0; i--) begin
            if (!lat_valid_q[i]) begin
                lat_free_slot  = $unsigned(i[5:0]);
                lat_free_valid = 1'b1;
            end
        end
    end

// =============================================================================
// Sparse storage lookup (combinational)
// Returns the index of the matching entry, or SPARSE_DEPTH if not found.
// =============================================================================
    function automatic int unsigned sparse_lookup(
        input bb_state_t    st,
        input logic [1:0]   lyr,
        input logic         grp,
        input logic [9:0]   rw,
        input logic [9:0]   cl,
        input sparse_entry_t store [0:SPARSE_DEPTH-1]
    );
        for (int i = 0; i < SPARSE_DEPTH; i++) begin
            if (store[i].valid && store[i].layer == lyr && store[i].group == grp &&
                store[i].row == rw && store[i].col == cl) begin
                return i;
            end
        end
        return SPARSE_DEPTH;  // not found = uninitialized
    endfunction

// =============================================================================
// FSM combinational next-state
// =============================================================================
    always_comb begin : bb_fsm
        bb_state_d = bb_state_q;
        case (bb_state_q)
            BS_RESET:    bb_state_d = BS_INIT;
            BS_INIT: begin
                if (init_ctr_q >= 12'hFFE) bb_state_d = BS_READY;
            end
            BS_READY: begin
                if (temp_crit_q) bb_state_d = BS_FAILED;
                else if (temp_warn_q) bb_state_d = BS_DEGRADED;
                if (refresh_overdue_count_q >= 6'(32)) bb_state_d = BS_FAILED;
            end
            BS_DEGRADED: begin
                if (temp_crit_q) bb_state_d = BS_FAILED;
                else if (!temp_warn_q) bb_state_d = BS_READY;
            end
            BS_QUIESCED: bb_state_d = BS_READY;  // resume on next command
            BS_FAILED:   bb_state_d = BS_FAILED;
            default:     bb_state_d = BS_FAILED;
        endcase
    end

// =============================================================================
// Sequential logic
// =============================================================================
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin : bb_seq
        if (!rst_mem_n) begin
            bb_state_q               <= BS_RESET;
            init_ctr_q               <= '0;
            ret_valid_q              <= 1'b0;
            ret_data_q               <= '0;
            ret_check_q              <= '0;
            ret_tag_q                <= '0;
            ret_uninit_q             <= 1'b0;
            refresh_overdue_count_q  <= 6'h0;
            fault_inject_count_q     <= 8'h0;
            refresh_block_q          <= 6'h0;
            status_q                 <= STATUS_RESET;
            status_valid_q           <= 1'b0;
            temp_warn_q              <= 1'b0;
            temp_crit_q              <= 1'b0;
            thermal_inject_ctr_q     <= 8'h0;
            for (k_bb = 0; k_bb < SPARSE_DEPTH; k_bb++) begin
                store_q[k_bb].valid        <= 1'b0;
                store_q[k_bb].fault_inject <= 1'b0;
            end
            for (k_bb = 0; k_bb < LAT_PIPE_DEPTH; k_bb++) begin
                lat_valid_q[k_bb] <= 1'b0;
                lat_tag_q[k_bb]   <= '0;
                lat_cnt_q[k_bb]   <= '0;
                lat_op_q[k_bb]    <= '0;
                lat_due_q[k_bb]   <= 1'b0;
            end
            rr_base_q <= '0;
            for (k_bb = 0; k_bb < 4; k_bb++) begin
                refresh_timer_q[k_bb]  <= 12'(REFRESH_DEADLINE);
                refresh_active_q[k_bb] <= 1'b0;
                open_row_q[k_bb][0]    <= '0;
                open_row_q[k_bb][1]    <= '0;
                row_open_q[k_bb][0]    <= 1'b0;
                row_open_q[k_bb][1]    <= 1'b0;
            end
        end else begin
            bb_state_q <= bb_state_d;

            // Init counter
            if (bb_state_q == BS_INIT) begin
                if (init_ctr_q < 12'hFFF) init_ctr_q <= init_ctr_q + 12'h1;
            end else begin
                init_ctr_q <= '0;
            end

            // Status output update
            case (bb_state_q)
                BS_RESET:    status_q <= STATUS_RESET;
                BS_INIT:     status_q <= STATUS_INIT;
                BS_READY:    status_q <= STATUS_READY;
                BS_QUIESCED: status_q <= STATUS_QUIESCED;
                BS_DEGRADED: status_q <= STATUS_DEGRADED;
                BS_FAILED:   status_q <= STATUS_FAILED;
                default:     status_q <= STATUS_FAILED;
            endcase
            status_valid_q <= 1'b1;

            // ------------------------------------------------------------------
            // Refresh timers per layer
            // FIX F-WP-DRAM-INIT-DEADLOCK (M15):
            //   Timer decrement, refresh_active assertion, and overdue counter
            //   accumulation are gated so they only run in BS_READY / BS_DEGRADED.
            //   On the cycle that bb_state_d transitions BS_INIT -> BS_READY we
            //   re-arm all timers, clear refresh_active, and clear the overdue
            //   counter to establish a clean baseline before traffic begins.
            // ------------------------------------------------------------------
            if (bb_state_d == BS_READY && bb_state_q == BS_INIT) begin
                // READY entry: reload refresh timers and reset overdue baseline
                for (k_bb = 0; k_bb < 4; k_bb++) begin
                    refresh_timer_q[k_bb]  <= 12'(REFRESH_DEADLINE);
                    refresh_active_q[k_bb] <= 1'b0;
                end
                refresh_overdue_count_q <= 6'h0;
            end else if (bb_state_q == BS_READY || bb_state_q == BS_DEGRADED) begin
                for (k_bb = 0; k_bb < 4; k_bb++) begin
                    if (refresh_timer_q[k_bb] > 12'h0) begin
                        refresh_timer_q[k_bb] <= refresh_timer_q[k_bb] - 12'h1;
                    end else begin
                        refresh_active_q[k_bb] <= 1'b1;
                    end
                end

                // Mandatory counter: refresh_overdue_count [5:0], threshold=32, >=
                if (|refresh_active_q) begin
                    if (refresh_overdue_count_q < 6'h3F) begin
                        refresh_overdue_count_q <= refresh_overdue_count_q + 6'h1;
                    end
                end
            end
            // During BS_INIT / BS_RESET: timers and overdue counter are frozen

            // Refresh block counter (runs unconditionally — purely a backpressure timer)
            if (refresh_block_q > 6'h0) begin
                refresh_block_q <= refresh_block_q - 6'h1;
            end

            // ------------------------------------------------------------------
            // Command acceptance
            // ------------------------------------------------------------------
            if (cmd_valid && cmd_ready && lat_free_valid) begin
                case (cmd_op)
                    OP_READ, OP_SCRUB: begin
                        // Schedule latency-delayed read return
                        begin
                            automatic logic row_hit;
                            row_hit = row_open_q[cmd_layer][cmd_group] &&
                                      (open_row_q[cmd_layer][cmd_group] == cmd_row);
                            lat_valid_q[lat_free_slot] <= 1'b1;
                            lat_op_q[lat_free_slot]    <= cmd_op;
                            lat_tag_q[lat_free_slot]   <= cmd_tag;
                            lat_cnt_q[lat_free_slot]   <= row_hit ?
                                8'(READ_ROW_HIT_LAT) : 8'(READ_ROW_MISS_LAT);
                            lat_layer_q[lat_free_slot] <= cmd_layer;
                            lat_group_q[lat_free_slot] <= cmd_group;
                            lat_row_q[lat_free_slot]   <= cmd_row;
                            lat_col_q[lat_free_slot]   <= cmd_column;
                            // Track row open state
                            row_open_q[cmd_layer][cmd_group]  <= 1'b1;
                            open_row_q[cmd_layer][cmd_group]  <= cmd_row;
                        end
                    end
                    OP_WRITE: begin
                        // Write data into sparse storage
                        begin
                            automatic int unsigned widx;
                            widx = sparse_lookup(bb_state_q, cmd_layer, cmd_group,
                                                 cmd_row, cmd_column, store_q);
                            if (widx == SPARSE_DEPTH) begin
                                // Find free sparse slot (linear search, first free)
                                for (int i = 0; i < SPARSE_DEPTH; i++) begin
                                    if (!store_q[i].valid) begin
                                        widx = i;
                                        break;  // SV 2012 break in for-loop
                                    end
                                end
                            end
                            if (widx < SPARSE_DEPTH) begin
                                store_q[widx].valid  <= 1'b1;
                                store_q[widx].layer  <= cmd_layer;
                                store_q[widx].group  <= cmd_group;
                                store_q[widx].row    <= cmd_row;
                                store_q[widx].col    <= cmd_column;
                                // Apply WSTRB mask: only update bytes with wmask set
                                for (int b = 0; b < 128; b++) begin
                                    if (wmask[b]) begin
                                        store_q[widx].data[8*b +: 8] <= wdata[8*b +: 8];
                                    end
                                end
                                store_q[widx].check <= wcheck;
                            end
                            // Schedule write-commit return
                            lat_valid_q[lat_free_slot] <= 1'b1;
                            lat_op_q[lat_free_slot]    <= OP_WRITE;
                            lat_tag_q[lat_free_slot]   <= cmd_tag;
                            lat_cnt_q[lat_free_slot]   <= 8'(WRITE_COMMIT_LAT);
                            lat_layer_q[lat_free_slot] <= cmd_layer;
                            lat_group_q[lat_free_slot] <= cmd_group;
                            lat_row_q[lat_free_slot]   <= cmd_row;
                            lat_col_q[lat_free_slot]   <= cmd_column;
                        end
                    end
                    OP_REFRESH: begin
                        // Reset refresh timer for this layer
                        refresh_timer_q[cmd_layer]  <= 12'(REFRESH_DEADLINE);
                        refresh_active_q[cmd_layer] <= 1'b0;
                        refresh_block_q             <= 6'(REFRESH_BLOCK_CYC);
                        // Decrement overdue counter on refresh grant
                        if (refresh_overdue_count_q > 6'h0) begin
                            refresh_overdue_count_q <= refresh_overdue_count_q - 6'h1;
                        end
                    end
                    OP_ACTIVATE: begin
                        row_open_q[cmd_layer][cmd_group] <= cmd_row;
                        row_open_q[cmd_layer][cmd_group] <= 1'b1;
                    end
                    OP_PRECHARGE: begin
                        row_open_q[cmd_layer][cmd_group] <= 1'b0;
                    end
                    default: begin
                        // NOP or unknown — no state change
                    end
                endcase
            end

            // ------------------------------------------------------------------
            // Latency countdown and read-data return
            // ------------------------------------------------------------------
            // ------------------------------------------------------------------
            // RTL-C-0019: completion scheduler (fix M15 simultaneous-expiration
            // drop — finding RTL-C-0018-FIND-READ-PATH-LEAK residual). The prior
            // loop cleared EVERY expiring entry and set ret_valid_q/ret_tag_q
            // last-NBA-wins, so 2+ entries expiring the same cycle emitted only
            // ONE return and DROPPED the rest; M14 then leaked those lat indices.
            // Real DRAM serializes responses; this model now does too.
            //
            // Stage A — countdown + mark due: a valid, not-yet-due entry either
            //   decrements or, on reaching 0, is marked due. It is NOT cleared
            //   and NOT emitted here; it stays valid+due until the scheduler
            //   emits it.
            // Stage B — scheduler: among due entries, pick ONE per cycle via a
            //   round-robin arbiter (rotating base => starvation-free). Emit
            //   ret_valid for READ/SCRUB with that entry's tag/data/status;
            //   WRITE clears silently (B-channel is M14-owned). Clear ONLY the
            //   picked entry; other due entries stay due until their turn.
            //   Latency bound: N simultaneous expiries complete in N cycles
            //   (first emits immediately, rest serialize => +N-1 cycles).
            // ------------------------------------------------------------------
`ifdef MUTATION_MM15_OVERWRITE
            // MM15 (must be CAUGHT): the ORIGINAL simultaneous-expiration drop —
            // clear every expiring entry, emit last-NBA-wins, drop the rest.
            ret_valid_q  <= 1'b0;
            ret_uninit_q <= 1'b0;
            for (k_bb = 0; k_bb < LAT_PIPE_DEPTH; k_bb++) begin
                if (lat_valid_q[k_bb]) begin
                    if (lat_cnt_q[k_bb] > 8'h0) begin
                        lat_cnt_q[k_bb] <= lat_cnt_q[k_bb] - 8'h1;
                    end else begin
                        lat_valid_q[k_bb] <= 1'b0;
                        if (lat_op_q[k_bb] == OP_READ || lat_op_q[k_bb] == OP_SCRUB) begin
                            automatic int unsigned ridx;
                            ridx = sparse_lookup(bb_state_q, lat_layer_q[k_bb],
                                                 lat_group_q[k_bb], lat_row_q[k_bb],
                                                 lat_col_q[k_bb], store_q);
                            if (ridx < SPARSE_DEPTH && store_q[ridx].valid) begin
                                ret_data_q  <= store_q[ridx].data;
                                ret_check_q <= store_q[ridx].check;
                                ret_valid_q <= 1'b1;
                                ret_tag_q   <= lat_tag_q[k_bb];
                                if (store_q[ridx].fault_inject) begin
                                    ret_data_q[0] <= ~store_q[ridx].data[0];
                                    if (fault_inject_count_q < 8'hFF)
                                        fault_inject_count_q <= fault_inject_count_q + 8'h1;
                                end
                            end else begin
                                ret_data_q <= {1024{1'b0}};
                                ret_check_q <= {72{1'b0}};
                                ret_valid_q <= 1'b1;
                                ret_tag_q <= lat_tag_q[k_bb];
                                ret_uninit_q <= 1'b1;
                                status_q <= STATUS_FAILED;
                            end
                        end
                    end
                end
            end
`else
            ret_valid_q  <= 1'b0;
            ret_uninit_q <= 1'b0;

            // Stage A: countdown + mark due (no clear, no emit)
            for (k_bb = 0; k_bb < LAT_PIPE_DEPTH; k_bb++) begin
                if (lat_valid_q[k_bb] && !lat_due_q[k_bb]) begin
                    if (lat_cnt_q[k_bb] > 8'h0) begin
                        lat_cnt_q[k_bb] <= lat_cnt_q[k_bb] - 8'h1;
                    end else begin
                        lat_due_q[k_bb] <= 1'b1;   // due; await serialization
                    end
                end
            end

            // Stage B: scheduler — emit ONE due entry per cycle (round-robin)
            begin : resp_sched
                automatic int unsigned pick;
                automatic bit           any_due;
                pick = 0;
                any_due = 1'b0;
`ifdef MUTATION_MM15_STARVE
                // MM15 (must be CAUGHT): only ever pick index 0 -> every other
                // due entry starves forever (reads at index!=0 leak).
                if (lat_valid_q[0] && lat_due_q[0]) begin
                    pick = 0; any_due = 1'b1;
                end
`else
                for (int off = 0; off < LAT_PIPE_DEPTH; off++) begin
                    automatic int unsigned k;
                    k = rr_base_q + off;
                    if (k >= LAT_PIPE_DEPTH) k = k - LAT_PIPE_DEPTH;
                    if (lat_valid_q[k] && lat_due_q[k] && !any_due) begin
                        pick = k;
                        any_due = 1'b1;
                    end
                end
`endif
                if (any_due) begin
                    // advance round-robin base past the picked entry
                    if (pick == (LAT_PIPE_DEPTH-1))
                        rr_base_q <= '0;
                    else
                        rr_base_q <= pick + 1;
`ifdef MUTATION_MM15_CLEAR_ALL_DUE
                    // MM15 (must be CAUGHT): clear EVERY due entry on any emit
                    // -> un-emitted due responses are dropped (leak).
                    for (int z = 0; z < LAT_PIPE_DEPTH; z++)
                        if (lat_due_q[z]) begin
                            lat_valid_q[z] <= 1'b0;
                            lat_due_q[z]   <= 1'b0;
                        end
`else
                    // clear ONLY the picked entry; others stay due
                    lat_valid_q[pick] <= 1'b0;
                    lat_due_q[pick]   <= 1'b0;
`endif
                    if (lat_op_q[pick] == OP_READ || lat_op_q[pick] == OP_SCRUB) begin
                        automatic int unsigned ridx;
                        ridx = sparse_lookup(bb_state_q, lat_layer_q[pick],
                                             lat_group_q[pick], lat_row_q[pick],
                                             lat_col_q[pick], store_q);
                        if (ridx < SPARSE_DEPTH && store_q[ridx].valid) begin
`ifdef MUTATION_MM15_WRONG_PAYLOAD
                            // MM15 (must be CAUGHT): inverted data -> RDATA
                            // integrity (S17) fails.
                            ret_data_q  <= ~store_q[ridx].data;
`else
                            ret_data_q  <= store_q[ridx].data;
`endif
                            ret_check_q <= store_q[ridx].check;
`ifdef MUTATION_MM15_WRONG_TAG
                            // MM15 (must be CAUGHT): mismatched tag -> M14
                            // completion-token SVA fires.
                            ret_tag_q   <= lat_tag_q[pick] ^ 8'hFF;
`else
                            ret_tag_q   <= lat_tag_q[pick];
`endif
                            ret_valid_q <= 1'b1;
                            if (store_q[ridx].fault_inject) begin
                                ret_data_q[0] <= ~store_q[ridx].data[0];
                                if (fault_inject_count_q < 8'hFF)
                                    fault_inject_count_q <= fault_inject_count_q + 8'h1;
                            end
                        end else begin
                            ret_data_q  <= {1024{1'b0}};
                            ret_check_q <= {72{1'b0}};
                            ret_tag_q   <= lat_tag_q[pick];
                            ret_valid_q <= 1'b1;
                            ret_uninit_q <= 1'b1;
                            status_q    <= STATUS_FAILED;
                        end
                    end
                    // WRITE commit: no ret_valid (B-channel handled by M14)
                end
            end
`endif

            // ------------------------------------------------------------------
            // Thermal injection model (simple periodic toggle for testing)
            // ------------------------------------------------------------------
            if (thermal_inject_ctr_q > 8'h0) begin
                thermal_inject_ctr_q <= thermal_inject_ctr_q - 8'h1;
                if (thermal_inject_ctr_q == 8'h01) begin
                    temp_warn_q <= 1'b0;
                    temp_crit_q <= 1'b0;
                end
            end

        end // else normal operation
    end // always_ff bb_seq

// =============================================================================
// cmd_ready: accept when READY/DEGRADED, lat pipe has free slot, refresh not blocking
// =============================================================================
    assign cmd_ready = ((bb_state_q == BS_READY) || (bb_state_q == BS_DEGRADED)) &&
                       lat_free_valid &&
                       (refresh_block_q == 6'h0 || cmd_op == OP_REFRESH);

// =============================================================================
// Output assignments
// =============================================================================
    assign rdata        = ret_data_q;
    assign rcheck       = ret_check_q;
    assign rvalid       = ret_valid_q;
    assign rtag         = ret_tag_q;
    assign status_valid = status_valid_q;
    assign status       = status_q;
    assign temp_warn    = temp_warn_q;
    assign temp_crit    = temp_crit_q;

endmodule

`default_nettype wire
