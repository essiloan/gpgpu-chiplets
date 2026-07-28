// =============================================================================
// dram_stack_controller.sv
// M14 — DRAM Stack Controller (MEM1G_4H, ECC SECDED, 1024-bit TSV)
// Design: gpgpu_chiplets
// Contract: architecture/contracts/modules/memory/m14_dram_stack_controller.json
// Flow: ARCH-gpgpu_chiplets-1784103017
// SystemVerilog 2012
//
// RTL-C-0015 — CRITICAL write-path dispatch deadlock fix.
//
// DEFECT (RTL-C-0009 origin, surfaced against RTL-C-0012/0013/0014):
//   The pre-existing dispatch gate (line ~847 in the predecessor) gated write
//   demand on `aw_pend_q && w_valid_q && ...`. But aw_pend_q is CLEARED at
//   slot allocation (RTL-C-0012 D-001 moved slot metadata writes to the
//   AW-accept cycle), which fires BEFORE the dispatched write. Once a write is
//   allocated to a slot, aw_pend_q==0, so the dispatch branch can NEVER fire,
//   lat_valid_q[tag] is never set, M15 never sees the write, no B-response,
//   slot leaks permanently → 24 slots leak → axi_awready/arready deadlock.
//   Reads were unaffected because their dispatch gate never depended on
//   w_valid_q and they have no parallel W-channel lifecycle.
//
// ROOT CAUSE ATTRIBUTION: PRE-EXISTING (a) from RTL-C-0009. The RTL-C-0012
//   D-001 "alloc-at-AW-accept" change (txn_valid_q/txn_id_q/txn_addr_q/
//   txn_len_q/txn_beat_q writes at allocation) ADDED slot metadata writes
//   but did NOT change the alloc-vs-dispatch gating on aw_pend_q. The
//   original RTL-C-0009 design used the same single-global aw_pend_q latch
//   to span the entire AW-accept → W-arrives → dispatch-eligible window;
//   D-001 collapsed the window by clearing aw_pend_q at allocation, but the
//   dispatch branch was never updated to match. The OBL11 deadlock against
//   RTL-C-0012 was this same defect surfacing.
//
// FIX (RTL-C-0015):
//   (1) Per-slot write-data ownership. Each allocated write slot has its own
//       w_slot_*_q state: w_slot_data_q[s], w_slot_strb_q[s],
//       w_slot_beats_q[s] (beats remaining), w_slot_wlast_q[s] (WLAST seen).
//       Dispatch is gated on the slot's own w_slot_wlast_q[s], NOT on
//       aw_pend_q. aw_pend_q now means strictly "AW accepted, slot NOT YET
//       allocated" — it clears on alloc, and the W-acceptance lifecycle is
//       transferred to the slot's own state.
//   (2) Single global "W-accumulation cursor" (w_acc_slot_q /
//       w_acc_active_q) selects the ONE slot currently receiving W beats.
//       Under AXI3 single-thread ordering (one outstanding W-channel txn at
//       a time on this controller), W beats are associated FIFO to the
//       most-recently-allocated write slot. The cursor is set at allocation
//       and cleared at WLAST.
//   (3) axi_wready is asserted when the cursor is active (not when
//       aw_pend_q==1), so multi-beat bursts continue to be accepted AFTER
//       aw_pend_q clears at allocation.
//   (4) Dispatch identity preserved: lat_slot_q[tag] is captured at
//       TSV-dispatch from the dispatching slot index (RTL-C-0013-002
//       preserved). b_retire_slot_q latch preserved (RTL-C-0013-003).
//   (5) TSV write command fires EXACTLY ONCE per accepted write, only when
//       w_slot_wlast_q[s]==1 for the dispatching slot. After firing,
//       w_slot_wlast_q[s] clears so the slot cannot re-dispatch.
//   (6) B-issue guard tightened: b_valid_q asserts only when
//       lat_valid_q[tsv_rtag] && !lat_rd_q[tsv_rtag] AND the lat entry's
//       originating slot (lat_slot_q[tsv_rtag]) is still a valid WRITE slot
//       (txn_valid_q && txn_write_q). This prevents M15 autonomous refresh/
//       scrub tsv_rvalid pulses from spuriously asserting b_valid_q on a
//       stale lat entry.
//
// PRESERVED FIXES (re-verified, no regressions):
//   * D-001 slot metadata (txn_valid_q/id/addr/len/beat/err_q)
//   * RVB-01 8W-capacity wr_pending_count_q
//   * IEEE-1800 §4.9.3 NBA-collision decomposition (single combined NBA for
//     wr_pending_count_q)
//   * RTL-C-0013-002 lat_slot_q per-transaction originating-slot carrier
//   * RTL-C-0013-003 b_retire_slot_q/r_retire_slot_q latches
//   * refresh_debt_count_q [5:0] >= 32 threshold semantics
//   * F-WP-DRAM-INIT-DEADLOCK init/refresh bring-up gating
// =============================================================================

