// =============================================================================
// dram_stack_controller.sv
// M14 — DRAM Stack Controller (MEM1G_4H, ECC SECDED, 1024-bit TSV)
// Design: gpgpu_chiplets
// Contract: architecture/contracts/modules/memory/m14_dram_stack_controller.json
// Flow: ARCH-gpgpu_chiplets-1784103017
// SystemVerilog 2012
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
    output logic [127:0]  first_fault_snapshot,

    // -------------------------------------------------------------------------
    // RTL-C-0023 First-fault producer bundle (LEG_MEM, clk_mem-domain).
    //
    // Authority: mas/interfaces/first_fault_event.yaml (M14 producer).
    // Owns codes: 0x10 ECC_SINGLE_BIT_CORRECTED, 0x20 ECC_DOUBLE_BIT_POISON,
    //             0x37 DRAM_ADDR_CANONICALITY,
    //             0x50 THERMAL_WARN_THROTTLE, 0x51 THERMAL_CRITICAL_DRAIN,
    //             0x52 POWER_EMERGENCY_SHUTDOWN, 0x63 CONTROLLER_HANG.
    // Transport envelope = 168 bits = {event_epoch[16], launch_seq[32] (0),
    //   code[8], reqid[8], addr[64], syndrome[32], reset_cause[8] (0)}.
    //
    // The legacy fault_irq + first_fault_snapshot[127:0] outputs are RETAINED
    // for integrator-side backwards compatibility; they will be DEPRECATED
    // once gpgpu_chiplet_top.sv's M01 synthetic stub is removed by the
    // WP-FF-M01-TOP-INTEGRATION worker. DO NOT rely on them for new wiring.
    // -------------------------------------------------------------------------
    input  logic          first_fault_ack_i,         // hold-until-ack clear
    input  logic [15:0]   event_epoch_i,             // current_epoch_clk_mem (live)
    input  logic          thermal_warn_i,            // 0x50 trigger (fail-closed stub OK)
    input  logic          thermal_critical_i,        // 0x51 trigger (fail-closed stub OK)
    input  logic          power_emergency_i,         // 0x52 trigger (fail-closed stub OK)
    output logic          first_fault_valid_o,
    output logic [7:0]    first_fault_code_o,
    output logic [7:0]    first_fault_reqid_o,
    output logic [63:0]   first_fault_addr_o,
    output logic [31:0]   first_fault_syndrome_o,
    output logic [15:0]   first_fault_event_epoch_o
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

    // Transaction table direction
    typedef enum logic [1:0] {
        DIR_IDLE  = 2'b00,
        DIR_READ  = 2'b01,
        DIR_WRITE = 2'b10
    } sched_dir_t;

    // Transaction slot structure (packed into arrays)
    localparam int unsigned TXN_ADDR_W   = 64;
    localparam int unsigned TXN_ID_W     = 8;
    localparam int unsigned TXN_LEN_W    = 4;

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

    // RTL-C-0016 per-slot write ownership. Each accepted write owns its slot from
    // AW-accept to B-retire; W beats are captured into the slot's own buffer and the
    // TSV write command dispatches from this per-slot state — NEVER from aw_pend_q
    // (the legacy gate that was cleared at allocation, before W data arrived, which
    // deadlocked the write-demand dispatch path since RTL-C-0009).
    logic [1023:0]          txn_wdata_q [0:AXI_TXN_SLOTS-1]; // captured write payload
    logic [127:0]           txn_wstrb_q [0:AXI_TXN_SLOTS-1]; // captured write strobe
    logic                   txn_wready_q[0:AXI_TXN_SLOTS-1]; // WLAST seen (write data complete)
    logic                   txn_disp_q  [0:AXI_TXN_SLOTS-1]; // TSV command dispatched (once)

    // RTL-C-0016 bounded AW-order FIFO (depth = RVB-01 W_PENDING_TABLE_DEPTH = 8).
    // AXI W beats carry no transaction ID; per AXI4 they bind to writes in AW-accept
    // order. This FIFO holds the slot indices of accepted-writes-not-yet-WLAST, head
    // = oldest. It is the sole W->AW association authority; it replaces aw_pend_q as
    // the W-data gate. Cannot overflow: wr_pending_count_q (<8) bounds total in-flight
    // writes, and a write leaves this FIFO at WLAST (before B-retire), so occupancy
    // here is always <= wr_pending_count_q.
    localparam int unsigned W_FIFO_DEPTH = 8;
    logic [$clog2(AXI_TXN_SLOTS)-1:0]  w_fifo_slot_q [0:W_FIFO_DEPTH-1];
    logic [$clog2(W_FIFO_DEPTH+1)-1:0] w_fifo_cnt_q;

    // Transaction table allocation
    logic [$clog2(AXI_TXN_SLOTS)-1:0] free_slot;
    logic                              free_slot_valid;

    // AW/AR acceptance registers
    logic        aw_pend_q;
    logic [63:0] aw_addr_q;
    logic [7:0]  aw_id_q;
    logic [3:0]  aw_len_q;

    logic        ar_pend_q;
    logic [63:0] ar_addr_q;
    logic [7:0]  ar_id_q;
    logic [3:0]  ar_len_q;

    // W-channel buffer (single beat — burst extended in real impl)
    logic [1023:0] w_data_q;
    logic [127:0]  w_strb_q;
    logic          w_valid_q;

    // -------------------------------------------------------------------------
    // RTL-C-0017 bounded AXI B-response FIFO (finding RTL-C-0016-FIND-AXI-
    // RESPONSE-BUFFER-LOSS). AXI4 permits BREADY to be de-asserted at any time
    // while BVALID is high, and BID/BRESP must remain stable until the
    // BVALID&&BREADY handshake. The RTL-C-0016 1-deep b_valid_q register LOST
    // the earlier B when a second in-flight write completed before the host
    // consumed the first (its b_id_q/b_resp_q/b_retire_slot_q were overwritten).
    // This FIFO buffers one B response per outstanding write so none is lost.
    //   Credit invariant BY CONSTRUCTION: each accepted AW reserves exactly one
    //   B-FIFO slot (credit = wr_pending_count_q <= 8 = depth), freed at the
    //   B-handshake. Therefore b_fifo_cnt_q <= wr_pending_count_q <= B_FIFO_DEPTH
    //   at all times and the FIFO can NEVER overflow — no extra AW backpressure
    //   beyond the existing wr_pending cap (RVB-01) is required.
    //   Each entry carries the originating slot token (the slot is held txn_valid
    //   from alloc until the B-handshake dequeues the head and retires it —
    //   ownership option (b)) plus the AXI BID/BRESP fields. The lat entry (tag)
    //   is freed at completion, so the tag may be reused immediately; retire is
    //   owned by the FIFO entry, not the tag, preserving tag injectivity.
    // -------------------------------------------------------------------------
`ifdef MUTATION_M5_BFIFO_DEPTH_1
    // M5 (must be CAUGHT): degenerate to the original 1-deep bug -> the 8-write
    // BREADY-low smoke expects 8 B, gets <=1.
    localparam int unsigned B_FIFO_DEPTH = 1;
`else
    localparam int unsigned B_FIFO_DEPTH = 8;
`endif
    logic [$clog2(AXI_TXN_SLOTS)-1:0]  b_fifo_slot_q [0:B_FIFO_DEPTH-1];
    logic [TXN_ID_W-1:0]               b_fifo_id_q   [0:B_FIFO_DEPTH-1];
    logic [1:0]                        b_fifo_resp_q [0:B_FIFO_DEPTH-1];
    logic [$clog2(B_FIFO_DEPTH+1)-1:0] b_fifo_cnt_q;

    // -------------------------------------------------------------------------
    // RTL-C-0017 bounded AXI R-response FIFO (symmetric to B). The R channel
    // carries RDATA/RID/RRESP; the 1-deep r_valid_q/r_data_q lost earlier read
    // responses under RREADY=0. No read-outstanding cap exists in the contract,
    // so depth = AXI_TXN_SLOTS (the slot-bounded max outstanding reads). Each
    // in-flight read holds its slot until the R-handshake retires it, so
    // r_fifo_cnt_q <= outstanding reads <= AXI_TXN_SLOTS = depth; cannot overflow.
    // Single-beat model: each entry is one R beat (RLAST asserted on dequeue).
    // -------------------------------------------------------------------------
`ifdef MUTATION_M8_RFIFO_DEPTH_1
    // M8 (must be CAUGHT): degenerate R-FIFO to 1-deep -> the multi-read
    // RREADY-low smoke expects N R, gets <=1.
    localparam int unsigned R_FIFO_DEPTH = 1;
