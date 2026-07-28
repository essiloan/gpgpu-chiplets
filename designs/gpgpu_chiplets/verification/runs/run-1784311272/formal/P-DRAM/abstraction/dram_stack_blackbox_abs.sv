// =============================================================================
// dram_stack_blackbox_abs.sv  (VERIFICATION-OWNED ABSTRACTION — NOT product RTL)
// Control-equivalent storage-data abstraction of M15 dram_stack_blackbox.
//
// Derived from the sealed RTL-C-0009 normalized M15 (../normalized/dram_stack_blackbox.sv).
// AUTHORIZED SCOPE (run-1784211569 abstraction round):
//   * REMOVED ONLY: store_q[*].data[1023:0] and store_q[*].check[71:0]
//     (the storage DATA CONTENT — 256*1096 = 280,576 flops, the state-explosion source).
//   * Read-return payload (ret_data_q / ret_check_q on the VALID-hit path) is driven from
//     two free symbolic top-level inputs abs_rdata_free / abs_rcheck_free  ==> a conservative
//     CUTPOINT (over-approximation: read data/check may take ANY value each return).
//   * RETAINED BIT-IDENTICAL: bb FSM + next-state; init_ctr; refresh timer/active/overdue/block;
//     reset/READY/DEGRADED/FAILED transitions + stickiness; cmd/rsp handshake (cmd_ready,
//     rvalid/rtag, status_valid/status); backpressure (refresh_block_q, lat_free_valid);
//     thermal (temp_warn/crit); sparse address bookkeeping (valid/layer/group/row/col/
//     fault_inject) and the sparse_lookup HIT/UNINIT decision incl. the STATUS_FAILED
//     uninitialized-read path; fault_inject_count.
// PROHIBITED / NOT DONE: no whole-module blackbox; no threshold/param change; no direct
//   assume of READY/progress; no assumption implying a property consequent.
//
// Soundness: freeing read data/check symbolically only ENLARGES the reachable set of
//   ecc_ue_q (M14) and thus ue_count_global_q. Any property proven here holds on concrete
//   RTL-C-0009. Control-projection equivalence discharged by the reduced-depth miter (../miter).
// =============================================================================