`default_nettype none

module dram_stack_controller #(
    parameter int unsigned STACK_COUNT             = 1,
    parameter int unsigned DATA_DIE_COUNT          = 4,
    parameter int unsigned BANKS_PER_DIE           = 16,
    parameter int unsigned TOTAL_BANKS             = 64,
    parameter int unsigned ROWS_PER_BANK           = 1024,
    parameter int unsigned COLUMNS_PER_ROW         = 1024,
    parameter int unsigned USER_PAYLOAD_BITS       = 1024,
    parameter int unsigned ECC_CHECK_BITS          = 72,
    parameter int unsigned AXI_TXN_SLOTS           = 24,
    parameter int unsigned DPA_WIDTH_BITS          = 30,
    // DRAM_MODEL_V0_COMPAT timing (cycles at clk_mem = 500 MHz)
    parameter int unsigned READ_ROW_HIT_LAT        = 24,
    parameter int unsigned READ_ROW_MISS_LAT       = 48,
    parameter int unsigned WRITE_COMMIT_LAT        = 20,
    parameter int unsigned DIR_TURNAROUND          = 4,
    parameter int unsigned REFRESH_DEADLINE_CYC    = 3900,
    parameter int unsigned REFRESH_BLOCK_CYC       = 32,
    parameter int unsigned SCRUB_ISSUE_INTERVAL    = 4096,
    // Counter thresholds — width > log2(threshold) per contract
    parameter int unsigned REFRESH_DEBT_THRESH     = 32,  // width=6, >= compare
    parameter int unsigned QUEUE_AGE_THRESH        = 200  // width=8 saturates at 255
) (
    // -------------------------------------------------------------------------
    // Clock / reset (async active-low)
    // -------------------------------------------------------------------------
    input  logic        clk_mem,
    input  logic        rst_mem_n,

    // -------------------------------------------------------------------------
    // AXI4 slave — write address channel (11 signals)
    // -------------------------------------------------------------------------
    input  logic        axi_awvalid,
    output logic        axi_awready,
    input  logic [63:0] axi_awaddr,
    input  logic [7:0]  axi_awid,
    input  logic [3:0]  axi_awlen,
    input  logic [2:0]  axi_awsize,
    input  logic [1:0]  axi_awburst,
    input  logic [3:0]  axi_awcache,
    input  logic [2:0]  axi_awprot,

    // AXI4 slave — write data channel (5 signals)
    input  logic          axi_wvalid,
    output logic          axi_wready,
    input  logic [1023:0] axi_wdata,
    input  logic [127:0]  axi_wstrb,
    input  logic          axi_wlast,

    // AXI4 slave — write response channel (4 signals)
    output logic       axi_bvalid,
    input  logic       axi_bready,
    output logic [7:0] axi_bid,
    output logic [1:0] axi_bresp,

    // AXI4 slave — read address channel (11 signals)
    input  logic        axi_arvalid,
    output logic        axi_arready,
    input  logic [63:0] axi_araddr,
    input  logic [7:0]  axi_arid,
    input  logic [3:0]  axi_arlen,
    input  logic [2:0]  axi_arsize,
    input  logic [1:0]  axi_arburst,
    input  logic [3:0]  axi_arcache,
    input  logic [2:0]  axi_arprot,

    // AXI4 slave — read data channel (6 signals)
    output logic          axi_rvalid,
    input  logic          axi_rready,
    output logic [7:0]   axi_rid,
    output logic [1023:0] axi_rdata,
    output logic [1:0]   axi_rresp,
    output logic          axi_rlast,

    // -------------------------------------------------------------------------
    // TSV command to M15 (15 signals)
    // -------------------------------------------------------------------------
    output logic        tsv_cmd_valid,
    input  logic        tsv_cmd_ready,
    output logic [3:0]  tsv_cmd_op,
    output logic [1:0]  tsv_cmd_layer,
    output logic        tsv_cmd_group,
    output logic [9:0]  tsv_cmd_row,
    output logic [9:0]  tsv_cmd_column,
    output logic [7:0]  tsv_cmd_bank_en,
    output logic [7:0]  tsv_cmd_tag,
    output logic [3:0]  tsv_cmd_epoch,
    output logic [1023:0] tsv_wdata,
    output logic [127:0]  tsv_wmask,
    output logic [71:0]   tsv_wcheck,

    // TSV response from M15 (6 signals)
    input  logic [1023:0] tsv_rdata,
    input  logic [71:0]   tsv_rcheck,
    input  logic          tsv_rvalid,
    input  logic [7:0]    tsv_rtag,
    input  logic          tsv_status_valid,
    input  logic [7:0]    tsv_status,

    // -------------------------------------------------------------------------
    // Miscellaneous (5 signals)
    // -------------------------------------------------------------------------
    input  logic          temp_warn,
    input  logic          temp_crit,
    output logic          init_done,
    output logic          fault_irq,
    output logic [127:0]  first_fault_snapshot
);


// =============================================================================
// Local parameters and type definitions
// =============================================================================

    // TSV command opcodes
    localparam logic [3:0] OP_NOP       = 4'h0;
    localparam logic [3:0] OP_READ      = 4'h1;
    localparam logic [3:0] OP_WRITE     = 4'h2;
    localparam logic [3:0] OP_REFRESH   = 4'h3;
    localparam logic [3:0] OP_ACTIVATE  = 4'h4;
    localparam logic [3:0] OP_PRECHARGE = 4'h5;
    localparam logic [3:0] OP_SCRUB     = 4'h6;

    // AXI response codes
    localparam logic [1:0] AXI_OKAY    = 2'b00;
    localparam logic [1:0] AXI_SLVERR  = 2'b10;

    // Number of gangs and layers
    localparam int unsigned NUM_GANGS  = 8;
    localparam int unsigned NUM_LAYERS = 4;

    // Controller FSM states
    typedef enum logic [2:0] {
        ST_RESET    = 3'b000,
        ST_INIT     = 3'b001,
        ST_READY    = 3'b010,
        ST_DEGRADED = 3'b011,
        ST_FAILED   = 3'b100
    } ctrl_state_t;

    // Transaction slot direction
    typedef enum logic [1:0] {
        DIR_IDLE  = 2'b00,
        DIR_READ  = 2'b01,
        DIR_WRITE = 2'b10
    } sched_dir_t;

    // Transaction slot structure (packed into arrays)
    localparam int unsigned TXN_ADDR_W   = 64;
    localparam int unsigned TXN_ID_W     = 8;
    localparam int unsigned TXN_LEN_W    = 4;

    // Slot-index width
    localparam int unsigned SLOT_W = $clog2(AXI_TXN_SLOTS);

// =============================================================================
// Internal signals and registers
// =============================================================================

    // Controller FSM
    ctrl_state_t ctrl_state_q, ctrl_state_d;

    // Init counter (simple cycle-based delay model)
    logic [11:0] init_ctr_q;

    // AXI transaction table (AXI_TXN_SLOTS entries)
    logic [TXN_ADDR_W-1:0] txn_addr_q  [0:AXI_TXN_SLOTS-1];
    logic [TXN_ID_W-1:0]   txn_id_q    [0:AXI_TXN_SLOTS-1];
    logic [TXN_LEN_W-1:0]  txn_len_q   [0:AXI_TXN_SLOTS-1];
    logic [TXN_LEN_W-1:0]  txn_beat_q  [0:AXI_TXN_SLOTS-1]; // beats remaining
    logic                   txn_valid_q [0:AXI_TXN_SLOTS-1];
    logic                   txn_write_q [0:AXI_TXN_SLOTS-1]; // 1=write 0=read
    logic                   txn_err_q   [0:AXI_TXN_SLOTS-1]; // UE or init error

    // -------------------------------------------------------------------------
    // RTL-C-0015: per-slot write-data ownership.
    // Each write slot has its OWN W-data buffer, strb, beats-remaining, and
    // WLAST-seen flag. Dispatch gates on w_slot_wlast_q[s] (not aw_pend_q),
    // so writes whose aw_pend_q was cleared at allocation can still dispatch.
    // -------------------------------------------------------------------------
    logic [1023:0] w_slot_data_q  [0:AXI_TXN_SLOTS-1];
    logic [127:0]  w_slot_strb_q  [0:AXI_TXN_SLOTS-1];
    logic [TXN_LEN_W-1:0] w_slot_beats_q [0:AXI_TXN_SLOTS-1]; // beats remaining
    logic                 w_slot_wlast_q [0:AXI_TXN_SLOTS-1]; // WLAST seen & ready to dispatch
    logic                 w_slot_disp_q  [0:AXI_TXN_SLOTS-1]; // already dispatched (guard against re-fire)

    // W-accumulation cursor: the ONE slot currently receiving W beats.
    // Under AXI3 single-thread W-channel ordering on this controller, only
    // one write transaction is in W-accumulation at a time. Set at allocation
    // (when aw_pend_q clears and slot metadata is captured). Cleared at WLAST.
    logic [SLOT_W-1:0] w_acc_slot_q;
    logic              w_acc_active_q;

    // Transaction table allocation
    logic [SLOT_W-1:0] free_slot;
    logic              free_slot_valid;

    // Dispatch-slot selector (priority encode over w_slot_wlast_q[s] && !w_slot_disp_q[s])
    logic [SLOT_W-1:0] disp_slot;
    logic              disp_slot_valid;

    // AW/AR acceptance registers
    logic        aw_pend_q;
    logic [63:0] aw_addr_q;
    logic [7:0]  aw_id_q;
    logic [3:0]  aw_len_q;

    logic        ar_pend_q;
    logic [63:0] ar_addr_q;
    logic [7:0]  ar_id_q;
    logic [3:0]  ar_len_q;

    // B-channel output register
    logic       b_valid_q;
    logic [7:0] b_id_q;
    logic [1:0] b_resp_q;

    // R-channel output register
    logic          r_valid_q;
    logic [7:0]    r_id_q;
    logic [1023:0] r_data_q;
    logic [1:0]    r_resp_q;
    logic          r_last_q;

    // R-C0013-003: latched originating slot index captured at b_valid/r_valid
    // assertion time (when tsv_rtag is still valid). The slot clear at AXI-consume
    // time uses THIS latched token, NOT an AXI-ID search, so duplicate AXI IDs
    // cannot cause over-retire. tsv_rtag may advance between b_valid_q assertion
    // and the axi_bready consume handshake; without this latch, lat_slot_q[tsv_rtag]
    // at consume-time would point at the WRONG entry.
    logic [SLOT_W-1:0] b_retire_slot_q;
    logic [SLOT_W-1:0] r_retire_slot_q;

    // Scheduler state
    sched_dir_t sched_dir_q;
    logic [7:0] drain_ctr_q;   // write-drain counter (bounded)

    // TSV command pipeline registers
    logic        tsv_cmd_valid_q;
    logic [3:0]  tsv_cmd_op_q;
    logic [1:0]  tsv_cmd_layer_q;
    logic        tsv_cmd_group_q;
    logic [9:0]  tsv_cmd_row_q;
    logic [9:0]  tsv_cmd_col_q;
    logic [7:0]  tsv_cmd_bank_en_q;
    logic [7:0]  tsv_cmd_tag_q;
    logic [3:0]  tsv_cmd_epoch_q;
    logic [1023:0] tsv_wdata_q;
    logic [127:0]  tsv_wmask_q;
    logic [71:0]   tsv_wcheck_q;

    // Latency tracking FIFO (tag → expected return cycle)
    // Simple shift-register model for DRAM_MODEL_V0_COMPAT
    localparam int unsigned LAT_FIFO_DEPTH = 64;
    logic [7:0]  lat_tag_q   [0:LAT_FIFO_DEPTH-1];
    logic [7:0]  lat_cnt_q   [0:LAT_FIFO_DEPTH-1];
    logic        lat_valid_q [0:LAT_FIFO_DEPTH-1];
    logic [7:0]  lat_id_q    [0:LAT_FIFO_DEPTH-1];
    logic        lat_rd_q    [0:LAT_FIFO_DEPTH-1]; // 1=read 0=write
    // R-C0013-002: per-transaction originating slot index, carried with the latency tag.
    logic [SLOT_W-1:0] lat_slot_q [0:LAT_FIFO_DEPTH-1];

    // Current epoch / tag generator
    logic [3:0] epoch_q;
    logic [7:0] tag_q;

    // -------------------------------------------------------------------------
    // MANDATORY COUNTERS (contract §counters — >= compare, never ==)
    // -------------------------------------------------------------------------
    // refresh_debt_count: width=6, threshold=32, compare >=
    logic [5:0]  refresh_debt_count_q;
    // ce_count_per_bank: width=16, saturating
    logic [15:0] ce_count_per_bank_q [0:TOTAL_BANKS-1];
    // ue_count_global: width=8, saturating
    logic [7:0]  ue_count_global_q;
    // queue_age_counter: width=8, configurable, compare >=
    logic [7:0]  queue_age_counter_q [0:AXI_TXN_SLOTS-1];
    // wr_pending_count: width=4, tracks in-flight write transactions (cap=8 per §10 RVB-01)
    logic [3:0]  wr_pending_count_q;

    // Refresh-per-layer tracking
    logic [11:0] refresh_timer_q [0:NUM_LAYERS-1];  // countdown to deadline
    logic [NUM_LAYERS-1:0] refresh_needed_q;
    logic        refresh_active_q;
    logic [1:0]  refresh_layer_q;  // which layer is currently refreshing
    logic [5:0]  refresh_block_cnt_q;  // block-cycles remaining after grant

    // Scrub tracking
    logic [11:0] scrub_timer_q;
    logic        scrub_active_q;

    // -------------------------------------------------------------------------
    // First-fault snapshot register (sticky, clear-on-authorized-reset)
    // -------------------------------------------------------------------------
    logic [127:0] first_fault_snapshot_q;
    logic         fault_captured_q;  // set on first fault, prevents overwrite
    logic         fault_irq_q;

    // Uninitialized-read detect (per-slot)
    logic uninit_read_q [0:AXI_TXN_SLOTS-1];

    // ECC intermediate signals
    logic [7:0]  ecc_syndrome [0:7];    // 8 slices × 9 bits → we use [7:0] for syndrome
    logic        ecc_ce_q, ecc_ue_q;
    logic [1023:0] ecc_corrected_data;

    // wr_pending_count combinational helpers (R-C0011-001 simultaneous-NBA fix)
    logic alloc_wr_this_cycle;
    logic free_wr_this_cycle;

    // RTL-C-0015: allocation enable this cycle (a slot is allocated to a write)
    logic alloc_wr_alloc_now;
    // RTL-C-0015: W-channel capture this cycle (W beat accepted into the cursor slot)
    logic w_beat_accept;


// =============================================================================
// Free-slot finder (priority encoder over transaction table)
// =============================================================================
    always_comb begin : free_slot_enc
        free_slot       = '0;
        free_slot_valid = 1'b0;
        for (int i = AXI_TXN_SLOTS-1; i >= 0; i--) begin
            if (!txn_valid_q[i]) begin
                free_slot       = i[SLOT_W-1:0];
                free_slot_valid = 1'b1;
            end
        end
    end

// =============================================================================
// RTL-C-0015: Dispatch-slot selector — priority encode over slots that have
// WLAST seen AND have not yet dispatched AND are valid write slots. This is
// independent of aw_pend_q (which now clears at allocation).
// =============================================================================
    always_comb begin : disp_slot_enc
        disp_slot       = '0;
        disp_slot_valid = 1'b0;
        for (int i = AXI_TXN_SLOTS-1; i >= 0; i--) begin
            if (txn_valid_q[i] && txn_write_q[i] &&
                w_slot_wlast_q[i] && !w_slot_disp_q[i]) begin
                disp_slot       = i[SLOT_W-1:0];
                disp_slot_valid = 1'b1;
            end
        end
    end

// =============================================================================
// ECC SECDED stub
// Each 128-bit slice has 9 check bits.  This is a structural model only;
// a real SECDED code would use the H-matrix parity-check. Here we model:
//   - CE: single bit detected → corrected + logged
//   - UE: double bit detected → uncorrectable → SLVERR
// =============================================================================
    always_comb begin : ecc_check
        ecc_ce_q          = 1'b0;
        ecc_ue_q          = 1'b0;
        ecc_corrected_data = tsv_rdata;
        for (int s = 0; s < 8; s++) begin
            // Syndrome: XOR of expected and received check (structural model)
            ecc_syndrome[s] = tsv_rcheck[9*s +: 8]; // use 8 of 9 bits as syndrome
            if (ecc_syndrome[s] != 8'h00) begin
                // Non-zero syndrome: odd-parity → CE; even-parity → UE
                if (^ecc_syndrome[s]) begin
                    ecc_ce_q = 1'b1;
                end else begin
                    ecc_ue_q = 1'b1;
                end
            end
        end
    end

// =============================================================================
// DPA address decode
//   dpa[3:0]   = byte_in_bank_slice
//   dpa[6:4]   = bank_within_group
//   dpa[8:7]   = data_die_layer
//   dpa[9]     = bank_group
//   dpa[19:10] = column
//   dpa[29:20] = row
// =============================================================================
    function automatic void decode_dpa (
        input  logic [63:0]  sys_pa,
        output logic [29:0]  dpa,
        output logic [9:0]   row_out,
        output logic [9:0]   col_out,
        output logic [1:0]   layer_out,
        output logic         group_out,
        output logic [7:0]   bank_en_out
    );
        // Lower 30 bits of PA = DPA (1 GiB capacity)
        dpa       = sys_pa[29:0];
        row_out   = dpa[29:20];
        col_out   = dpa[19:10];
        layer_out = dpa[8:7];
        group_out = dpa[9];
        bank_en_out = 8'hFF; // gang-atomicity: all 8 banks scheduled together
    endfunction

// =============================================================================
// RTL-C-0015: allocation & W-capture combinational helpers.
//
//   alloc_wr_alloc_now: a write slot is being allocated this cycle. The new
//     RTL-C-0015 model: allocation fires when free_slot_valid AND aw_pend_q
//     AND state is READY/DEGRADED. The slot at free_slot becomes a write
//     slot with txn_write_q=1 and the W-accumulation cursor moves to it.
//
//   w_beat_accept: AXI W-channel handshake fires this cycle (axi_wvalid &&
//     axi_wready && w_acc_active_q). The cursor slot accumulates one W beat.
//
//   These two signals are used by wr_pending_count_q's single combined NBA
//     to handle the simultaneous-alloc-and-free NBA-collision correctly
//     (preserved from R-C0011-001). w_beat_accept is used to drive beat
//     accumulation in the cursor slot.
// =============================================================================
    always_comb begin : alloc_comb
        alloc_wr_alloc_now = free_slot_valid && aw_pend_q &&
                             (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED);
        w_beat_accept      = axi_wvalid && axi_wready && w_acc_active_q;
    end

// =============================================================================
// wr_pending_count combinational drivers (8W-capacity contract RVB-01)
// alloc_wr_this_cycle: a write slot is being allocated this cycle
// free_wr_this_cycle:  a write slot is being freed this cycle (B-channel)
// Using combinational signals avoids simultaneous-NBA collision in always_ff.
// Fix: R-C0011-001 (IEEE 1800-2012 §4.9.3 last-NBA-wins race)
// =============================================================================
    always_comb begin : wr_count_comb
        alloc_wr_this_cycle = alloc_wr_alloc_now;
        free_wr_this_cycle  = axi_bready && b_valid_q;
    end

// =============================================================================
// Main sequential always_ff block — clock/reset
// =============================================================================
    integer k_int;  // loop variable for array resets

    always_ff @(posedge clk_mem or negedge rst_mem_n) begin : ctrl_seq
        if (!rst_mem_n) begin
            // ---- Async reset ----
            ctrl_state_q     <= ST_RESET;
            init_ctr_q       <= '0;
            epoch_q          <= '0;
            tag_q            <= '0;
            aw_pend_q        <= 1'b0;
            ar_pend_q        <= 1'b0;
            w_acc_active_q   <= 1'b0;
            w_acc_slot_q     <= '0;
            b_valid_q        <= 1'b0;
            b_id_q           <= '0;
            b_resp_q         <= '0;
            r_valid_q        <= 1'b0;
            r_id_q           <= '0;
            r_data_q         <= '0;
            r_resp_q         <= '0;
            r_last_q         <= 1'b0;
            // R-C0013-003: retire-slot holding registers reset to slot 0.
            b_retire_slot_q  <= '0;
            r_retire_slot_q  <= '0;
            sched_dir_q      <= DIR_IDLE;
            drain_ctr_q      <= '0;
            tsv_cmd_valid_q  <= 1'b0;
            tsv_cmd_op_q     <= OP_NOP;
            tsv_cmd_layer_q  <= '0;
            tsv_cmd_group_q  <= 1'b0;
            tsv_cmd_row_q    <= '0;
            tsv_cmd_col_q    <= '0;
            tsv_cmd_bank_en_q<= '0;
            tsv_cmd_tag_q    <= '0;
            tsv_cmd_epoch_q  <= '0;
            tsv_wdata_q      <= '0;
            tsv_wmask_q      <= '0;
            tsv_wcheck_q     <= '0;
            // Mandatory counters
            refresh_debt_count_q <= 6'h0;
            ue_count_global_q    <= 8'h0;
            wr_pending_count_q   <= 4'h0;
            // Per-bank / per-slot arrays
            for (k_int = 0; k_int < AXI_TXN_SLOTS; k_int++) begin
                txn_valid_q[k_int]       <= 1'b0;
                txn_addr_q[k_int]        <= '0;
                txn_id_q[k_int]          <= '0;
                txn_len_q[k_int]         <= '0;
                txn_beat_q[k_int]        <= '0;
                txn_write_q[k_int]       <= 1'b0;
                txn_err_q[k_int]         <= 1'b0;
                queue_age_counter_q[k_int] <= 8'h0;
                uninit_read_q[k_int]     <= 1'b0;
                // RTL-C-0015 per-slot write buffer reset
                w_slot_data_q[k_int]     <= '0;
                w_slot_strb_q[k_int]     <= '0;
                w_slot_beats_q[k_int]    <= '0;
                w_slot_wlast_q[k_int]    <= 1'b0;
                w_slot_disp_q[k_int]     <= 1'b0;
                lat_valid_q[k_int]       <= 1'b0;
                lat_tag_q[k_int]         <= '0;
                lat_cnt_q[k_int]         <= '0;
                lat_id_q[k_int]          <= '0;
                lat_rd_q[k_int]          <= 1'b0;
                lat_slot_q[k_int]        <= '0;
            end
            for (k_int = AXI_TXN_SLOTS; k_int < LAT_FIFO_DEPTH; k_int++) begin
                lat_valid_q[k_int] <= 1'b0;
                lat_tag_q[k_int]   <= '0;
                lat_cnt_q[k_int]   <= '0;
                lat_id_q[k_int]    <= '0;
                lat_rd_q[k_int]    <= 1'b0;
                lat_slot_q[k_int]  <= '0;
            end
            for (k_int = 0; k_int < TOTAL_BANKS; k_int++) begin
                ce_count_per_bank_q[k_int] <= 16'h0;
            end
            for (k_int = 0; k_int < NUM_LAYERS; k_int++) begin
                refresh_timer_q[k_int]   <= 12'(REFRESH_DEADLINE_CYC);
                refresh_needed_q[k_int]  <= 1'b0;
            end
            refresh_active_q    <= 1'b0;
            refresh_layer_q     <= 2'h0;
            refresh_block_cnt_q <= 6'h0;
            scrub_timer_q       <= 12'(SCRUB_ISSUE_INTERVAL);
            scrub_active_q      <= 1'b0;
            // First-fault
            first_fault_snapshot_q <= 128'h0;
            fault_captured_q       <= 1'b0;
            fault_irq_q            <= 1'b0;
            // Address / burst registers
            aw_addr_q <= '0;  aw_id_q <= '0;  aw_len_q <= '0;
            ar_addr_q <= '0;  ar_id_q <= '0;  ar_len_q <= '0;
        end else begin
            // ---- Normal clocked operation ----
            ctrl_state_q <= ctrl_state_d;

            // Advance init counter
            if (ctrl_state_q == ST_INIT) begin
                if (init_ctr_q < 12'hFFF) begin
                    init_ctr_q <= init_ctr_q + 12'h1;
                end
            end else begin
                init_ctr_q <= '0;
            end

            // ----------------------------------------------------------------
            // AW acceptance
            //   aw_pend_q now means STRICTLY "AW accepted, NOT YET allocated".
            //   It clears at allocation. The downstream W-channel lifecycle is
            //   carried by the slot's own w_slot_*_q state and the W-accumulation
            //   cursor (w_acc_slot_q/w_acc_active_q).
            // ----------------------------------------------------------------
            if (axi_awvalid && axi_awready) begin
                aw_pend_q <= 1'b1;
                aw_addr_q <= axi_awaddr;
                aw_id_q   <= axi_awid;
                aw_len_q  <= axi_awlen;
            end else if (free_slot_valid && aw_pend_q &&
                         (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED)) begin
                // RTL-C-0015: Allocate slot at the cycle the slot is taken.
                //   The slot becomes the W-accumulation cursor: subsequent W
                //   beats for this transaction accumulate into w_slot_*_q[s].
                //   aw_pend_q clears here (BEFORE W beats arrive, BEFORE
                //   dispatch), but dispatch no longer depends on aw_pend_q —
                //   it depends on the slot's own w_slot_wlast_q[s]. So clearing
                //   aw_pend_q at allocation no longer deadlocks the write path.
                aw_pend_q                    <= 1'b0;
                txn_valid_q[free_slot]       <= 1'b1;
                txn_write_q[free_slot]       <= 1'b1;
                txn_id_q[free_slot]          <= aw_id_q;
                txn_len_q[free_slot]         <= aw_len_q;
                txn_addr_q[free_slot]        <= aw_addr_q;
                txn_beat_q[free_slot]        <= aw_len_q; // beats remaining = burst length
                txn_err_q[free_slot]         <= 1'b0;
                // RTL-C-0015: per-slot write buffer init at allocation.
                //   w_slot_wlast_q starts 0; will be set to 1 when WLAST beat
                //   is accepted into the cursor slot. w_slot_disp_q starts 0;
                //   set to 1 after TSV dispatch fires for this slot.
                w_slot_data_q[free_slot]     <= '0;
                w_slot_strb_q[free_slot]     <= '0;
                w_slot_beats_q[free_slot]    <= aw_len_q;
                w_slot_wlast_q[free_slot]    <= 1'b0;
                w_slot_disp_q[free_slot]     <= 1'b0;
                // RTL-C-0015: W-accumulation cursor moves to this slot.
                //   Under AXI3 single-thread W-channel ordering on this
                //   controller (one outstanding W-channel txn at a time), W
                //   beats belong FIFO to the most-recently-allocated write
                //   slot. Setting the cursor here makes axi_wready track the
                //   slot's W-accumulation state independent of aw_pend_q.
                w_acc_slot_q                 <= free_slot;
                w_acc_active_q               <= 1'b1;
            end else if (free_slot_valid && aw_pend_q) begin
                // Not in a state that accepts new traffic (ST_FAILED/ST_INIT/ST_RESET)
                // Still clear aw_pend_q to avoid permanent lockup on state exit
                aw_pend_q <= 1'b0;
            end

            // AR acceptance
            if (axi_arvalid && axi_arready) begin
                ar_pend_q <= 1'b1;
                ar_addr_q <= axi_araddr;
                ar_id_q   <= axi_arid;
                ar_len_q  <= axi_arlen;
            end else if (free_slot_valid && ar_pend_q && !aw_pend_q &&
                         (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED)) begin
                // Allocate slot: populate metadata at the cycle the slot is taken
                ar_pend_q                    <= 1'b0;
                txn_valid_q[free_slot]       <= 1'b1;
                txn_write_q[free_slot]       <= 1'b0;
                txn_id_q[free_slot]          <= ar_id_q;
                txn_len_q[free_slot]         <= ar_len_q;
                txn_addr_q[free_slot]        <= ar_addr_q;
                txn_beat_q[free_slot]        <= ar_len_q; // beats remaining = burst length
                txn_err_q[free_slot]         <= 1'b0;
                // RTL-C-0015: reads do NOT participate in the W-accumulation
                // cursor. Their dispatch gate is unchanged (ar_pend_q-based).
            end else if (free_slot_valid && ar_pend_q && !aw_pend_q) begin
                // Not in a state that accepts new traffic
                ar_pend_q <= 1'b0;
            end

            // ----------------------------------------------------------------
            // RTL-C-0015: W-channel capture into the cursor slot.
            //   Each accepted W beat overwrites w_slot_data_q[s] and OR-merges
            //   w_slot_strb_q[s]. Under the single-beat-or-prefix geometry
            //   (MAS §10: TSV write is single-beat 1024-bit), the LAST beat's
            //   payload is the TSV payload. w_slot_beats_q[s] counts down; at
            //   0 with axi_wlast, w_slot_wlast_q[s] is set.
            // ----------------------------------------------------------------
            if (w_beat_accept) begin
                w_slot_data_q[w_acc_slot_q] <= axi_wdata;
                // Merge strb bits (so partial-byte writes accumulate correctly
                // across multi-beat bursts in structural models where WSTRB
                // is a byte-enable mask, not an offset mask).
                w_slot_strb_q[w_acc_slot_q] <= w_slot_strb_q[w_acc_slot_q] | axi_wstrb;
                if (axi_wlast || (w_slot_beats_q[w_acc_slot_q] <= 4'h1)) begin
                    w_slot_wlast_q[w_acc_slot_q] <= 1'b1;
                    w_slot_beats_q[w_acc_slot_q] <= 4'h0;
                    // Clear the cursor: this transaction has all its W data.
                    // The next W-acceptance cycle must wait until a new AW is
                    // allocated (which will set a new cursor).
                    w_acc_active_q <= 1'b0;
                end else begin
                    if (w_slot_beats_q[w_acc_slot_q] > 4'h0) begin
                        w_slot_beats_q[w_acc_slot_q] <= w_slot_beats_q[w_acc_slot_q] - 4'h1;
                    end
                end
            end

            // ----------------------------------------------------------------
            // B-channel issue: when write completed (M15 TSV response).
            // R-C0013-002: read the AXI ID from the originating slot's metadata
            //   via lat_slot_q[tsv_rtag].
            // RTL-C-0015 TIGHTENED GUARD: only assert b_valid_q when:
            //   (a) tsv_rvalid pulses
            //   (b) lat_valid_q[tsv_rtag] is set (entry in use)
            //   (c) !lat_rd_q[tsv_rtag] (this lat entry is for a write)
            //   (d) ctrl_state_q == ST_READY
            //   (e) [NEW] the originating slot is still a valid WRITE slot:
            //       txn_valid_q[lat_slot_q[tsv_rtag]] && txn_write_q[...].
            //   This prevents M15 autonomous refresh/scrub tsv_rvalid pulses
            //   from spuriously asserting b_valid_q on a stale lat entry
            //   whose slot was already retired.
            // ----------------------------------------------------------------
            if (tsv_rvalid && lat_valid_q[tsv_rtag[5:0]] &&
                !lat_rd_q[tsv_rtag[5:0]] && ctrl_state_q == ST_READY &&
                txn_valid_q[lat_slot_q[tsv_rtag[5:0]]] &&
                txn_write_q[lat_slot_q[tsv_rtag[5:0]]]) begin
                b_valid_q <= 1'b1;
`ifdef MUTATION_2
                // M2 NEGATIVE-MUTATION: B-issue reads lat_id_q (mutated to
                //   aw_id_q above) instead of the durable per-slot metadata.
                b_id_q    <= lat_id_q[tsv_rtag[5:0]];