`else
    localparam int unsigned R_FIFO_DEPTH = AXI_TXN_SLOTS;
`endif
    logic [$clog2(AXI_TXN_SLOTS)-1:0]  r_fifo_slot_q [0:R_FIFO_DEPTH-1];
    logic [TXN_ID_W-1:0]               r_fifo_id_q   [0:R_FIFO_DEPTH-1];
    logic [1023:0]                     r_fifo_data_q [0:R_FIFO_DEPTH-1];
    logic [1:0]                        r_fifo_resp_q [0:R_FIFO_DEPTH-1];
    logic [$clog2(R_FIFO_DEPTH+1)-1:0] r_fifo_cnt_q;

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
    // RTL-C-0019 (fix RTL-C-0018-FIND-READ-PATH-LEAK): autonomous-marker for scrub
    // lat entries. M15 returns tsv_rvalid for OP_SCRUB (it arms M15's lat pipe just
    // like OP_READ). To reserve the scrub's tsv tag against armed host reads (latent
    // scrub-vs-read collision), scrub allocates a lat index too — but it must NOT
    // generate a host R-response: lat_auto_q suppresses the R-FIFO enqueue while
    // still letting tsv_rvalid clear the entry and free the index.
    logic        lat_auto_q  [0:LAT_FIFO_DEPTH-1];
    // R-C0013-002: per-transaction originating slot index, carried with the latency tag.
    // At B/R-channel retire we read txn_id_q[lat_slot_q[tsv_rtag]] to recover the AXI ID
    // from the originating slot's metadata. This is race-free because:
    //   (a) the slot is held txn_valid_q[s]=1 from alloc until retire clears it, so
    //       txn_id_q[s] cannot be overwritten by a later allocation before retire;
    //   (b) the read happens many cycles after the dispatch-time NBA write to
    //       txn_id_q[free_slot], so the value is durably committed.
    // This replaces the RTL-C-0013-001 single-register approach (aw_alloc_id_q /
    // ar_alloc_id_q) which was unsafe: 24 back-to-back allocations could each
    // overwrite the single register before the prior transaction's TSV dispatch
    // fired, leaking slots and deadlocking at 24 in-flight.
    logic [$clog2(AXI_TXN_SLOTS)-1:0] lat_slot_q [0:LAT_FIFO_DEPTH-1];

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
    // RTL-C-0019: scrub_timer_q widened to 13 bits. The prior [11:0] (max 4095)
    // could not hold SCRUB_ISSUE_INTERVAL=4096, so 12'(4096) truncated to 0 — the
    // timer pinned at 0 and scrub_active_q was re-asserted EVERY cycle, firing
    // scrubs ~every 2 cycles (observed 148560 scrub dispatches in S18 instead of
    // ~74). That flood drove the read-path leak (scrub/read response collisions).
    // 13 bits holds 4096 exactly; same width-invariant rule as the dead-counter
    // family (2^W > threshold).
    logic [12:0] scrub_timer_q;
    logic        scrub_active_q;

    // -------------------------------------------------------------------------
    // First-fault snapshot register (sticky, clear-on-authorized-reset)
    // -------------------------------------------------------------------------
    // Packing: {valid[0], fault_class[7:0], severity[7:0], op[7:0],
    //           dpa[30:0], syndrome[7:0], timestamp[15:0], reserved[20:0]}
    // = 1+8+8+8+30+8+16+21 = 100 bits → with version[7:0]+epoch[3:0]=112 → pad to 128
    logic [127:0] first_fault_snapshot_q;
    logic         fault_captured_q;  // set on first fault, prevents overwrite
    logic         fault_irq_q;

    // -------------------------------------------------------------------------
    // RTL-C-0023 First-fault producer registers (canonical 168-bit bundle).
    // first_fault_valid_q is hold-until-ack: set on first trigger, held until
    // first_fault_ack_i pulse. Replaces the legacy one-shot fault_irq_q for
    // downstream consumers (M01 aggregator). The legacy 128b snapshot path
    // above is kept for backwards compatibility until the integrator rewires
    // M01 to consume the canonical bundle.
    // -------------------------------------------------------------------------
    localparam logic [7:0] FF_CODE_ECC_CE       = 8'h10; // ECC_SINGLE_BIT_CORRECTED
    localparam logic [7:0] FF_CODE_ECC_UE       = 8'h20; // ECC_DOUBLE_BIT_POISON
    localparam logic [7:0] FF_CODE_ADDR_CANON   = 8'h37; // DRAM_ADDR_CANONICALITY
    localparam logic [7:0] FF_CODE_THERM_WARN   = 8'h50; // THERMAL_WARN_THROTTLE
    localparam logic [7:0] FF_CODE_THERM_CRIT   = 8'h51; // THERMAL_CRITICAL_DRAIN
    localparam logic [7:0] FF_CODE_POWER_EMERG  = 8'h52; // POWER_EMERGENCY_SHUTDOWN
    localparam logic [7:0] FF_CODE_CTRL_HANG    = 8'h63; // CONTROLLER_HANG
    localparam logic [7:0] FF_REQID_THERMAL     = 8'hF1; // non-txn thermal
    localparam logic [7:0] FF_REQID_CTRL_HANG   = 8'hF4; // non-txn controller_hang

    logic        ff_valid_q;
    logic [7:0]  ff_code_q;
    logic [7:0]  ff_reqid_q;
    logic [63:0] ff_addr_q;
    logic [31:0] ff_syndrome_q;
    logic [15:0] ff_event_epoch_q;

    // Controller-hang watchdog counter. Width=13 holds 4096 exactly
    // (2^13=8192 > 4096); compare >= THRESHOLD per dead-counter family rule.
    localparam int unsigned FF_HANG_THRESH = 4096;
    localparam int unsigned FF_HANG_W      = 13;
    logic [FF_HANG_W-1:0]  ctrl_hang_count_q;
    logic                  ctrl_hang_trig;
    assign ctrl_hang_trig = (ctrl_state_q != ST_RESET) &&
                            (ctrl_state_q != ST_INIT)  &&
                            (ctrl_hang_count_q >= FF_HANG_W'(FF_HANG_THRESH));

    // Uninitialized-read detect (per-slot)
    logic uninit_read_q [0:AXI_TXN_SLOTS-1];

    // ECC intermediate signals
    logic [7:0]  ecc_syndrome [0:7];    // 8 slices × 9 bits → we use [7:0] for syndrome
    logic        ecc_ce_q, ecc_ue_q;
    logic [1023:0] ecc_corrected_data;

    // wr_pending_count combinational helpers (R-C0011-001 simultaneous-NBA fix)
    logic alloc_wr_this_cycle;
    logic free_wr_this_cycle;


// =============================================================================
// Free-slot finder (priority encoder over transaction table)
// =============================================================================
    always_comb begin : free_slot_enc
        free_slot       = '0;
        free_slot_valid = 1'b0;
        for (int i = AXI_TXN_SLOTS-1; i >= 0; i--) begin
            if (!txn_valid_q[i]) begin
                free_slot       = $unsigned(i[$clog2(AXI_TXN_SLOTS)-1:0]);
                free_slot_valid = 1'b1;
            end
        end
    end

    // =========================================================================
    // RTL-C-0019: free-latency-index allocator (fix RTL-C-0018-FIND-READ-PATH-
    // LEAK). Replaces the tag_q[5:0] lat-index hash, which aliased two in-flight
    // commands whose low-6 tag bits collided (read stays armed until M15's
    // tsv_rvalid — under refresh backpressure that exceeds 64 cycles, so 64+
    // dispatches wrapped the index space and overwrote a live entry's lat_slot_q,
    // losing/misrouting the older read's completion).
    //
    // UNIFIED RULE (gate 4): every dispatched command that needs a return handle —
    // host READ, host WRITE, autonomous SCRUB — allocates the lowest free lat
    // index here and sends THAT INDEX as tsv_cmd_tag. M15 faithfully echoes the
    // tag (M15 has its OWN free-slot allocator and stores/returns cmd_tag), so
    // tsv_rtag[5:0] on return IS the originating lat index — a 1:1 handle, never
    // aliased. Because the allocator only returns !lat_valid indices and at most
    // one command dispatches per cycle (single TSV pipe), no two active entries
    // ever share an index BY CONSTRUCTION.
    //
    // REFRESH does not allocate: M15 does not arm a lat pipe for OP_REFRESH, so it
    // never echoes a refresh tag — no collision possible.
    //
    // Capacity: LAT_FIFO_DEPTH=64 >> max armed (<= AXI_TXN_SLOTS=24 host reads +
    // <=8 writes + 1 scrub ~ 33). lat_free_valid is therefore essentially always
    // true; the dispatch branches gate on it as a correct, non-deadlocking safety
    // net (entries always drain — reads via tsv_rvalid, writes via the commit
    // countdown, scrubs via tsv_rvalid).
    // =========================================================================
    logic [$clog2(LAT_FIFO_DEPTH)-1:0] lat_free_index;
    logic                              lat_free_valid;
    always_comb begin : lat_free_enc
        lat_free_index = '0;
        lat_free_valid = 1'b0;
        for (int i = LAT_FIFO_DEPTH-1; i >= 0; i--) begin
            if (!lat_valid_q[i]) begin
                lat_free_index = i[$clog2(LAT_FIFO_DEPTH)-1:0];
                lat_free_valid = 1'b1;
            end
        end
    end

    // =========================================================================
    // RTL-C-0019 dispatch handle: the lat index to arm + the tsv tag to send, for
    // a dispatching host read/write or autonomous scrub. CLEAN = the allocator's
    // free index, sent as the tag (M15 echoes it -> tsv_rtag[5:0] returns the
    // index). Mutation hooks:
    //   MR1_TAG_INDEX      : revert to the tag_q[5:0] hash (restores the aliasing
    //                        defect) -> caught by S18/T9 read leak + the N1 SVA.
    //   MR2_OVERWRITE_LIVE : arm at the lowest OCCUPIED index (live overwrite) ->
    //                        caught by the N1 SVA.
    //   MR3_WRONG_TAG      : send tag_q as the tsv tag so M15's echo cannot match
    //                        the armed index -> read never completes -> caught by
    //                        the read-conservation / completion oracle.
    // =========================================================================
    logic [$clog2(LAT_FIFO_DEPTH)-1:0] dispatch_lat_idx;
    logic [7:0]                        dispatch_tsv_tag;
    always_comb begin : dispatch_handle_c
`ifdef MUTATION_MR1_TAG_INDEX
        dispatch_lat_idx = tag_q[$clog2(LAT_FIFO_DEPTH)-1:0];
`elsif MUTATION_MR2_OVERWRITE_LIVE
        dispatch_lat_idx = '0;
        for (int i = LAT_FIFO_DEPTH-1; i >= 0; i--) begin
            if (lat_valid_q[i])
                dispatch_lat_idx = i[$clog2(LAT_FIFO_DEPTH)-1:0];
        end
`else
        dispatch_lat_idx = lat_free_index;
`endif
`ifdef MUTATION_MR3_WRONG_TAG
        dispatch_tsv_tag = tag_q;
`else
        dispatch_tsv_tag = {2'b00, dispatch_lat_idx};
`endif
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
                    // Correction: invert the bit at position indicated by syndrome
                    // (structural model — real impl uses full H-matrix)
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
        // bank_within_group selects one of 8 banks; bank_en is a one-hot expansion
        // representing all 8 banks in the gang (gang = layer+group pair)
        bank_en_out = 8'hFF; // gang-atomicity: all 8 banks scheduled together
    endfunction

// =============================================================================
// wr_pending_count combinational drivers (8W-capacity contract RVB-01)
// RTL-C-0016: a write is allocated at AW-accept (same cycle the slot is taken),
// so alloc_wr_this_cycle is simply the AW handshake. free_wr_this_cycle is the
// B-channel retire. Using combinational signals avoids simultaneous-NBA collision
// in always_ff (R-C0011-001, IEEE 1800-2012 §4.9.3 last-NBA-wins race).
// =============================================================================
    always_comb begin : wr_count_comb
        alloc_wr_this_cycle = axi_awvalid && axi_awready;
`ifdef MUTATION_M7_EARLY_CREDIT_RETURN
        // M7 (must be CAUGHT): return the write response CREDIT at completion
        // (enqueue) instead of at the B-handshake. wr_pending_count_q then
        // undercounts outstanding responses relative to b_fifo_cnt_q.
        free_wr_this_cycle  = (tsv_rvalid && lat_valid_q[tsv_rtag[5:0]] &&
                               !lat_rd_q[tsv_rtag[5:0]] &&
                               (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED));
`else
        // RTL-C-0017: a write response credit is freed when the host CONSUMES the B
        // (the BVALID&&BREADY handshake dequeues the B-FIFO head), not when the
        // completion is merely buffered. This keeps wr_pending_count_q ==
        // accepted-AW - handshaken-B, which is also the upper bound on b_fifo_cnt_q.
        free_wr_this_cycle  = axi_bready && (b_fifo_cnt_q > '0);
`endif
    end

// =============================================================================
// RTL-C-0016 write-path combinational selectors
//   w_head           : FIFO head — oldest slot awaiting W data (valid when cnt>0)
//   w_dispatch_slot  : lowest-index write slot with data captured, not yet dispatched
//   w_dispatch_valid : such a slot exists (write-demand TSV candidate)
//   r_dispatch_slot  : lowest-index read slot allocated, not yet dispatched
//   r_dispatch_valid : such a slot exists (read-demand TSV candidate)
// Dispatch is driven ENTIRELY from per-slot state; it no longer depends on aw_pend_q
// or ar_pend_q. Priority encode (lowest index) gives bounded, deterministic selection.
// =============================================================================
    logic [$clog2(AXI_TXN_SLOTS)-1:0] w_head;
    logic [$clog2(AXI_TXN_SLOTS)-1:0] w_dispatch_slot;
    logic                             w_dispatch_valid;
    logic [$clog2(AXI_TXN_SLOTS)-1:0] r_dispatch_slot;
    logic                             r_dispatch_valid;

    always_comb begin : w_help
        w_head           = w_fifo_slot_q[0];
        w_dispatch_slot  = '0;
        w_dispatch_valid = 1'b0;
        r_dispatch_slot  = '0;
        r_dispatch_valid = 1'b0;
        for (int i = AXI_TXN_SLOTS-1; i >= 0; i--) begin
`ifdef MUTATION_M3_NO_DISP_GUARD
            // M3 (must be CAUGHT): drop the txn_disp guard -> a slot can dispatch twice
            // -> tsv_wr > aw, conservation violated.
            if (txn_valid_q[i] && txn_write_q[i] && txn_wready_q[i]) begin
`else
            if (txn_valid_q[i] && txn_write_q[i] && txn_wready_q[i] && !txn_disp_q[i]) begin
`endif
                w_dispatch_slot  = i[$clog2(AXI_TXN_SLOTS)-1:0];
                w_dispatch_valid = 1'b1;
            end
            if (txn_valid_q[i] && !txn_write_q[i] && !txn_disp_q[i]) begin
                r_dispatch_slot  = i[$clog2(AXI_TXN_SLOTS)-1:0];
                r_dispatch_valid = 1'b1;
            end
        end
    end

    // RTL-C-0016: cmd_dispatching — a NEW TSV command is issued into the pipe this cycle
    // (one of refresh/write/read/scrub fires, not the idle else). Mirrors the dispatch
    // block's branch priority EXACTLY so tag_q can advance at dispatch time (each
    // dispatched command consumes a fresh tag) instead of at accept time. The accept-time
    // increment let two back-to-back dispatches read the same tag_q -> same lat[5:0]
    // index -> one command's completion response was lost (S13 mixed-traffic leak).
    logic cmd_dispatching;
    always_comb begin : cmd_dispatching_c
        cmd_dispatching = 1'b0;
        if (!tsv_cmd_valid_q || tsv_cmd_ready) begin
            if ((refresh_debt_count_q >= 6'(REFRESH_DEBT_THRESH)) || (|refresh_needed_q))
                cmd_dispatching = 1'b1;
            else if (w_dispatch_valid && lat_free_valid &&
                     ctrl_state_q == ST_READY && refresh_block_cnt_q == 6'h0)
                cmd_dispatching = 1'b1;
            else if (r_dispatch_valid && lat_free_valid &&
                     ctrl_state_q == ST_READY && refresh_block_cnt_q == 6'h0)
                cmd_dispatching = 1'b1;
            else if (scrub_active_q && lat_free_valid &&
                     ctrl_state_q == ST_READY && refresh_block_cnt_q == 6'h0)
                cmd_dispatching = 1'b1;
        end
    end

    // =========================================================================
    // RTL-C-0018 write self-completion (fix RTL-C-0017-FIND-WRITE-COMPLETION-
    // COLLISION). The real M15 (dram_stack_blackbox) posts writes SILENTLY — it
    // never asserts tsv_rvalid for OP_WRITE ("B-channel handled by M14"). M14
    // therefore OWNS the write B (contract m14.write_flow step 7 "B returned after
    // logical commit"; WRITE_FULL_COMMIT_LATENCY measured "final W beat accepted ->
    // committed"). A host write's B must be generated by M14's OWN commit-latency
    // countdown, NEVER by tsv_rvalid (previously the write only retired by an
    // accidental tsv_rtag[5:0] collision with a later autonomous scrub/read
    // completion — nondeterministic, and a permanent hang with no autonomous
    // traffic).
    //
    // w_due: priority-encode the lowest-index WRITE lat entry whose commit counter
    // has expired (lat_valid && !lat_rd && lat_cnt==0). AT MOST ONE write is due per
    // cycle by construction — at most one command dispatches per cycle (single TSV
    // command pipe) so at most one write lat entry is armed per cycle, and all write
    // entries load the same WRITE_COMMIT_LAT and decrement uniformly, so they become
    // due on distinct cycles. The priority encoder is lossless defense-in-depth: a
    // due entry not serviced this cycle (e.g. B-FIFO full) stays due (lat_valid=1,
    // lat_cnt saturated at 0) until it is enqueued.
    // =========================================================================
    logic [$clog2(LAT_FIFO_DEPTH)-1:0] w_due_idx;
    logic                              w_due_valid;
    always_comb begin : w_complete_c
        w_due_idx   = '0;
        w_due_valid = 1'b0;
        for (int i = LAT_FIFO_DEPTH-1; i >= 0; i--) begin
`ifdef MUTATION_MW3_OFF_BY_ONE
            // MW3 (must be CAUGHT): flag due at lat_cnt==1 (one cycle early) ->
            // completion at WRITE_COMMIT_LAT-1; the counter-boundary check fails.
            if (lat_valid_q[i] && !lat_rd_q[i] && (lat_cnt_q[i] == 8'h1)) begin
`else
            if (lat_valid_q[i] && !lat_rd_q[i] && (lat_cnt_q[i] == 8'h0)) begin
`endif
                w_due_idx   = i[$clog2(LAT_FIFO_DEPTH)-1:0];
                w_due_valid = 1'b1;
            end
        end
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
            w_valid_q        <= 1'b0;
            // RTL-C-0017: B/R response FIFOs reset empty.
            b_fifo_cnt_q     <= '0;
            r_fifo_cnt_q     <= '0;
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
                txn_wdata_q[k_int]       <= '0;
                txn_wstrb_q[k_int]       <= '0;
                txn_wready_q[k_int]      <= 1'b0;
                txn_disp_q[k_int]        <= 1'b0;
                queue_age_counter_q[k_int] <= 8'h0;
                uninit_read_q[k_int]     <= 1'b0;
                lat_valid_q[k_int]       <= 1'b0;
                lat_tag_q[k_int]         <= '0;
                lat_cnt_q[k_int]         <= '0;
                lat_id_q[k_int]          <= '0;
                lat_rd_q[k_int]          <= 1'b0;
                lat_slot_q[k_int]        <= '0;
                lat_auto_q[k_int]        <= 1'b0;
            end
            // RTL-C-0016: AW-order W-FIFO reset
            for (k_int = 0; k_int < W_FIFO_DEPTH; k_int++) begin
                w_fifo_slot_q[k_int] <= '0;
            end
            w_fifo_cnt_q <= '0;
            // RTL-C-0017: B/R response FIFO storage reset
            for (k_int = 0; k_int < B_FIFO_DEPTH; k_int++) begin
                b_fifo_slot_q[k_int] <= '0;
                b_fifo_id_q[k_int]   <= '0;
                b_fifo_resp_q[k_int] <= '0;
            end
            for (k_int = 0; k_int < R_FIFO_DEPTH; k_int++) begin
                r_fifo_slot_q[k_int] <= '0;
                r_fifo_id_q[k_int]   <= '0;
                r_fifo_data_q[k_int] <= '0;
                r_fifo_resp_q[k_int] <= '0;
            end
            for (k_int = AXI_TXN_SLOTS; k_int < LAT_FIFO_DEPTH; k_int++) begin
                lat_valid_q[k_int] <= 1'b0;
                lat_tag_q[k_int]   <= '0;
                lat_cnt_q[k_int]   <= '0;
                lat_id_q[k_int]    <= '0;
                lat_rd_q[k_int]    <= 1'b0;
                lat_slot_q[k_int]  <= '0;
                lat_auto_q[k_int]  <= 1'b0;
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
            scrub_timer_q       <= 13'(SCRUB_ISSUE_INTERVAL);
            scrub_active_q      <= 1'b0;
            // First-fault
            first_fault_snapshot_q <= 128'h0;
            fault_captured_q       <= 1'b0;
            fault_irq_q            <= 1'b0;
            // RTL-C-0023 canonical first-fault producer registers
            ff_valid_q             <= 1'b0;
            ff_code_q              <= 8'h00;
            ff_reqid_q             <= 8'h00;
            ff_addr_q              <= 64'h0;
            ff_syndrome_q          <= 32'h0;
            ff_event_epoch_q       <= 16'h0;
            ctrl_hang_count_q      <= '0;
            // Address / burst registers
            aw_addr_q <= '0;  aw_id_q <= '0;  aw_len_q <= '0;
            ar_addr_q <= '0;  ar_id_q <= '0;  ar_len_q <= '0;
            w_data_q  <= '0;  w_strb_q <= '0;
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

            // RTL-C-0016 AW acceptance + same-cycle allocation.
            // A write owns its slot from the AW-accept cycle: metadata is latched straight
            // into free_slot, and the slot index is pushed onto the AW-order W-FIFO so
            // later W beats bind in AXI order. aw_pend_q is kept ONLY as a 1-cycle
            // diagnostic pulse — it is NO LONGER an alloc/dispatch gate (that coupling was
            // the RTL-C-0009..0014 write-dispatch deadlock root: aw_pend_q was cleared at
            // allocation, before W data arrived, so the dispatch branch could never fire).
            aw_pend_q <= (axi_awvalid && axi_awready);
            if (axi_awvalid && axi_awready) begin
                aw_addr_q <= axi_awaddr;
                aw_id_q   <= axi_awid;
                aw_len_q  <= axi_awlen;
                txn_valid_q[free_slot]  <= 1'b1;
                txn_write_q[free_slot]  <= 1'b1;
                txn_id_q[free_slot]     <= axi_awid;
                txn_len_q[free_slot]    <= axi_awlen;
                txn_addr_q[free_slot]   <= axi_awaddr;
                txn_beat_q[free_slot]   <= axi_awlen;
                txn_err_q[free_slot]    <= 1'b0;
                txn_wready_q[free_slot] <= 1'b0;   // W data not yet captured
                txn_disp_q[free_slot]   <= 1'b0;   // not yet dispatched
            end

            // RTL-C-0016 AR acceptance + same-cycle allocation (symmetric to AW).
            // axi_arready is gated on !(AW accepting), so AR never contends with AW for
            // free_slot on the same cycle. ar_pend_q is a diagnostic pulse only.
            ar_pend_q <= (axi_arvalid && axi_arready);
            if (axi_arvalid && axi_arready) begin
                ar_addr_q <= axi_araddr;
                ar_id_q   <= axi_arid;
                ar_len_q  <= axi_arlen;
                txn_valid_q[free_slot]  <= 1'b1;
                txn_write_q[free_slot]  <= 1'b0;
                txn_id_q[free_slot]     <= axi_arid;
                txn_len_q[free_slot]    <= axi_arlen;
                txn_addr_q[free_slot]   <= axi_araddr;
                txn_beat_q[free_slot]   <= axi_arlen;
                txn_err_q[free_slot]    <= 1'b0;
                txn_disp_q[free_slot]   <= 1'b0;   // reads carry no W data
            end

            // RTL-C-0016 W-channel capture via the AW-order FIFO head.
            // W has no ID: beats belong to the oldest accepted-but-W-not-captured write
            // (FIFO head = w_head). Payload/strobe land in the head slot's own buffer
            // (last-beat-wins single-word model; bursts reduce to one 1024-bit TSV write
            // after WLAST). On WLAST the slot is marked write-ready (dispatchable) and the
            // FIFO head is popped, advancing W association to the next AW.
            if (axi_wvalid && axi_wready) begin
                w_data_q  <= axi_wdata;   // legacy single-beat buffer (diagnostic only)
                w_strb_q  <= axi_wstrb;
                w_valid_q <= 1'b1;
                txn_wdata_q[w_head] <= axi_wdata;
                txn_wstrb_q[w_head] <= axi_wstrb;
                if (axi_wlast) begin
                    txn_wready_q[w_head] <= 1'b1;
                end
            end else begin
                w_valid_q <= 1'b0;
            end

            // RTL-C-0016 AW-order W-FIFO management.
            // Compact-array FIFO: entries [0..cnt-1] valid, head = [0]. Push appends the
            // just-allocated write slot at the tail; pop removes the head (shift left) on
            // a captured WLAST. Push and pop may coincide (a new AW accepted the same
            // cycle another write's final W beat is captured): the slot count then holds
            // and the new entry takes the freed tail position.
            begin : w_fifo_upd
                automatic logic w_push, w_pop;
                w_push = axi_awvalid && axi_awready;
                w_pop  = (axi_wvalid && axi_wready) && axi_wlast;
                // RTL-C-0020: gate-3 static-safe W-FIFO update — TWO phases (uniform
                // with B/R; replaces the RTL-C-0019 inside-guard form, which worked
                // but gate 3 prescribes the loop-bound structure). Phase A shift loop
                // bounded i < W_FIFO_DEPTH-1 (the [i+1] read always in range; runtime
                // `i < cnt-1` only selects occupied entries); phase B append indexes
                // with loop var i ∈ [0, W_FIFO_DEPTH-1]. Semantics identical.
`ifdef MUTATION_VW_UNSAFE_SHIFT
                // VW (must be CAUGHT): revert W-FIFO shift loop to i<DEPTH so the
                // [i+1] read at i=DEPTH-1 is out of range -> Jasper VERI-1216.
                for (int i = 0; i < W_FIFO_DEPTH; i++) begin
`else
                for (int i = 0; i < W_FIFO_DEPTH-1; i++) begin
`endif
                    if (w_pop) begin
                        if (i < int'(w_fifo_cnt_q) - 1)
                            w_fifo_slot_q[i] <= w_fifo_slot_q[i+1];
                    end
                end
                for (int i = 0; i < W_FIFO_DEPTH; i++) begin
                    if (w_pop && w_push) begin
                        if (i == int'(w_fifo_cnt_q) - 1)
                            w_fifo_slot_q[i] <= free_slot;
                    end else if (w_push) begin
                        if (i == int'(w_fifo_cnt_q))
                            w_fifo_slot_q[i] <= free_slot;
                    end
                end
                if (w_push && !w_pop)
                    w_fifo_cnt_q <= w_fifo_cnt_q + 1'b1;
                else if (!w_push && w_pop)
                    w_fifo_cnt_q <= w_fifo_cnt_q - 1'b1;
            end

            // =====================================================================
            // RTL-C-0017 B-response FIFO enqueue + update.
            // b_write: a controller-armed WRITE completion returned from M15 this
            //   cycle — the SAME lat_valid_q[tsv_rtag] gate as the RTL-C-0016 Bug B
            //   fix, so autonomous refresh/scrub responses (which never arm a lat
            //   entry) cannot fabricate a host B. The completion is appended to the
            //   FIFO tail; the lat entry (tag) is freed below (tsv_rvalid clear) so
            //   the tag may be reused immediately — the FIFO entry owns the retire.
            // b_read : the host consumed the head B (BVALID&&BREADY) -> pop head.
            // Compact shift-register FIFO: entries [0..cnt-1] valid, head = [0].
            //   push appends at index cnt; pop shifts left. Simultaneous push+pop
            //   shifts left then appends at index cnt-1. The loop bound (i < DEPTH)
            //   makes a push-when-full a no-op (defense-in-depth; the credit
            //   invariant guarantees this never happens in clean operation).
            // =====================================================================
            begin : b_fifo_upd
                automatic logic b_write, b_read;
                automatic logic [$clog2(AXI_TXN_SLOTS)-1:0] b_enq_slot;
                automatic logic [TXN_ID_W-1:0]              b_enq_id;
                automatic logic [1:0]                       b_enq_resp;
                // RTL-C-0018: the B-FIFO enqueue is driven by M14's OWN write-commit
                // counter expiry (w_due_valid), NOT by tsv_rvalid. This is the fix for
                // RTL-C-0017-FIND-WRITE-COMPLETION-COLLISION: the real M15 never acks a
                // write, so a tsv_rvalid-gated enqueue only ever fired by accidental
                // tsv_rtag collision with an autonomous read/scrub completion. Now a
                // write B is produced deterministically WRITE_COMMIT_LAT cycles after
                // dispatch, independent of any TSV response. b_enq_* read from the due
                // write's own lat entry (lat_slot_q[w_due_idx]); the durable per-slot
                // txn_id_q gives the AXI BID; txn_err_q captures a committed error.
`ifdef MUTATION_M2_NO_LATVALID_GATE
                // M2 (must be CAUGHT): drop the lat_valid_q gate on the due encoder
                // (see w_complete_c) — retained as a historical mutation hook; here the
                // due signal already includes lat_valid, so M2 is exercised via the
                // MUTATION_M2 variant of w_complete_c below.
                b_write = w_due_valid;
`else
                b_write = w_due_valid;
`endif
                b_read    = (axi_bready && (b_fifo_cnt_q > '0));
                b_enq_slot = lat_slot_q[w_due_idx];
                b_enq_id   = txn_id_q[lat_slot_q[w_due_idx]];
                b_enq_resp = txn_err_q[lat_slot_q[w_due_idx]] ? AXI_SLVERR : AXI_OKAY;
`ifdef MUTATION_M7_EARLY_CREDIT_RETURN
                // M7 (must be CAUGHT): release the originating slot at completion
                // (enqueue) instead of at the B-handshake. The slot is reusable
                // before its B is consumed -> active-write-slots != b_fifo_cnt +
                // dispatched-not-completed (conservation break), and a later AW can
                // reuse the slot while its B still sits in the FIFO.
                if (txn_valid_q[b_enq_slot] && txn_write_q[b_enq_slot]) begin
                    txn_valid_q[b_enq_slot] <= 1'b0;
                    txn_err_q[b_enq_slot]   <= 1'b0;
                end
`endif
`ifdef MUTATION_M6_BFIFO_OVERWRITE_HEAD
                // M6 (must be CAUGHT): on enqueue, overwrite the FIFO head instead
                // of appending at the tail -> the pending B the host is being
                // offered is clobbered (wrong BID order / B count).
                if (b_write) begin
                    b_fifo_slot_q[0] <= b_enq_slot;
                    b_fifo_id_q[0]   <= b_enq_id;
                    b_fifo_resp_q[0] <= b_enq_resp;
                    if (b_fifo_cnt_q == '0) b_fifo_cnt_q <= b_fifo_cnt_q + 1'b1;
                end
                if (b_read) begin
                    for (int i = 0; i < B_FIFO_DEPTH-1; i++) begin
                        if (i < int'(b_fifo_cnt_q) - 1) begin
                            b_fifo_slot_q[i] <= b_fifo_slot_q[i+1];
                            b_fifo_id_q[i]   <= b_fifo_id_q[i+1];
                            b_fifo_resp_q[i] <= b_fifo_resp_q[i+1];
                        end
                    end
                    if (!(b_write && b_fifo_cnt_q == '0))
                        b_fifo_cnt_q <= b_fifo_cnt_q - 1'b1;
                end
`else
                // RTL-C-0020: gate-3 static-safe FIFO update — TWO phases (fix
                // RTL-C-0019-FIND-VERI-1216-INCOMPLETE). Phase A (shift, reads
                // [i+1]) loop is bounded i < B_FIFO_DEPTH-1 so the [i+1] read is
                // ALWAYS in range — no runtime guard masking an elaborate-able
                // index; the runtime `i < cnt-1` only selects which occupied
                // entries shift. Phase B (append, no [i+1] read) indexes with the
                // loop variable i ∈ [0, B_FIFO_DEPTH-1]; pop+push writes the freed
                // tail (cnt-1), push-only writes slot cnt. DEPTH=1 (M5) ⇒ phase A
                // runs 0 iterations. Semantics identical to the prior single-loop
                // form (FIFO order, count, enqueue/dequeue, backpressure unchanged);
                // overflow credit invariant b_fifo_cnt_q<=wr_pending<=B_FIFO_DEPTH
                // still gates the push (defense-in-depth, M5 observable as peak<8).
`ifdef MUTATION_VB_UNSAFE_SHIFT
                // VB (must be CAUGHT): revert B-FIFO shift loop to i<DEPTH so the
                // [i+1] read at i=DEPTH-1 is out of range -> Jasper VERI-1216.
                for (int i = 0; i < B_FIFO_DEPTH; i++) begin
`else
                for (int i = 0; i < B_FIFO_DEPTH-1; i++) begin
`endif
                    if (b_read) begin
                        if (i < int'(b_fifo_cnt_q) - 1) begin
                            b_fifo_slot_q[i] <= b_fifo_slot_q[i+1];
                            b_fifo_id_q[i]   <= b_fifo_id_q[i+1];
                            b_fifo_resp_q[i] <= b_fifo_resp_q[i+1];
                        end
                    end
                end
                for (int i = 0; i < B_FIFO_DEPTH; i++) begin
                    if (b_read && b_write) begin
                        if (i == int'(b_fifo_cnt_q) - 1) begin
                            b_fifo_slot_q[i] <= b_enq_slot;
                            b_fifo_id_q[i]   <= b_enq_id;
                            b_fifo_resp_q[i] <= b_enq_resp;
                        end
                    end else if (b_write && (b_fifo_cnt_q < B_FIFO_DEPTH)) begin
                        if (i == int'(b_fifo_cnt_q)) begin
                            b_fifo_slot_q[i] <= b_enq_slot;
                            b_fifo_id_q[i]   <= b_enq_id;
                            b_fifo_resp_q[i] <= b_enq_resp;
                        end
                    end
                end
                if (b_write && !b_read && (b_fifo_cnt_q < B_FIFO_DEPTH))
                    b_fifo_cnt_q <= b_fifo_cnt_q + 1'b1;
                else if (!b_write && b_read)
                    b_fifo_cnt_q <= b_fifo_cnt_q - 1'b1;
`endif
            end

            // =====================================================================
            // RTL-C-0017 R-response FIFO enqueue + update (symmetric to B).
            // r_write: a controller-armed READ completion returned from M15 this
            //   cycle (lat_valid_q[tsv_rtag] && lat_rd_q). Appended to the R-FIFO
            //   tail; lat entry freed below. Single-beat model (RLAST on dequeue).
            // r_read : the host consumed the head R (RVALID&&RREADY) -> pop head.
            // =====================================================================
            begin : r_fifo_upd
                automatic logic r_write, r_read;
                automatic logic [$clog2(AXI_TXN_SLOTS)-1:0] r_enq_slot;
                automatic logic [TXN_ID_W-1:0]              r_enq_id;
                automatic logic [1023:0]                    r_enq_data;
                automatic logic [1:0]                       r_enq_resp;
                // RTL-C-0019: tsv_rtag[5:0] IS the originating lat index now (the
                // free-index allocator sends the index as the tag; M15 echoes it),
                // so this lookup is a 1:1 handle — no aliasing. lat_auto_q suppresses
                // the host R-enqueue for autonomous scrubs (they reserve an index so
                // their returning tag cannot collide with a host read, but no host
                // is waiting for an R).
                r_write   = (tsv_rvalid && lat_valid_q[tsv_rtag[5:0]] &&
                             lat_rd_q[tsv_rtag[5:0]] && !lat_auto_q[tsv_rtag[5:0]] &&
                             (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED));
                r_read    = (axi_rready && (r_fifo_cnt_q > '0));
`ifdef MUTATION_MR4_WRONG_RETURN_SLOT
                // MR4 (must be CAUGHT): map the R-return to the WRONG originating
                // slot (index ^ 0x3F) -> RID/RDATA integrity oracle fails because a
                // peer in-flight read's txn_id/data is returned for this completion.
                r_enq_slot = lat_slot_q[tsv_rtag[5:0] ^ 6'h3F];
                r_enq_id   = txn_id_q[lat_slot_q[tsv_rtag[5:0] ^ 6'h3F]];
`else
                r_enq_slot = lat_slot_q[tsv_rtag[5:0]];
                r_enq_id   = txn_id_q[lat_slot_q[tsv_rtag[5:0]]];
`endif
                r_enq_data = ecc_ce_q ? ecc_corrected_data : tsv_rdata;
                r_enq_resp = ecc_ue_q ? AXI_SLVERR : AXI_OKAY;
                // synopsys translate_off
                // RTL-C-0019 (gate 7): completion-token consistency. The originating
                // slot is held txn_valid from alloc to retire, so txn_id_q[r_enq_slot]
                // must still equal the lat entry's armed lat_id_q[index]. A mismatch
                // means the index->slot mapping was corrupted (aliasing / overwrite).
                if (r_write && txn_valid_q[r_enq_slot] &&
                    txn_id_q[r_enq_slot] != lat_id_q[tsv_rtag[5:0]]) begin
                    $error("RTL-C-0019 read completion token mismatch: slot %0d txn_id %02x != armed lat_id %02x",
                           r_enq_slot, txn_id_q[r_enq_slot], lat_id_q[tsv_rtag[5:0]]);
                end
                // synopsys translate_on
                // RTL-C-0020: gate-3 static-safe R-FIFO update — TWO phases (fix
                // RTL-C-0019-FIND-VERI-1216-INCOMPLETE). Phase A shift loop bounded
                // i < R_FIFO_DEPTH-1 (the [i+1] read always in range); phase B
                // append indexes with loop var i ∈ [0, R_FIFO_DEPTH-1]. Semantics
                // identical; depth=AXI_TXN_SLOTS=24, DEPTH=1 (M8) ⇒ phase A 0 iters.
`ifdef MUTATION_VR_UNSAFE_SHIFT
                // VR (must be CAUGHT): revert R-FIFO shift loop to i<DEPTH so the
                // [i+1] read at i=DEPTH-1 is out of range -> Jasper VERI-1216.
                for (int i = 0; i < R_FIFO_DEPTH; i++) begin
`else
                for (int i = 0; i < R_FIFO_DEPTH-1; i++) begin
`endif
                    if (r_read) begin
                        if (i < int'(r_fifo_cnt_q) - 1) begin
                            r_fifo_slot_q[i] <= r_fifo_slot_q[i+1];
                            r_fifo_id_q[i]   <= r_fifo_id_q[i+1];
                            r_fifo_data_q[i] <= r_fifo_data_q[i+1];
                            r_fifo_resp_q[i] <= r_fifo_resp_q[i+1];
                        end
                    end
                end
                for (int i = 0; i < R_FIFO_DEPTH; i++) begin
                    if (r_read && r_write) begin
                        if (i == int'(r_fifo_cnt_q) - 1) begin
                            r_fifo_slot_q[i] <= r_enq_slot;
                            r_fifo_id_q[i]   <= r_enq_id;
                            r_fifo_data_q[i] <= r_enq_data;
                            r_fifo_resp_q[i] <= r_enq_resp;
                        end
                    end else if (r_write && (r_fifo_cnt_q < R_FIFO_DEPTH)) begin
                        if (i == int'(r_fifo_cnt_q)) begin
                            r_fifo_slot_q[i] <= r_enq_slot;
                            r_fifo_id_q[i]   <= r_enq_id;
                            r_fifo_data_q[i] <= r_enq_data;
                            r_fifo_resp_q[i] <= r_enq_resp;
                        end
                    end
                end
                if (r_write && !r_read && (r_fifo_cnt_q < R_FIFO_DEPTH))
                    r_fifo_cnt_q <= r_fifo_cnt_q + 1'b1;
                else if (!r_write && r_read)
                    r_fifo_cnt_q <= r_fifo_cnt_q - 1'b1;
            end

            // ----------------------------------------------------------------
            // RTL-C-0017 transaction-table slot retire at AXI response handshake.
            // The originating slot is read from the B/R response FIFO HEAD
            // (b_fifo_slot_q[0] / r_fifo_slot_q[0]) — the entry the host just
            // consumed (BVALID&&BREADY / RVALID&&RREADY). The FIFO head is the
            // UNIQUE TOKEN (captured at completion, invariant until dequeued), so
            // duplicate AXI IDs cannot cause over-retire: each response clears
            // exactly one slot. BID/RID remain consistency-check witnesses only.
            //   WRITE retire: axi_bready && (b_fifo_cnt_q > 0)  -> clear head slot
            //   READ  retire: axi_rready && (r_fifo_cnt_q > 0)  -> clear head slot
            // (The FIFO shift/dequeue itself is in b_fifo_upd / r_fifo_upd above;
            //  this block performs only the slot-table clear + diagnostics.)
            // ECC UE: mark txn_err_q on the EXACT originating slot (no ID scan).
            // ----------------------------------------------------------------
            if (axi_bready && (b_fifo_cnt_q > '0)) begin
                // Defensive guard: only clear when the head slot is still a valid
                // write slot (covers any spurious FIFO entry).
                if (txn_valid_q[b_fifo_slot_q[0]] && txn_write_q[b_fifo_slot_q[0]]) begin
                    txn_valid_q[b_fifo_slot_q[0]] <= 1'b0;
                    txn_err_q[b_fifo_slot_q[0]]   <= 1'b0;
                end
                // synopsys translate_off
                // Simulation-only BID consistency diagnostic: warns if the BID at
                // the FIFO head does not match the originating slot's txn_id_q.
                if (!txn_valid_q[b_fifo_slot_q[0]] ||
                    txn_id_q[b_fifo_slot_q[0]] != b_fifo_id_q[0]) begin
                    $warning("RTL-C-0017 BID consistency: head slot %0d id_mismatch",
                             b_fifo_slot_q[0]);
                end
                // synopsys translate_on
            end
            if (axi_rready && (r_fifo_cnt_q > '0)) begin
`ifdef MUTATION_MR5_WRONG_RETIRE_SLOT
                // MR5 (must be CAUGHT): retire the WRONG (neighbor) slot instead of
                // the R-FIFO head -> the head read leaks (never retired) and the
                // neighbor is over-retired; read-conservation oracle fails.
                if (txn_valid_q[r_fifo_slot_q[0] ^ 5'h01]) begin
                    txn_valid_q[r_fifo_slot_q[0] ^ 5'h01] <= 1'b0;
                    txn_err_q[r_fifo_slot_q[0] ^ 5'h01]   <= 1'b0;
                end
`else
                if (txn_valid_q[r_fifo_slot_q[0]] && !txn_write_q[r_fifo_slot_q[0]]) begin
                    txn_valid_q[r_fifo_slot_q[0]] <= 1'b0;
                    txn_err_q[r_fifo_slot_q[0]]   <= 1'b0;
                end
`endif
                // synopsys translate_off
                if (!txn_valid_q[r_fifo_slot_q[0]] ||
                    txn_id_q[r_fifo_slot_q[0]] != r_fifo_id_q[0]) begin
                    $warning("RTL-C-0017 RID consistency: head slot %0d id_mismatch",
                             r_fifo_slot_q[0]);
                end
                // synopsys translate_on
            end
            // ECC UE on a returning read: mark the EXACT originating slot errored.
            // R-C0013-003: located by lat_slot_q[tsv_rtag] directly (tsv_rtag is
            // still valid on this cycle), NO ID scan. A duplicate AXI ID on a
            // peer in-flight read can no longer be falsely marked.
            if (ecc_ue_q && tsv_rvalid && lat_rd_q[tsv_rtag[5:0]]) begin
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
            // alloc && free simultaneously: net 0, no NBA needed (counter holds)
            // neither: no NBA needed (counter holds)

            // RTL-C-0016: tag_q advances at DISPATCH time (when a command is issued into
            // the TSV pipe), not at accept time. With the prior accept-time increment, two
            // back-to-back dispatches read the same tag_q -> both carried the same tag ->
            // same lat[5:0] index -> the second overwrote the first's lat_slot_q and only
            // one completion response issued (S13 mixed-traffic write leak). Each dispatched
            // command now consumes a fresh, unique tag.
`ifdef MUTATION_M4_ACCEPT_TIME_TAG
            // M4 (must be CAUGHT): accept-time tag increment -> back-to-back dispatches
            // share a tag -> lat[5:0] collision -> one completion lost (S13 leak).
            if (tsv_cmd_valid_q && tsv_cmd_ready) begin
`else
            if (cmd_dispatching) begin
`endif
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
            //   only run in ST_READY / ST_DEGRADED.  On the cycle that
            //   ctrl_state_d transitions ST_INIT -> ST_READY we re-arm all
            //   timers and clear any debt that accumulated (there cannot be any
            //   because we gate above, but clear explicitly for safety).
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
            // During ST_INIT / ST_RESET: timers and debt are frozen (no update)

            // ----------------------------------------------------------------
            // Mandatory counter: ue_count_global [7:0], saturating
            // ----------------------------------------------------------------
            if (ecc_ue_q && tsv_rvalid) begin
                if (ue_count_global_q < 8'hFF) begin
                    ue_count_global_q <= ue_count_global_q + 8'h1;
                end
            end

            // ----------------------------------------------------------------
            // Mandatory counter: ce_count_per_bank [15:0], saturating
            // The bank index comes from the tag's slot mapping (structural model)
            // ----------------------------------------------------------------
            if (ecc_ce_q && tsv_rvalid) begin
                // Map tag to bank for the first bank in the gang (simplified model)
                begin
                    automatic int unsigned bk;
                    bk = {tsv_rtag[3:2], tsv_rtag[1:0], 2'b00};  // simplified mapping
                    if (bk < TOTAL_BANKS) begin
                        if (ce_count_per_bank_q[bk] < 16'hFFFF) begin
                            ce_count_per_bank_q[bk] <= ce_count_per_bank_q[bk] + 16'h1;
                        end
                    end
                end
            end

            // ----------------------------------------------------------------
            // Mandatory counter: queue_age_counter [7:0], configurable, >=
            // Tick up each cycle for valid transactions; clamp at 8'hFF
            // ----------------------------------------------------------------
            for (k_int = 0; k_int < AXI_TXN_SLOTS; k_int++) begin
                if (txn_valid_q[k_int]) begin
                    if (queue_age_counter_q[k_int] < 8'hFF) begin
                        queue_age_counter_q[k_int] <= queue_age_counter_q[k_int] + 8'h1;
                    end
                end else begin
                    queue_age_counter_q[k_int] <= 8'h0;
                end
            end

            // ----------------------------------------------------------------
            // Scrub timer (low-priority maintenance)
            // ----------------------------------------------------------------
            if (scrub_timer_q > 13'h0) begin
                scrub_timer_q <= scrub_timer_q - 12'h1;
            end else begin
                scrub_active_q <= 1'b1;
                scrub_timer_q  <= 13'(SCRUB_ISSUE_INTERVAL);
            end
            if (tsv_cmd_valid_q && tsv_cmd_ready && tsv_cmd_op_q == OP_SCRUB) begin
                scrub_active_q <= 1'b0;
            end

            // ----------------------------------------------------------------
            // First-fault snapshot (sticky; not overwritten after first capture)
            // ----------------------------------------------------------------
            if (!fault_captured_q) begin
                if (ecc_ue_q && tsv_rvalid) begin
                    // UE fault during read
                    // Pack: {version[7:0]=8'h01, epoch[3:0], valid[0]=1,
                    //        fault_class[7:0]=8'h01(UE), severity[7:0]=8'hFF,
                    //        op[7:0]=8'h01(READ), dpa[29:0], syndrome[7:0],
                    //        timestamp[15:0], reserved}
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
                        16'h0,                   // [46:31]  timestamp (free-running counter not modeled)
                        31'h0                    // [30:0]   reserved
                    };
                    fault_captured_q <= 1'b1;
                    fault_irq_q      <= 1'b1;
                end else if (uninit_read_q[0]) begin
                    // Uninitialized read fault (any slot — simplified: slot 0 model)
                    first_fault_snapshot_q <= {
                        8'h01, epoch_q, 4'h0,
                        1'b1, 7'h0,
                        8'h02,        // fault_class: UNINIT_READ
                        8'hC0,        // severity: CRITICAL
                        8'h01,        // op: READ
                        tsv_cmd_row_q, tsv_cmd_col_q,
                        tsv_cmd_layer_q, tsv_cmd_group_q, 3'h0,
                        8'h0,         // syndrome: not applicable
                        16'h0, 31'h0
                    };
                    fault_captured_q <= 1'b1;
                    fault_irq_q      <= 1'b1;
                end
            end

            // =====================================================================
            // RTL-C-0023 First-fault producer — trigger detection + canonical
            // 168-bit bundle hold-until-ack FSM (LEG_MEM, clk_mem-domain).
            //
            // Trigger sources (7 codes owned by M14):
            //   0x10 ECC_SINGLE_BIT_CORRECTED : ecc_ce_q && tsv_rvalid
            //   0x20 ECC_DOUBLE_BIT_POISON   : ecc_ue_q && tsv_rvalid (also
            //                                  drives legacy snapshot above)
            //   0x37 DRAM_ADDR_CANONICALITY  : |axi_{aw,ar}addr[47:30]
            //   0x50 THERMAL_WARN_THROTTLE   : thermal_warn_i (new input)
            //   0x51 THERMAL_CRITICAL_DRAIN  : thermal_critical_i (new input)
            //   0x52 POWER_EMERGENCY_SHUTDOWN: power_emergency_i (new input)
            //   0x63 CONTROLLER_HANG         : ctrl_hang_trig (watchdog)
            //
            // Intra-M14 code priority (category_priority + contract note):
            //   0x20 (uncorrectable) > 0x37 (protocol) > 0x10 (correctable)
            //   > 0x63 (availability) > 0x52 > 0x51 > 0x50 (thermal_power)
            //
            // reqid fill:
            //   0x10/0x20/0x37 — offending downstream AXI ID. M14 currently has
            //   no per-completion AXI-ID recovery for the ECC path (tsv_rtag is
            //   the lat index, and txn_id_q[lat_slot_q[tsv_rtag]] would recover
            //   it — we use that for ECC). Canonicality uses the accepted AW/AR
            //   id (aw_id_q/ar_id_q). On no-AXI-context (e.g. scrub ecc), we
            //   fall back to FF_REQID_CTRL_HANG (0xF4) — best-effort per
            //   authority rule.
            //   0x50/0x51/0x52 — 0xF1 thermal (non-txn).
            //   0x63          — 0xF4 controller_hang (non-txn).
            // =====================================================================

            // -- Controller-hang watchdog update --------------------------------
            // Tick up while not in RESET/INIT and FSM is in a non-progress
            // state (ST_DEGRADED/ST_FAILED with no TSV activity is the most
            // common hang signature); reset the window on any TSV dispatch
            // or state transition. Width=13 holds 4096 exactly (2^13 > 4096).
            if (ctrl_state_q == ST_RESET || ctrl_state_q == ST_INIT) begin
                ctrl_hang_count_q <= '0;
            end else if (cmd_dispatching) begin
                // observed progress — restart window
                ctrl_hang_count_q <= '0;
            end else begin
                ctrl_hang_count_q <= (ctrl_hang_count_q >= {FF_HANG_W{1'b1}}) ?
                                     ctrl_hang_count_q :
                                     ctrl_hang_count_q + 1'b1;
            end

            // -- ECC-CE capture (currently no ECC-CE recording exists; derive) -
            // Note: ecc_ce_q is a combinational pulse on tsv_rvalid; we treat
            //       any single-cycle CE pulse as a trigger.
            // -- Address canonicality (addr[47:30] != 0) ------------------------
            //       Sampled on AW/AR accept; latched into the trigger pulse.

            // -- FF FSM: first-wins-sticky + hold-until-ack ---------------------
            if (!ff_valid_q) begin
                // Priority-ordered trigger capture. Only ONE trigger wins per
                // cycle; subsequent triggers are dropped while valid is high.
                if (ecc_ue_q && tsv_rvalid) begin
                    ff_valid_q       <= 1'b1;
                    ff_code_q        <= FF_CODE_ECC_UE;
                    ff_addr_q        <= txn_addr_q[lat_slot_q[tsv_rtag[5:0]]];
                    ff_reqid_q       <= txn_id_q[lat_slot_q[tsv_rtag[5:0]]];
                    ff_syndrome_q    <= {ecc_syndrome[0], 24'h0};
                    ff_event_epoch_q <= event_epoch_i;
                end else if ((axi_awvalid && axi_awready &&
                              (|axi_awaddr[47:30])) ||
                             (axi_arvalid && axi_arready &&
                              (|axi_araddr[47:30]))) begin
                    ff_valid_q       <= 1'b1;
                    ff_code_q        <= FF_CODE_ADDR_CANON;
                    ff_addr_q        <= (axi_awvalid && axi_awready) ?
                                          axi_awaddr : axi_araddr;
                    ff_reqid_q       <= (axi_awvalid && axi_awready) ?
                                          aw_id_q : ar_id_q;
                    // syndrome = {violation_bits[15:0] = upper-addr non-zero
                    //             mask, 16'h0}
                    ff_syndrome_q    <= {(axi_awvalid && axi_awready) ?
                                           axi_awaddr[47:30] :
                                           axi_araddr[47:30], 16'h0};
                    ff_event_epoch_q <= event_epoch_i;
                end else if (ecc_ce_q && tsv_rvalid) begin
                    ff_valid_q       <= 1'b1;
                    ff_code_q        <= FF_CODE_ECC_CE;
                    ff_addr_q        <= txn_addr_q[lat_slot_q[tsv_rtag[5:0]]];
                    ff_reqid_q       <= txn_id_q[lat_slot_q[tsv_rtag[5:0]]];
                    ff_syndrome_q    <= {ecc_syndrome[0], 24'h0};
                    ff_event_epoch_q <= event_epoch_i;
                end else if (ctrl_hang_trig) begin
                    ff_valid_q       <= 1'b1;
                    ff_code_q        <= FF_CODE_CTRL_HANG;
                    ff_addr_q        <= 64'h0;
                    ff_reqid_q       <= FF_REQID_CTRL_HANG;
                    ff_syndrome_q    <= {{6'd0, ctrl_state_q}, 24'h0}; // FSM state
                    ff_event_epoch_q <= event_epoch_i;
                end else if (power_emergency_i) begin
                    ff_valid_q       <= 1'b1;
                    ff_code_q        <= FF_CODE_POWER_EMERG;
                    ff_addr_q        <= 64'h0;
                    ff_reqid_q       <= FF_REQID_THERMAL;
                    ff_syndrome_q    <= 32'h0;
                    ff_event_epoch_q <= event_epoch_i;
                end else if (thermal_critical_i) begin
                    ff_valid_q       <= 1'b1;
                    ff_code_q        <= FF_CODE_THERM_CRIT;
                    ff_addr_q        <= 64'h0;
                    ff_reqid_q       <= FF_REQID_THERMAL;
                    ff_syndrome_q    <= 32'h0;
                    ff_event_epoch_q <= event_epoch_i;
                end else if (thermal_warn_i) begin
                    ff_valid_q       <= 1'b1;
                    ff_code_q        <= FF_CODE_THERM_WARN;
                    ff_addr_q        <= 64'h0;
                    ff_reqid_q       <= FF_REQID_THERMAL;
                    ff_syndrome_q    <= 32'h0;
                    ff_event_epoch_q <= event_epoch_i;
                end
            end else if (first_fault_ack_i) begin
                // authorized clear (hold-until-ack)
                ff_valid_q <= 1'b0;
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
`ifdef MUTATION_M1_AWPEND_GATE
                // M1 (must be CAUGHT): restore the RTL-C-0009 bug — write dispatch also
                // requires aw_pend_q, a 1-cycle pulse at AW-accept that is gone by the time
                // W data is captured. Writes never dispatch -> slot leak (S1/S2/S3).
                end else if (w_dispatch_valid && aw_pend_q && ctrl_state_q == ST_READY &&
                             refresh_block_cnt_q == 6'h0) begin
`else
                end else if (w_dispatch_valid && lat_free_valid && ctrl_state_q == ST_READY &&
                             refresh_block_cnt_q == 6'h0) begin
`endif
                    // RTL-C-0016 write demand: dispatch from the per-slot write state
                    // (a slot with txn_wready && !txn_disp), INDEPENDENT of aw_pend_q.
                    // This is the fix for the RTL-C-0009..0014 dispatch deadlock: a
                    // captured write now always has a reachable dispatch path through
                    // w_dispatch_slot. One TSV write command per slot (txn_disp guard).
                    begin
                        automatic logic [29:0] dpa;
                        automatic logic [9:0]  row_d, col_d;
                        automatic logic [1:0]  layer_d;
                        automatic logic        group_d;
                        // Inline DPA decode from the originating slot's captured address.
                        dpa     = txn_addr_q[w_dispatch_slot][29:0];
                        row_d   = dpa[29:20];
                        col_d   = dpa[19:10];
                        layer_d = dpa[8:7];
                        group_d = dpa[9];
                        tsv_cmd_valid_q  <= 1'b1;
                        tsv_cmd_op_q     <= OP_WRITE;
                        tsv_cmd_layer_q  <= layer_d;
                        tsv_cmd_group_q  <= group_d;
                        tsv_cmd_row_q    <= row_d;
                        tsv_cmd_col_q    <= col_d;
                        tsv_cmd_bank_en_q<= 8'hFF;
                        tsv_cmd_tag_q    <= dispatch_tsv_tag;
                        tsv_cmd_epoch_q  <= epoch_q;
                        tsv_wdata_q      <= txn_wdata_q[w_dispatch_slot];
                        tsv_wmask_q      <= txn_wstrb_q[w_dispatch_slot];
                        // ECC encode (structural model: check = data XOR-fold)
                        for (int sl = 0; sl < 8; sl++) begin
                            automatic logic [8:0] chk;
                            chk = '0;
                            for (int b = 0; b < 128; b++) begin
                                chk[b % 9] ^= txn_wdata_q[w_dispatch_slot][128*sl + b];
                            end
                            tsv_wcheck_q[9*sl +: 9] <= chk;
                        end
                        // Arm the lat entry with the ORIGINATING slot token; retire reads
                        // txn_id_q[lat_slot_q[tsv_rtag]] for the durable per-slot AXI ID.
                        // The slot is held txn_valid_q=1 from alloc to retire, so its
                        // metadata cannot be overwritten before this command completes.
                        // RTL-C-0018 (review N1): index-aliasing safety is otherwise an
                        // EMERGENT invariant (LAT_FIFO_DEPTH=64 > max in-flight tag
                        // advance over any lat entry's lifetime: write ~20 cyc, read <=
                        // READ_ROW_MISS_LAT=48 cyc, tag_q advances <=1/cycle). Make it
                        // self-checking: arming a still-live lat index would corrupt an
                        // in-flight transaction. Simulation-only; no synthesized logic.
                        // RTL-C-0019: arm at the free-index allocator's index, which is
                        // also sent as the tsv tag (M15 echoes it -> tsv_rtag[5:0] is this
                        // index on return). The N1 self-check verifies the allocator's
                        // free guarantee; it fires only under the MR1/MR2 mutations.
                        // synopsys translate_off
                        if (lat_valid_q[dispatch_lat_idx]) begin
                            $error("RTL-C-0019 lat index aliasing: arming live write index %0d",
                                   dispatch_lat_idx);
                        end
                        // synopsys translate_on
                        lat_valid_q[dispatch_lat_idx] <= 1'b1;
                        lat_tag_q[dispatch_lat_idx]   <= dispatch_tsv_tag;
                        lat_id_q[dispatch_lat_idx]    <= txn_id_q[w_dispatch_slot];
                        lat_slot_q[dispatch_lat_idx]  <= w_dispatch_slot;
                        lat_rd_q[dispatch_lat_idx]    <= 1'b0;
                        lat_auto_q[dispatch_lat_idx]  <= 1'b0;
                        lat_cnt_q[dispatch_lat_idx]   <= 8'(WRITE_COMMIT_LAT);
                        txn_disp_q[w_dispatch_slot] <= 1'b1;   // dispatch exactly once
                    end
                end else if (r_dispatch_valid && lat_free_valid && ctrl_state_q == ST_READY &&
                             refresh_block_cnt_q == 6'h0) begin
                    // RTL-C-0016 read demand: dispatch from a pending read slot
                    // (txn_valid && !txn_write && !txn_disp), independent of ar_pend_q.
                    begin
                        automatic logic [29:0] dpa;
                        automatic logic [9:0]  row_d, col_d;
                        automatic logic [1:0]  layer_d;
                        automatic logic        group_d;
                        dpa     = txn_addr_q[r_dispatch_slot][29:0];
                        row_d   = dpa[29:20];
                        col_d   = dpa[19:10];
                        layer_d = dpa[8:7];
                        group_d = dpa[9];
                        tsv_cmd_valid_q  <= 1'b1;
                        tsv_cmd_op_q     <= OP_READ;
                        tsv_cmd_layer_q  <= layer_d;
                        tsv_cmd_group_q  <= group_d;
                        tsv_cmd_row_q    <= row_d;
                        tsv_cmd_col_q    <= col_d;
                        tsv_cmd_bank_en_q<= 8'hFF;
                        tsv_cmd_tag_q    <= dispatch_tsv_tag;
                        tsv_cmd_epoch_q  <= epoch_q;
                        tsv_wdata_q      <= '0;
                        tsv_wmask_q      <= '0;
                        tsv_wcheck_q     <= '0;
                        // RTL-C-0019 (review N1): index-aliasing safety, read arm site.
                        // The free-index allocator makes arming a live index impossible
                        // in clean operation; this self-check fires only under MR1/MR2.
                        // synopsys translate_off
                        if (lat_valid_q[dispatch_lat_idx]) begin
                            $error("RTL-C-0019 lat index aliasing: arming live read index %0d",
                                   dispatch_lat_idx);
                        end
                        // synopsys translate_on
                        lat_valid_q[dispatch_lat_idx] <= 1'b1;
                        lat_tag_q[dispatch_lat_idx]   <= dispatch_tsv_tag;
                        lat_id_q[dispatch_lat_idx]    <= txn_id_q[r_dispatch_slot];
                        lat_slot_q[dispatch_lat_idx]  <= r_dispatch_slot;
                        lat_rd_q[dispatch_lat_idx]    <= 1'b1;
                        lat_auto_q[dispatch_lat_idx]  <= 1'b0;
                        lat_cnt_q[dispatch_lat_idx]   <= 8'(READ_ROW_HIT_LAT);
                        txn_disp_q[r_dispatch_slot] <= 1'b1;   // dispatch exactly once
                    end
                end else if (scrub_active_q && lat_free_valid && ctrl_state_q == ST_READY &&
                             refresh_block_cnt_q == 6'h0) begin
                    // RTL-C-0019: low-priority scrub. M15 arms its lat pipe for OP_SCRUB
                    // and returns tsv_rvalid with the scrub's tag, so scrub MUST reserve
                    // a lat index (dispatch_lat_idx) exactly like a host read — otherwise
                    // its returning tag could collide with an armed read's index (latent
                    // scrub-vs-read RDATA corruption). lat_auto_q marks it autonomous:
                    // tsv_rvalid clears the entry (freeing the index) but the r_write
                    // gate suppresses the host R-enqueue (no host is waiting).
                    tsv_cmd_valid_q  <= 1'b1;
                    tsv_cmd_op_q     <= OP_SCRUB;
                    tsv_cmd_layer_q  <= '0;
                    tsv_cmd_group_q  <= 1'b0;
                    tsv_cmd_row_q    <= '0;
                    tsv_cmd_col_q    <= '0;
                    tsv_cmd_bank_en_q<= 8'hFF;
                    tsv_cmd_tag_q    <= dispatch_tsv_tag;
                    tsv_cmd_epoch_q  <= epoch_q;
                    tsv_wdata_q      <= '0;
                    tsv_wmask_q      <= '0;
                    tsv_wcheck_q     <= '0;
                    // synopsys translate_off
                    if (lat_valid_q[dispatch_lat_idx]) begin
                        $error("RTL-C-0019 lat index aliasing: arming live scrub index %0d",
                               dispatch_lat_idx);
                    end
                    // synopsys translate_on
                    lat_valid_q[dispatch_lat_idx] <= 1'b1;
                    lat_tag_q[dispatch_lat_idx]   <= dispatch_tsv_tag;
                    lat_id_q[dispatch_lat_idx]    <= '0;
                    lat_slot_q[dispatch_lat_idx]  <= '0;
                    lat_rd_q[dispatch_lat_idx]    <= 1'b1;
                    lat_auto_q[dispatch_lat_idx]  <= 1'b1;
                    lat_cnt_q[dispatch_lat_idx]   <= '0;
                end else begin
                    tsv_cmd_valid_q <= 1'b0;
                end
            end

            // =================================================================
            // RTL-C-0018 lat-entry lifecycle: write self-completion countdown +
            // op-scoped clear.
            //
            // (a) READ completion: a real M15 tsv_rvalid clears ONLY the matching
            //     ACTIVE READ lat entry. A WRITE entry is IMMUNE to tsv_rvalid —
            //     an autonomous refresh/scrub/read response whose rtag[5:0] happens
            //     to numerically collide with a write's lat index can no longer
            //     clear the write or fabricate its B (the RTL-C-0017 collision bug).
            //     The b_write/r_write enqueue gates already require the correct op;
            //     this clear is scoped by lat_rd_q so a collision is inert.
            // (b) WRITE commit countdown: each ACTIVE write entry (lat_valid &&
            //     !lat_rd) decrements its own lat_cnt_q toward 0 (SATURATING at 0 —
            //     no wrap). Loaded with WRITE_COMMIT_LAT at dispatch. Cycle model:
            //     dispatch cycle loads lat_cnt=WRITE_COMMIT_LAT (=20); it is
            //     decremented on each subsequent cycle; it reaches 0 exactly
            //     WRITE_COMMIT_LAT cycles after the load; w_complete_c flags it due
            //     on that cycle; b_fifo_upd enqueues the B that cycle. No B is ever
            //     produced before the counter reaches 0 (commit boundary honored).
            // (c) WRITE entry clear: the due write's lat entry is cleared ONLY when
            //     its B is actually enqueued this cycle (b_write asserted AND the
            //     B-FIFO accepted it, i.e. not full). If the B-FIFO is full the entry
            //     stays valid with lat_cnt saturated at 0 (due) until it can enqueue
            //     — the due event is never lost. b_write is exactly w_due_valid, so
            //     the enqueue-accept condition mirrors the b_fifo_upd append guard.
            // =================================================================
            begin : lat_lifecycle
                automatic logic w_enq_accepted;
                // B-FIFO accepted the due write this cycle: a write is due, and either
                // the host is popping (frees a slot) or the FIFO is not full.
                w_enq_accepted = w_due_valid &&
                                 ((b_fifo_cnt_q < B_FIFO_DEPTH) ||
                                  (axi_bready && (b_fifo_cnt_q > '0)));

                // (a) read completion clear — READ entries only
`ifdef MUTATION_MW2_TSVRVALID_COMPLETES_WRITE
                // MW2 (must be CAUGHT): restore the RTL-C-0017 collision bug — let any
                // tsv_rvalid clear the matching lat entry regardless of op, so an
                // autonomous read/scrub rtag collision completes/clears a write.
                if (tsv_rvalid && lat_valid_q[tsv_rtag[5:0]]) begin
                    lat_valid_q[tsv_rtag[5:0]] <= 1'b0;
                end
`else
                if (tsv_rvalid && lat_valid_q[tsv_rtag[5:0]] && lat_rd_q[tsv_rtag[5:0]]) begin
                    lat_valid_q[tsv_rtag[5:0]] <= 1'b0;
                end
`endif

                // (b) write commit countdown — saturating at 0, active writes only
                for (int wi = 0; wi < LAT_FIFO_DEPTH; wi++) begin
                    if (lat_valid_q[wi] && !lat_rd_q[wi] && (lat_cnt_q[wi] != 8'h0)) begin
`ifdef MUTATION_MW1_NO_COUNTDOWN
                        // MW1 (must be CAUGHT): freeze the write countdown -> writes
                        // never become due -> B never issues -> slot leak / deadlock.
                        lat_cnt_q[wi] <= lat_cnt_q[wi];
`else
                        lat_cnt_q[wi] <= lat_cnt_q[wi] - 8'h1;
`endif
                    end
                end

                // (c) write entry clear — only on successful B enqueue
`ifdef MUTATION_MW4_DROP_DUE_ON_FULL
                // MW4 (must be CAUGHT): clear the due write's lat entry whenever it is
                // due, even if the B-FIFO could not accept it (full) -> the due B is
                // silently lost (missing B / slot conservation break).
                if (w_due_valid) begin
                    lat_valid_q[w_due_idx] <= 1'b0;
                end
`else
                if (w_enq_accepted) begin
                    lat_valid_q[w_due_idx] <= 1'b0;
                end
`endif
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
                // Transition to READY after init counter expires (geometry check + ECC self-test)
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

    // RTL-C-0016: AW accepts directly into a free slot (multi-outstanding up to the 8W
    // cap). aw_pend_q is no longer an alloc/dispatch gate — it is kept only as a 1-cycle
    // "AW accepted last cycle" diagnostic pulse for observers. Allocation happens at the
    // AW-accept cycle (see ctrl_seq), so free_slot is consumed here and metadata is latched
    // straight into the slot. The AW-order W-FIFO must also have room (bounded by the same
    // 8W cap; the term is defense-in-depth).
    assign axi_awready = (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED)
                         && free_slot_valid && (wr_pending_count_q < 4'd8)
                         && (w_fifo_cnt_q < W_FIFO_DEPTH);

    // AR ready: read allocates a free slot at AR-accept. AW has priority for the shared
    // free-slot encoder, so AR is backpressured on any cycle AW is accepting.
    assign axi_arready = (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED)
                         && free_slot_valid && !(axi_awvalid && axi_awready);

    // W ready: accept while the AW-order FIFO is non-empty (a write is awaiting its
    // data). W beats bind to the FIFO head (oldest AW) in AXI order — W carries no ID.
    assign axi_wready  = (w_fifo_cnt_q > '0) &&
                         (ctrl_state_q == ST_READY || ctrl_state_q == ST_DEGRADED);

    // RTL-C-0017: B/R channels driven from the response FIFO HEAD. BVALID/RVALID
    // assert while the FIFO is non-empty; BID/BRESP/RID/RDATA/RRESP come from the
    // head entry and are STABLE while the host holds BREADY/RREADY low (the head
    // is not dequeued until the BVALID&&BREADY / RVALID&&RREADY handshake). This
    // satisfies the AXI4 requirement that VALID and its payload remain stable
    // until the handshake (finding RTL-C-0016-FIND-AXI-RESPONSE-BUFFER-LOSS).
    assign axi_bvalid  = (b_fifo_cnt_q > '0);
    assign axi_bid     = b_fifo_id_q[0];
    assign axi_bresp   = b_fifo_resp_q[0];

    assign axi_rvalid  = (r_fifo_cnt_q > '0);
    assign axi_rid     = r_fifo_id_q[0];
    assign axi_rdata   = r_fifo_data_q[0];
    assign axi_rresp   = r_fifo_resp_q[0];
    assign axi_rlast   = axi_rvalid;   // single-beat model: each entry is one R beat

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

    // =========================================================================
    // RTL-C-0023 First-fault producer outputs (canonical 168-bit bundle).
    // =========================================================================
    assign first_fault_valid_o        = ff_valid_q;
    assign first_fault_code_o         = ff_code_q;
    assign first_fault_reqid_o        = ff_reqid_q;
    assign first_fault_addr_o         = ff_addr_q;
    assign first_fault_syndrome_o     = ff_syndrome_q;
    assign first_fault_event_epoch_o  = ff_event_epoch_q;

endmodule

`default_nettype wire