`default_nettype wire

module dram_stack_blackbox_abs #(
    parameter int unsigned DATA_DIE_COUNT     = 4,
    parameter int unsigned BANK_GROUPS_PER_DIE= 2,
    parameter int unsigned BANKS_PER_GROUP    = 8,
    parameter int unsigned TOTAL_BANKS        = 64,
    parameter int unsigned ROWS_PER_BANK      = 1024,
    parameter int unsigned COLUMNS_PER_ROW    = 1024,
    parameter int unsigned USER_PAYLOAD_BITS  = 1024,
    parameter int unsigned BYTE_MASK_BITS     = 128,
    parameter int unsigned ECC_CHECK_BITS     = 72,
    parameter int unsigned READ_ROW_HIT_LAT   = 24,
    parameter int unsigned READ_ROW_MISS_LAT  = 48,
    parameter int unsigned WRITE_COMMIT_LAT   = 20,
    parameter int unsigned DIR_TURNAROUND_LAT = 4,
    parameter int unsigned REFRESH_BLOCK_CYC  = 32,
    parameter int unsigned REFRESH_DEADLINE   = 3900,
    parameter int unsigned SPARSE_DEPTH       = 256
) (
    input  logic        clk_mem,
    input  logic        rst_mem_n,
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
    input  logic [1023:0] wdata,
    input  logic [127:0]  wmask,
    input  logic [71:0]   wcheck,
    output logic [1023:0] rdata,
    output logic [71:0]   rcheck,
    output logic          rvalid,
    output logic [7:0]    rtag,
    output logic          status_valid,
    output logic [7:0]    status,
    output logic          temp_warn,
    output logic          temp_crit,
    // ---- ABSTRACTION CUTPOINT INPUTS (free symbolic read payload) ----
    input  logic [1023:0] abs_rdata_free,
    input  logic [71:0]   abs_rcheck_free
);

    // ---- opcodes / status / FSM (bit-identical to sealed M15) ----
    localparam logic [3:0] OP_NOP=4'h0, OP_READ=4'h1, OP_WRITE=4'h2, OP_REFRESH=4'h3,
                           OP_ACTIVATE=4'h4, OP_PRECHARGE=4'h5, OP_SCRUB=4'h6;
    localparam logic [7:0] STATUS_RESET=8'h00, STATUS_INIT=8'h01, STATUS_READY=8'h02,
                           STATUS_QUIESCED=8'h03, STATUS_DEGRADED=8'h04, STATUS_FAILED=8'hFF;

    typedef enum logic [2:0] {
        BS_RESET=3'b000, BS_INIT=3'b001, BS_READY=3'b010,
        BS_QUIESCED=3'b011, BS_DEGRADED=3'b100, BS_FAILED=3'b101
    } bb_state_t;

    // ABSTRACTED sparse entry: DATA CONTENT (data[1023:0], check[71:0]) REMOVED.
    // Address-bookkeeping fields retained bit-identical so hit/uninit decision is exact.
    typedef struct packed {
        logic          valid;
        logic [1:0]    layer;
        logic          group;
        logic [9:0]    row;
        logic [9:0]    col;
        logic          fault_inject;
    } sparse_entry_abs_t;

    localparam int unsigned SPARSE_IDX_W = $clog2(SPARSE_DEPTH);

    bb_state_t bb_state_q, bb_state_d;
    logic [11:0] init_ctr_q;

    sparse_entry_abs_t store_q [0:SPARSE_DEPTH-1];

    localparam int unsigned LAT_PIPE_DEPTH = 64;
    logic          lat_valid_q  [0:LAT_PIPE_DEPTH-1];
    logic [3:0]    lat_op_q     [0:LAT_PIPE_DEPTH-1];
    logic [7:0]    lat_tag_q    [0:LAT_PIPE_DEPTH-1];
    logic [7:0]    lat_cnt_q    [0:LAT_PIPE_DEPTH-1];
    logic [1:0]    lat_layer_q  [0:LAT_PIPE_DEPTH-1];
    logic          lat_group_q  [0:LAT_PIPE_DEPTH-1];
    logic [9:0]    lat_row_q    [0:LAT_PIPE_DEPTH-1];
    logic [9:0]    lat_col_q    [0:LAT_PIPE_DEPTH-1];

    logic [1023:0] ret_data_q;
    logic [71:0]   ret_check_q;
    logic          ret_valid_q;
    logic [7:0]    ret_tag_q;
    logic          ret_uninit_q;

    logic [11:0] refresh_timer_q   [0:3];
    logic [3:0]  refresh_active_q;
    logic [5:0]  refresh_block_q;
    logic [5:0]  refresh_overdue_count_q;
    logic [7:0]  fault_inject_count_q;

    logic [5:0]  lat_free_slot;
    logic        lat_free_valid;

    logic [9:0]  open_row_q [0:3][0:1];
    logic        row_open_q [0:3][0:1];

    logic [7:0]  status_q;
    logic        status_valid_q;
    logic        temp_warn_q;
    logic        temp_crit_q;
    logic [7:0]  thermal_inject_ctr_q;

    integer k_bb;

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

    // sparse_lookup: address bookkeeping ONLY (data/check not needed to locate a line).
    function automatic int unsigned sparse_lookup(
        input logic [1:0]   lyr,
        input logic         grp,
        input logic [9:0]   rw,
        input logic [9:0]   cl,
        input sparse_entry_abs_t store [0:SPARSE_DEPTH-1]
    );
        for (int i = 0; i < SPARSE_DEPTH; i++) begin
            if (store[i].valid && store[i].layer == lyr && store[i].group == grp &&
                store[i].row == rw && store[i].col == cl) begin
                return i;
            end
        end
        return SPARSE_DEPTH;
    endfunction

    always_comb begin : bb_fsm
        bb_state_d = bb_state_q;
        case (bb_state_q)
            BS_RESET:    bb_state_d = BS_INIT;
            BS_INIT:     if (init_ctr_q >= 12'hFFE) bb_state_d = BS_READY;
            BS_READY: begin
                if (temp_crit_q) bb_state_d = BS_FAILED;
                else if (temp_warn_q) bb_state_d = BS_DEGRADED;
                if (refresh_overdue_count_q >= 6'(32)) bb_state_d = BS_FAILED;
            end
            BS_DEGRADED: begin
                if (temp_crit_q) bb_state_d = BS_FAILED;
                else if (!temp_warn_q) bb_state_d = BS_READY;
            end
            BS_QUIESCED: bb_state_d = BS_READY;
            BS_FAILED:   bb_state_d = BS_FAILED;
            default:     bb_state_d = BS_FAILED;
        endcase
    end

    always_ff @(posedge clk_mem or negedge rst_mem_n) begin : bb_seq
        if (!rst_mem_n) begin
            bb_state_q <= BS_RESET; init_ctr_q <= '0;
            ret_valid_q <= 1'b0; ret_data_q <= '0; ret_check_q <= '0; ret_tag_q <= '0;
            ret_uninit_q <= 1'b0; refresh_overdue_count_q <= 6'h0; fault_inject_count_q <= 8'h0;
            refresh_block_q <= 6'h0; status_q <= STATUS_RESET; status_valid_q <= 1'b0;
            temp_warn_q <= 1'b0; temp_crit_q <= 1'b0; thermal_inject_ctr_q <= 8'h0;
            for (k_bb=0;k_bb<SPARSE_DEPTH;k_bb++) begin
                store_q[k_bb].valid <= 1'b0; store_q[k_bb].fault_inject <= 1'b0;
            end
            for (k_bb=0;k_bb<LAT_PIPE_DEPTH;k_bb++) begin
                lat_valid_q[k_bb]<=1'b0; lat_tag_q[k_bb]<='0; lat_cnt_q[k_bb]<='0; lat_op_q[k_bb]<='0;
            end
            for (k_bb=0;k_bb<4;k_bb++) begin
                refresh_timer_q[k_bb]<=12'(REFRESH_DEADLINE); refresh_active_q[k_bb]<=1'b0;
                open_row_q[k_bb][0]<='0; open_row_q[k_bb][1]<='0;
                row_open_q[k_bb][0]<=1'b0; row_open_q[k_bb][1]<=1'b0;
            end
        end else begin
            bb_state_q <= bb_state_d;

            if (bb_state_q == BS_INIT) begin
                if (init_ctr_q < 12'hFFF) init_ctr_q <= init_ctr_q + 12'h1;
            end else init_ctr_q <= '0;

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

            // Refresh timers / overdue counter — bit-identical fix-A gating.
            if (bb_state_d == BS_READY && bb_state_q == BS_INIT) begin
                for (k_bb=0;k_bb<4;k_bb++) begin
                    refresh_timer_q[k_bb]<=12'(REFRESH_DEADLINE); refresh_active_q[k_bb]<=1'b0;
                end
                refresh_overdue_count_q <= 6'h0;
            end else if (bb_state_q == BS_READY || bb_state_q == BS_DEGRADED) begin
                for (k_bb=0;k_bb<4;k_bb++) begin
                    if (refresh_timer_q[k_bb] > 12'h0) refresh_timer_q[k_bb] <= refresh_timer_q[k_bb]-12'h1;
                    else refresh_active_q[k_bb] <= 1'b1;
                end
                if (|refresh_active_q) begin
                    if (refresh_overdue_count_q < 6'h3F) refresh_overdue_count_q <= refresh_overdue_count_q + 6'h1;
                end
            end

            if (refresh_block_q > 6'h0) refresh_block_q <= refresh_block_q - 6'h1;

            // Command acceptance — WRITE no longer stores data/check (abstracted away),
            // but STILL allocates the sparse slot + address bookkeeping (bit-identical
            // valid/layer/group/row/col) so future hit/uninit decisions match concrete.
            if (cmd_valid && cmd_ready && lat_free_valid) begin
                case (cmd_op)
                    OP_READ, OP_SCRUB: begin
                        begin
                            automatic logic row_hit;
                            row_hit = row_open_q[cmd_layer][cmd_group] &&
                                      (open_row_q[cmd_layer][cmd_group] == cmd_row);
                            lat_valid_q[lat_free_slot] <= 1'b1;
                            lat_op_q[lat_free_slot]    <= cmd_op;
                            lat_tag_q[lat_free_slot]   <= cmd_tag;
                            lat_cnt_q[lat_free_slot]   <= row_hit ? 8'(READ_ROW_HIT_LAT):8'(READ_ROW_MISS_LAT);
                            lat_layer_q[lat_free_slot] <= cmd_layer;
                            lat_group_q[lat_free_slot] <= cmd_group;
                            lat_row_q[lat_free_slot]   <= cmd_row;
                            lat_col_q[lat_free_slot]   <= cmd_column;
                            row_open_q[cmd_layer][cmd_group] <= 1'b1;
                            open_row_q[cmd_layer][cmd_group] <= cmd_row;
                        end
                    end
                    OP_WRITE: begin
                        begin
                            automatic int unsigned widx;
                            widx = sparse_lookup(cmd_layer, cmd_group, cmd_row, cmd_column, store_q);
                            if (widx == SPARSE_DEPTH) begin
                                for (int i=0;i<SPARSE_DEPTH;i++) begin
                                    if (!store_q[i].valid) begin widx=i; break; end
                                end
                            end
                            if (widx < SPARSE_DEPTH) begin
                                store_q[widx].valid <= 1'b1;
                                store_q[widx].layer <= cmd_layer;
                                store_q[widx].group <= cmd_group;
                                store_q[widx].row   <= cmd_row;
                                store_q[widx].col   <= cmd_column;
                                // DATA CONTENT WRITE ABSTRACTED AWAY (store_q.data/.check removed).
                            end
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
                        refresh_timer_q[cmd_layer]  <= 12'(REFRESH_DEADLINE);
                        refresh_active_q[cmd_layer] <= 1'b0;
                        refresh_block_q             <= 6'(REFRESH_BLOCK_CYC);
                        if (refresh_overdue_count_q > 6'h0) refresh_overdue_count_q <= refresh_overdue_count_q - 6'h1;
                    end
                    OP_ACTIVATE: begin
                        row_open_q[cmd_layer][cmd_group] <= cmd_row;
                        row_open_q[cmd_layer][cmd_group] <= 1'b1;
                    end
                    OP_PRECHARGE: row_open_q[cmd_layer][cmd_group] <= 1'b0;
                    default: ;
                endcase
            end

            // Latency countdown + read-data return.
            // HIT/UNINIT decision is bit-identical (uses retained address bookkeeping);
            // ONLY the returned payload comes from free symbolic inputs (the cutpoint).
            ret_valid_q  <= 1'b0;
            ret_uninit_q <= 1'b0;
            for (k_bb=0;k_bb<LAT_PIPE_DEPTH;k_bb++) begin
                if (lat_valid_q[k_bb]) begin
                    if (lat_cnt_q[k_bb] > 8'h0) lat_cnt_q[k_bb] <= lat_cnt_q[k_bb]-8'h1;
                    else begin
                        lat_valid_q[k_bb] <= 1'b0;
                        if (lat_op_q[k_bb]==OP_READ || lat_op_q[k_bb]==OP_SCRUB) begin
                            begin
                                automatic int unsigned ridx;
                                ridx = sparse_lookup(lat_layer_q[k_bb], lat_group_q[k_bb],
                                                     lat_row_q[k_bb], lat_col_q[k_bb], store_q);
                                if (ridx < SPARSE_DEPTH && store_q[ridx].valid) begin
                                    ret_data_q  <= abs_rdata_free;   // CUTPOINT
                                    ret_check_q <= abs_rcheck_free;  // CUTPOINT
                                    ret_valid_q <= 1'b1;
                                    ret_tag_q   <= lat_tag_q[k_bb];
                                    if (store_q[ridx].fault_inject) begin
                                        ret_data_q[0] <= ~abs_rdata_free[0];
                                        if (fault_inject_count_q < 8'hFF) fault_inject_count_q <= fault_inject_count_q + 8'h1;
                                    end
                                end else begin
                                    // UNINITIALIZED READ — bit-identical fault path
                                    ret_data_q   <= {1024{1'b0}};
                                    ret_check_q  <= {72{1'b0}};
                                    ret_valid_q  <= 1'b1;
                                    ret_tag_q    <= lat_tag_q[k_bb];
                                    ret_uninit_q <= 1'b1;
                                    status_q     <= STATUS_FAILED;
                                end
                            end
                        end
                    end
                end
            end

            if (thermal_inject_ctr_q > 8'h0) begin
                thermal_inject_ctr_q <= thermal_inject_ctr_q - 8'h1;
                if (thermal_inject_ctr_q == 8'h01) begin temp_warn_q<=1'b0; temp_crit_q<=1'b0; end
            end
        end
    end

    assign cmd_ready = ((bb_state_q == BS_READY) || (bb_state_q == BS_DEGRADED)) &&
                       lat_free_valid && (refresh_block_q == 6'h0 || cmd_op == OP_REFRESH);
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