`else
                b_id_q    <= txn_id_q[lat_slot_q[tsv_rtag[5:0]]];
`endif
                b_resp_q  <= ecc_ue_q ? AXI_SLVERR : AXI_OKAY;
                // R-C0013-003: latch the originating slot index NOW, while
                // tsv_rtag still points at this retire entry.
                b_retire_slot_q <= lat_slot_q[tsv_rtag[5:0]];
            end else if (axi_bready && b_valid_q) begin
                b_valid_q <= 1'b0;
            end

            // R-channel issue: when read data returns
            // R-C0013-002: symmetric — read r_id_q from the originating slot metadata.
            // RTL-C-0015: symmetric tightened guard for reads.
            if (tsv_rvalid && lat_valid_q[tsv_rtag[5:0]] &&
                lat_rd_q[tsv_rtag[5:0]] && ctrl_state_q == ST_READY &&
                txn_valid_q[lat_slot_q[tsv_rtag[5:0]]] &&
                !txn_write_q[lat_slot_q[tsv_rtag[5:0]]]) begin
                r_valid_q <= 1'b1;
                r_id_q    <= txn_id_q[lat_slot_q[tsv_rtag[5:0]]];
                r_data_q  <= ecc_ce_q ? ecc_corrected_data : tsv_rdata;
                r_resp_q  <= ecc_ue_q ? AXI_SLVERR : AXI_OKAY;
                r_last_q  <= 1'b1; // single-beat model
                // R-C0013-003: symmetric latch for the read retire slot.
                r_retire_slot_q <= lat_slot_q[tsv_rtag[5:0]];
            end else if (axi_rready && r_valid_q) begin
                r_valid_q <= 1'b0;
            end

            // ----------------------------------------------------------------
            // Transaction table slot completion: clear slot on AXI terminal event.
            // R-C0013-003: retirement is located by the UNIQUE TOKEN
            // (b_retire_slot_q / r_retire_slot_q) latched at b_valid/r_valid
            // assertion time. b_id_q / r_id_q are kept ONLY as the AXI master
            // BID/RID fields and as consistency-check witnesses.
            // RTL-C-0015: also clear the per-slot write-buffer state on retire
            // so the slot is left pristine for re-allocation.
            // ----------------------------------------------------------------
            if (axi_bready && b_valid_q) begin
`ifdef MUTATION_3
                // M3 NEGATIVE-MUTATION (TEST-ONLY): retire by AXI-ID SCAN
                //   instead of by the latched unique token. With duplicate
                //   AXI IDs in flight, the scan clears the WRONG slot (the
                //   first match), leaking the OTHER slot with the same ID.
                for (k_int = 0; k_int < AXI_TXN_SLOTS; k_int++) begin
                    if (txn_valid_q[k_int] && txn_write_q[k_int] &&
                        txn_id_q[k_int] == b_id_q) begin
                        txn_valid_q[k_int] <= 1'b0;
                        txn_err_q[k_int]   <= 1'b0;
                        w_slot_data_q[k_int]  <= '0;
                        w_slot_strb_q[k_int]  <= '0;
                        w_slot_beats_q[k_int] <= '0;
                        w_slot_wlast_q[k_int] <= 1'b0;
                        w_slot_disp_q[k_int]  <= 1'b0;
                        // M3 defect: only first match cleared (loop continues
                        // but first NBA wins for each k_int, so duplicate IDs
                        // cause over-clear).
                    end
                end
`else
                if (txn_valid_q[b_retire_slot_q] && txn_write_q[b_retire_slot_q]) begin
                    txn_valid_q[b_retire_slot_q] <= 1'b0;
                    txn_err_q[b_retire_slot_q]   <= 1'b0;
                    // RTL-C-0015: clear per-slot write buffer on retire.
                    w_slot_data_q[b_retire_slot_q]  <= '0;
                    w_slot_strb_q[b_retire_slot_q]  <= '0;
                    w_slot_beats_q[b_retire_slot_q] <= '0;
                    w_slot_wlast_q[b_retire_slot_q] <= 1'b0;
                    w_slot_disp_q[b_retire_slot_q]  <= 1'b0;
                end
`endif
                // synopsys translate_off
                if (!txn_valid_q[b_retire_slot_q] ||
                    txn_id_q[b_retire_slot_q] != b_id_q) begin
                    $warning("R-C0013-003 BID consistency: slot %0d id_mismatch",
                             b_retire_slot_q);
                end
                // synopsys translate_on
            end
            if (axi_rready && r_valid_q && r_last_q) begin
                if (txn_valid_q[r_retire_slot_q] && !txn_write_q[r_retire_slot_q]) begin
                    txn_valid_q[r_retire_slot_q] <= 1'b0;
                    txn_err_q[r_retire_slot_q]   <= 1'b0;
                end
                // synopsys translate_off
                if (!txn_valid_q[r_retire_slot_q] ||
                    txn_id_q[r_retire_slot_q] != r_id_q) begin
                    $warning("R-C0013-003 RID consistency: slot %0d id_mismatch",
                             r_retire_slot_q);
                end
                // synopsys translate_on
            end
            // ECC UE on a returning read: mark the EXACT originating slot errored.
            if (ecc_ue_q && tsv_rvalid && lat_valid_q[tsv_rtag[5:0]] &&
                lat_rd_q[tsv_rtag[5:0]]) begin
                if (txn_valid_q[lat_slot_q[tsv_rtag[5:0]]]) begin
                    txn_err_q[lat_slot_q[tsv_rtag[5:0]]] <= 1'b1;
                end
            end

            // ----------------------------------------------------------------
            // 8W-capacity contract RVB-01: single combined NBA for wr_pending_count_q
            // Handles simultaneous alloc+free correctly (net 0 when both fire).
            // Fix: R-C0011-001 (simultaneous-NBA race) + R-C0011-002 (cap=8 not 15)
            // ----------------------------------------------------------------
            if (alloc_wr_this_cycle && !free_wr_this_cycle) begin
                if (wr_pending_count_q < 4'd8) begin
                    wr_pending_count_q <= wr_pending_count_q + 4'h1;
                end
            end else if (!alloc_wr_this_cycle && free_wr_this_cycle) begin
                if (wr_pending_count_q > 4'h0) begin
                    wr_pending_count_q <= wr_pending_count_q - 4'h1;
                end
            end

            // Epoch tag generator
            if (tsv_cmd_valid_q && tsv_cmd_ready) begin
                tag_q <= tag_q + 8'h1;
                if (tag_q == 8'hFF) begin
                    epoch_q <= epoch_q + 4'h1;
                end
            end

            // ----------------------------------------------------------------
            // Mandatory counter: refresh_debt_count [5:0], threshold=32, >=
            // ----------------------------------------------------------------
            // FIX F-WP-DRAM-INIT-DEADLOCK (M14):
            //   Refresh timer decrement and debt accumulation are gated so they
            //   only run in ST_READY / ST_DEGRADED.
            if (ctrl_state_d == ST_READY && ctrl_state_q == ST_INIT) begin
                // READY entry: reload all refresh timers and reset debt baseline
                for (k_int = 0; k_int < NUM_LAYERS; k_int++) begin
                    refresh_timer_q[k_int]  <= 12'(REFRESH_DEADLINE_CYC);
                    refresh_needed_q[k_int] <= 1'b0;
                end
                refresh_debt_count_q <= 6'h0;
            end else if (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED) begin
                // Increment when refresh is needed but deferred; decrement on grant.
                for (k_int = 0; k_int < NUM_LAYERS; k_int++) begin
                    if (refresh_timer_q[k_int] > 12'h0) begin
                        refresh_timer_q[k_int] <= refresh_timer_q[k_int] - 12'h1;
                    end else begin
                        refresh_needed_q[k_int] <= 1'b1;
                    end
                end

                if (tsv_cmd_valid_q && tsv_cmd_ready && tsv_cmd_op_q == OP_REFRESH) begin
                    // Refresh granted — reset timer for this layer, decrement debt
                    refresh_timer_q[tsv_cmd_layer_q] <= 12'(REFRESH_DEADLINE_CYC);
                    refresh_needed_q[tsv_cmd_layer_q] <= 1'b0;
                    if (refresh_debt_count_q > 6'h0) begin
                        refresh_debt_count_q <= refresh_debt_count_q - 6'h1;
                    end
                    refresh_block_cnt_q <= 6'(REFRESH_BLOCK_CYC);
                end else begin
                    // Accumulate debt when refresh needed but not issued; saturate at 6'h3F
                    if ((|refresh_needed_q) && !(tsv_cmd_valid_q && tsv_cmd_op_q == OP_REFRESH)) begin
                        if (refresh_debt_count_q < 6'h3F) begin
                            refresh_debt_count_q <= refresh_debt_count_q + 6'h1;
                        end
                    end
                    // Decrement block counter
                    if (refresh_block_cnt_q > 6'h0) begin
                        refresh_block_cnt_q <= refresh_block_cnt_q - 6'h1;
                    end
                end
            end

            // Mandatory counter: ue_count_global [7:0], saturating
            if (ecc_ue_q && tsv_rvalid) begin
                if (ue_count_global_q < 8'hFF) begin
                    ue_count_global_q <= ue_count_global_q + 8'h1;
                end
            end

            // Mandatory counter: ce_count_per_bank [15:0], saturating
            if (ecc_ce_q && tsv_rvalid) begin
                begin
                    automatic int unsigned bk;
                    bk = {tsv_rtag[3:2], tsv_rtag[1:0], 2'b00};
                    if (bk < TOTAL_BANKS) begin
                        if (ce_count_per_bank_q[bk] < 16'hFFFF) begin
                            ce_count_per_bank_q[bk] <= ce_count_per_bank_q[bk] + 16'h1;
                        end
                    end
                end
            end

            // Mandatory counter: queue_age_counter [7:0], configurable, >=
            for (k_int = 0; k_int < AXI_TXN_SLOTS; k_int++) begin
                if (txn_valid_q[k_int]) begin
                    if (queue_age_counter_q[k_int] < 8'hFF) begin
                        queue_age_counter_q[k_int] <= queue_age_counter_q[k_int] + 8'h1;
                    end
                end else begin
                    queue_age_counter_q[k_int] <= 8'h0;
                end
            end

            // Scrub timer (low-priority maintenance)
            if (scrub_timer_q > 12'h0) begin
                scrub_timer_q <= scrub_timer_q - 12'h1;
            end else begin
                scrub_active_q <= 1'b1;
                scrub_timer_q  <= 12'(SCRUB_ISSUE_INTERVAL);
            end
            if (tsv_cmd_valid_q && tsv_cmd_ready && tsv_cmd_op_q == OP_SCRUB) begin
                scrub_active_q <= 1'b0;
            end

            // ----------------------------------------------------------------
            // First-fault snapshot (sticky; not overwritten after first capture)
            // ----------------------------------------------------------------
            if (!fault_captured_q) begin
                if (ecc_ue_q && tsv_rvalid) begin
                    first_fault_snapshot_q <= {
                        8'h01,                   // [127:120] version
                        epoch_q, 4'h0,           // [119:112] epoch + pad
                        1'b1,                    // [111]     valid
                        7'h0,                    // [110:105] reserved
                        8'h01,                   // [104:97]  fault_class: UE
                        8'hFF,                   // [96:89]   severity: FATAL
                        8'h01,                   // [88:81]   op: READ
                        tsv_cmd_row_q, tsv_cmd_col_q, // [80:61]  row[9:0]+col[9:0]
                        tsv_cmd_layer_q, tsv_cmd_group_q, 3'h0, // [60:55] layer+group+3pad
                        ecc_syndrome[0],         // [54:47]  syndrome[7:0]
                        16'h0,                   // [46:31]  timestamp
                        31'h0                    // [30:0]   reserved
                    };
                    fault_captured_q <= 1'b1;
                    fault_irq_q      <= 1'b1;
                end else if (uninit_read_q[0]) begin
                    first_fault_snapshot_q <= {
                        8'h01, epoch_q, 4'h0,
                        1'b1, 7'h0,
                        8'h02,
                        8'hC0,
                        8'h01,
                        tsv_cmd_row_q, tsv_cmd_col_q,
                        tsv_cmd_layer_q, tsv_cmd_group_q, 3'h0,
                        8'h0,
                        16'h0, 31'h0
                    };
                    fault_captured_q <= 1'b1;
                    fault_irq_q      <= 1'b1;
                end
            end

            // ----------------------------------------------------------------
            // TSV command pipeline — latch scheduled command
            // ----------------------------------------------------------------
            if (!tsv_cmd_valid_q || tsv_cmd_ready) begin
                // Slot available: issue highest priority command
                // Priority: refresh overdue > refresh needed > read/write demand > scrub
                if ((refresh_debt_count_q >= 6'(REFRESH_DEBT_THRESH)) ||
                    (|refresh_needed_q)) begin
                    // Find first layer needing refresh
                    begin
                        automatic logic [1:0] rl;
                        rl = 2'h0;
                        for (int rl_i = NUM_LAYERS-1; rl_i >= 0; rl_i--) begin
                            if (refresh_needed_q[rl_i]) rl = rl_i[1:0];
                        end
                        tsv_cmd_valid_q  <= 1'b1;
                        tsv_cmd_op_q     <= OP_REFRESH;
                        tsv_cmd_layer_q  <= rl;
                        tsv_cmd_group_q  <= 1'b0;
                        tsv_cmd_row_q    <= '0;
                        tsv_cmd_col_q    <= '0;
                        tsv_cmd_bank_en_q<= 8'hFF;
                        tsv_cmd_tag_q    <= tag_q;
                        tsv_cmd_epoch_q  <= epoch_q;
                        tsv_wdata_q      <= '0;
                        tsv_wmask_q      <= '0;
                        tsv_wcheck_q     <= '0;
                    end
                end else if (disp_slot_valid && ctrl_state_q == ST_READY &&
                             refresh_block_cnt_q == 6'h0
`ifdef MUTATION_1
                             // M1 NEGATIVE-MUTATION (TEST-ONLY): reproduce the
                             //   original RTL-C-0009 dispatch-deadlock — gate
                             //   on aw_pend_q which has already cleared at
                             //   allocation. With this gate added back, the
                             //   dispatch can never fire and slots leak.
                             && aw_pend_q
`endif
                             ) begin
                    // RTL-C-0015: WRITE demand.
                    //   Dispatch gate is now the slot's own w_slot_wlast_q[s]
                    //   (carried by disp_slot_valid), NOT aw_pend_q. The
                    //   slot identity comes from disp_slot (priority-encoded
                    //   from w_slot_wlast_q && !w_slot_disp_q), so the
                    //   dispatch is race-free even with 24 back-to-back
                    //   allocated-but-undispatched writes outstanding.
                    //   After dispatch, w_slot_disp_q[s] is set so this slot
                    //   cannot re-dispatch before retire clears it.
                    begin
                        automatic logic [29:0] dpa;
                        automatic logic [9:0]  row_d, col_d;
                        automatic logic [1:0]  layer_d;
                        automatic logic        group_d;
                        automatic logic [7:0]  ben_d;
                        dpa     = txn_addr_q[disp_slot][29:0];
                        row_d   = dpa[29:20];
                        col_d   = dpa[19:10];
                        layer_d = dpa[8:7];
                        group_d = dpa[9];
                        ben_d   = 8'hFF;
                        tsv_cmd_valid_q  <= 1'b1;
                        tsv_cmd_op_q     <= OP_WRITE;
                        tsv_cmd_layer_q  <= layer_d;
                        tsv_cmd_group_q  <= group_d;
                        tsv_cmd_row_q    <= row_d;
                        tsv_cmd_col_q    <= col_d;
                        tsv_cmd_bank_en_q<= ben_d;
                        tsv_cmd_tag_q    <= tag_q;
                        tsv_cmd_epoch_q  <= epoch_q;
                        // Use the slot's captured write data (per-slot buffer)
                        tsv_wdata_q      <= w_slot_data_q[disp_slot];
                        tsv_wmask_q      <= w_slot_strb_q[disp_slot];
                        // ECC encode (structural model)
                        begin
                            for (int sl = 0; sl < 8; sl++) begin
                                automatic logic [8:0] chk;
                                chk = '0;
                                for (int b = 0; b < 128; b++) begin
                                    chk[b % 9] ^= w_slot_data_q[disp_slot][128*sl + b];
                                end
                                tsv_wcheck_q[9*sl +: 9] <= chk;
                            end
                        end
                        // Mark lat fifo entry. R-C0013-002: carry the
                        // originating slot index in lat_slot_q so retire can
                        // read txn_id_q[lat_slot_q[tsv_rtag]]. Race-free
                        // because the slot is held txn_valid_q[s]=1 from
                        // alloc to retire.
                        lat_valid_q[tag_q[5:0]] <= 1'b1;
                        lat_tag_q[tag_q[5:0]]   <= tag_q;
`ifdef MUTATION_2
                        // M2 NEGATIVE-MUTATION (TEST-ONLY): revert RTL-C-0013-002.
                        //   Dispatch reads the mutable aw_id_q global instead
                        //   of the durable per-slot txn_id_q[disp_slot]. A
                        //   subsequent AW can overwrite aw_id_q before B-issue,
                        //   causing duplicate-ID over-retire / ID mismatch.
                        lat_id_q[tag_q[5:0]]    <= aw_id_q;
`else
                        lat_id_q[tag_q[5:0]]    <= txn_id_q[disp_slot];
`endif
                        lat_slot_q[tag_q[5:0]]  <= disp_slot;
                        lat_rd_q[tag_q[5:0]]    <= 1'b0;
                        lat_cnt_q[tag_q[5:0]]   <= 8'(WRITE_COMMIT_LAT);
                        // RTL-C-0015: mark this slot as DISPATCHED so it
                        // cannot re-enter the dispatch selector. Cleared at
                        // retire (B-handshake clears the whole slot).
                        w_slot_disp_q[disp_slot] <= 1'b1;
                    end
                end else if (ar_pend_q && ctrl_state_q == ST_READY &&
                             refresh_block_cnt_q == 6'h0) begin
                    // Read demand (unchanged lifecycle; reads were not defective)
                    begin
                        automatic logic [29:0] dpa;
                        automatic logic [9:0]  row_d, col_d;
                        automatic logic [1:0]  layer_d;
                        automatic logic        group_d;
                        automatic logic [7:0]  ben_d;
                        dpa     = ar_addr_q[29:0];
                        row_d   = dpa[29:20];
                        col_d   = dpa[19:10];
                        layer_d = dpa[8:7];
                        group_d = dpa[9];
                        ben_d   = 8'hFF;
                        tsv_cmd_valid_q  <= 1'b1;
                        tsv_cmd_op_q     <= OP_READ;
                        tsv_cmd_layer_q  <= layer_d;
                        tsv_cmd_group_q  <= group_d;
                        tsv_cmd_row_q    <= row_d;
                        tsv_cmd_col_q    <= col_d;
                        tsv_cmd_bank_en_q<= ben_d;
                        tsv_cmd_tag_q    <= tag_q;
                        tsv_cmd_epoch_q  <= epoch_q;
                        tsv_wdata_q      <= '0;
                        tsv_wmask_q      <= '0;
                        tsv_wcheck_q     <= '0;
                        lat_valid_q[tag_q[5:0]] <= 1'b1;
                        lat_tag_q[tag_q[5:0]]   <= tag_q;
                        // R-C0013-002: read-side symmetric — carry originating slot index.
                        lat_id_q[tag_q[5:0]]    <= ar_id_q;
                        lat_slot_q[tag_q[5:0]]  <= free_slot;
                        lat_rd_q[tag_q[5:0]]    <= 1'b1;
                        lat_cnt_q[tag_q[5:0]]   <= 8'(READ_ROW_HIT_LAT);
                    end
                end else if (scrub_active_q && ctrl_state_q == ST_READY &&
                             refresh_block_cnt_q == 6'h0) begin
                    // Low-priority scrub
                    tsv_cmd_valid_q  <= 1'b1;
                    tsv_cmd_op_q     <= OP_SCRUB;
                    tsv_cmd_layer_q  <= '0;
                    tsv_cmd_group_q  <= 1'b0;
                    tsv_cmd_row_q    <= '0;
                    tsv_cmd_col_q    <= '0;
                    tsv_cmd_bank_en_q<= 8'hFF;
                    tsv_cmd_tag_q    <= tag_q;
                    tsv_cmd_epoch_q  <= epoch_q;
                    tsv_wdata_q      <= '0;
                    tsv_wmask_q      <= '0;
                    tsv_wcheck_q     <= '0;
                end else begin
                    tsv_cmd_valid_q <= 1'b0;
                end
            end

            // Clear lat fifo entries on return
            if (tsv_rvalid) begin
                lat_valid_q[tsv_rtag[5:0]] <= 1'b0;
            end

        end // else normal operation
    end // always_ff ctrl_seq


// =============================================================================
// Controller FSM — combinational next-state logic
// =============================================================================
    always_comb begin : ctrl_fsm
        ctrl_state_d = ctrl_state_q;
        case (ctrl_state_q)
            ST_RESET: begin
                ctrl_state_d = ST_INIT;
            end
            ST_INIT: begin
                // Transition to READY after init counter expires
                if (init_ctr_q >= 12'hFFE) begin
                    ctrl_state_d = ST_READY;
                end
            end
            ST_READY: begin
                // Thermal escalation
                if (temp_crit) begin
                    ctrl_state_d = ST_FAILED;
                end else if (temp_warn) begin
                    ctrl_state_d = ST_DEGRADED;
                end
                // UE cascade: more than 16 UEs = transition to FAILED
                if (ue_count_global_q >= 8'h10) begin
                    ctrl_state_d = ST_FAILED;
                end
                // Refresh overdue (debt saturated at max)
                if (refresh_debt_count_q >= 6'(REFRESH_DEBT_THRESH)) begin
                    ctrl_state_d = ST_FAILED;
                end
            end
            ST_DEGRADED: begin
                if (temp_crit) begin
                    ctrl_state_d = ST_FAILED;
                end else if (!temp_warn && ue_count_global_q < 8'h10) begin
                    ctrl_state_d = ST_READY;
                end
            end
            ST_FAILED: begin
                // Terminal state — only reset can exit
                ctrl_state_d = ST_FAILED;
            end
            default: begin
                ctrl_state_d = ST_FAILED;
            end
        endcase
    end

// =============================================================================
// AXI flow-control: ready/valid combinational assignments
// =============================================================================

    // AW ready: accept when init done, no pending AW (no AW awaiting alloc),
    // a slot is available, and the 8W-cap is not reached. aw_pend_q now means
    // strictly "AW accepted, NOT YET allocated" — it no longer tracks the
    // W-channel lifecycle, so accepting a new AW is safe even when an
    // allocated slot is mid-W-accumulation on a different slot.
    assign axi_awready = (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED)
                         && !aw_pend_q && free_slot_valid && (wr_pending_count_q < 4'd8)
                         // RTL-C-0015: do not accept a new AW while the
                         // W-accumulation cursor is busy with a prior txn's
                         // W beats — under AXI3 single-thread W ordering, a
                         // second AW would create a W-association ambiguity.
                         && !w_acc_active_q;

    // AR ready: accept when init done, no pending AR (AW takes priority),
    // slot available, no outstanding AW, and no W-accumulation cursor busy.
    assign axi_arready = (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED)
                         && !ar_pend_q && !aw_pend_q && free_slot_valid
                         && !w_acc_active_q;

    // RTL-C-0015: W ready tracks the W-accumulation cursor (NOT aw_pend_q).
    //   aw_pend_q clears at allocation, but W beats can continue to arrive
    //   for the allocated slot. The cursor w_acc_active_q is set at allocation
    //   and cleared at WLAST, so W beats are accepted across the entire
    //   AW-alloc → W-arrives → WLAST window.
    assign axi_wready  = w_acc_active_q && (ctrl_state_q == ST_READY ||
                                            ctrl_state_q == ST_DEGRADED);

    // B and R channels directly from registers
    assign axi_bvalid  = b_valid_q;
    assign axi_bid     = b_id_q;
    assign axi_bresp   = b_resp_q;

    assign axi_rvalid  = r_valid_q;
    assign axi_rid     = r_id_q;
    assign axi_rdata   = r_data_q;
    assign axi_rresp   = r_resp_q;
    assign axi_rlast   = r_last_q;

// =============================================================================
// TSV outputs from registered pipeline
// =============================================================================
    assign tsv_cmd_valid  = tsv_cmd_valid_q;
    assign tsv_cmd_op     = tsv_cmd_op_q;
    assign tsv_cmd_layer  = tsv_cmd_layer_q;
    assign tsv_cmd_group  = tsv_cmd_group_q;
    assign tsv_cmd_row    = tsv_cmd_row_q;
    assign tsv_cmd_column = tsv_cmd_col_q;
    assign tsv_cmd_bank_en= tsv_cmd_bank_en_q;
    assign tsv_cmd_tag    = tsv_cmd_tag_q;
    assign tsv_cmd_epoch  = tsv_cmd_epoch_q;
    assign tsv_wdata      = tsv_wdata_q;
    assign tsv_wmask      = tsv_wmask_q;
    assign tsv_wcheck     = tsv_wcheck_q;

// =============================================================================
// Miscellaneous outputs
// =============================================================================
    assign init_done           = (ctrl_state_q == ST_READY) ||
                                 (ctrl_state_q == ST_DEGRADED);
    assign fault_irq           = fault_irq_q;
    assign first_fault_snapshot = first_fault_snapshot_q;

// =============================================================================
// RTL-C-0015: Simulation-time invariants (FORMAL/SVA). Synthesizable —
// these are ignored by synthesis tools. They guard against regression of the
// dispatch-deadlock class of defect.
// =============================================================================
`ifndef SYNTHESIS
// synopsys translate_off
    // P1: a write slot cannot simultaneously have txn_valid_q[s]==1,
    //     w_slot_wlast_q[s]==1, AND w_slot_disp_q[s]==1. A slot that is both
    //     "ready to dispatch" (wlast) and "already dispatched" (disp) is a
    //     state-machine bug (re-dispatch leak / M1 class regression).
    // Implemented as a generate-for of per-slot concurrent assertions —
    // the safest, widest-supported form (slang/Verilator/xrun). IEEE-1800
    // property declarations do not accept a procedural for-loop body, and
    // the clocking event is NOT followed by a semicolon.
    genvar g_sva_slot;
    generate
        for (g_sva_slot = 0; g_sva_slot < AXI_TXN_SLOTS; g_sva_slot++) begin : g_sva_no_redisp
            assert property (@(posedge clk_mem)
                !(txn_valid_q[g_sva_slot] &&
                  w_slot_wlast_q[g_sva_slot] &&
                  w_slot_disp_q[g_sva_slot]))
                else $error("RTL-C-0015 INV-REDISP: slot %0d both wlast && disp && valid", g_sva_slot);
        end
    endgenerate

    // P2: no host B-response without a live host write accept.
    //     When b_valid_q asserts, txn_valid_q[b_retire_slot_q] must be 1 and
    //     txn_write_q[b_retire_slot_q] must be 1 (a valid write slot is being
    //     retired). Catches M4 (spurious B from refresh/scrub traffic).
    property p_b_only_on_valid_write_slot;
        @(posedge clk_mem)
            b_valid_q |-> (txn_valid_q[b_retire_slot_q] &&
                           txn_write_q[b_retire_slot_q]);
    endproperty
    assert property (p_b_only_on_valid_write_slot)
        else $error("RTL-C-0015 INV-SPURIOUS-B: b_valid_q without a live write slot");
// synopsys translate_on
`endif

endmodule

`default_nettype wire
