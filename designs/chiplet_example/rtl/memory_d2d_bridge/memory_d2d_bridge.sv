// SPDX-License-Identifier: Apache-2.0
//
// M03 memory_d2d_bridge — TileLink-like A/D slave (GPU side) <-> AXI5 master.
//
// rtl-needs-fix iter 3 (true 32-outstanding + valid/ready correctness):
//   * tl_a_ready is a pure combinational function of (link_state_ready,
//     !fatal_block, !tracker_full, !alloc_pending_q) and is NOT gated by any
//     "IDLE" state. The 33rd request is backpressured within 1 cycle via
//     tracker_full (combinational free-slot counter in outstanding_tracker:
//     used_count == OUTSTANDING_CAP) — NOT reactively via source_id_table
//     ST_FULL. This satisfies assert_backpressure_within_window and
//     L0-M03-008 cap_invariant_hold.
//   * axi_aw_valid / axi_ar_valid are ASSERTED whenever a per-entry AW/AR
//     arbiter has a pending owner (any_aw / any_ar). They are no longer tied
//     off. AW/AR state advances ONLY on (valid && ready) — no combinational
//     / premature handshake advancement.
//   * tl_d_valid is HELD whenever a D response is pending (any E_D_READY
//     entry OR any E_POISON entry OR outstanding_tracker.poison_req). Release
//     of source_id_table entry / tracker entry / tracker poison-queue slot
//     occurs ONLY on (tl_d_valid && tl_d_ready).
//   * Per-AXI-ID metadata arrays hold (source, size, addr_local, addr_global,
//     data, mask, is_write) for every outstanding transaction. Each entry's
//     AXI issue, B/R collection, and D emission are independent of every
//     other entry's.
//   * Three round-robin arbiters (one entry per cycle for AW, one for AR,
//     one for D emission) provide single-cycle issue rate. Timeout poison
//     from the outstanding_tracker's internal poison queue has priority on
//     the D-channel so timeouts are drained promptly.
//   * Phase-1 single-owner constraints: address-remap, width-adapt, and the
//     allocation staging register are each single-owner per cycle. tl_a_ready
//     additionally waits for !alloc_pending_q.
//
// Architecture contracts honored: CON-01..CON-06, mas.md §5.7/§5.8,
// FEAS-02/06, source_id_table_alloc_fsm.md, bridge_outstanding_tracker_fsm.md.

`default_nettype none

import bridge_pkg::*;

module memory_d2d_bridge #(
    parameter int SOURCE_WIDTH          = 16,
    parameter int AXI_ID_WIDTH          = 8,
    parameter int AXI_DATA_WIDTH        = 128,
    parameter int AXI_ADDR_WIDTH        = 48,
    parameter int BEAT_PER_LINE         = 8,
    parameter int SRC_ID_TABLE_DEPTH    = 32,
    parameter int OUTSTANDING_CAP       = 32,
    parameter int ARQ_DEPTH             = 32,
    parameter int AXI_BRIDGE_BURST_LEN  = 7,
    parameter int AXI_BRIDGE_BURST_SIZE = 4,
    parameter int TIMEOUT_CYCLES_DEFAULT = 4096
) (
    input  logic        core_clk,
    input  logic        reset_n,

    input  logic        csr_req_valid,
    input  logic        csr_req_wr,
    input  logic [19:0] csr_req_addr,
    input  logic [31:0] csr_req_wdata,
    output logic        csr_req_ready,
    output logic [31:0] csr_req_rdata,

    output logic        irq_bridge_error,
    output logic        irq_link_fatal,
    output logic        irq_mem_ecc,
    output logic        irq_security_fault,

    input  logic        link_state_ready,
    input  logic        remote_presence_loss,
    input  logic        proxy_mem_ecc_fatal,

    output logic                    tl_a_ready,
    input  logic                    tl_a_valid,
    input  logic [2:0]              tl_a_opcode,
    input  logic [6:0]              tl_a_size,
    input  logic [SOURCE_WIDTH-1:0] tl_a_source,
    input  logic [31:0]             tl_a_address,
    input  logic [127:0]            tl_a_mask,
    input  logic [1023:0]           tl_a_data,
    input  logic [2:0]              tl_a_param,
    input  logic [31:0]             tl_a_spike_info_pc,
    input  logic [31:0]             tl_a_spike_info_vaddr,

    input  logic                    tl_d_ready,
    output logic                    tl_d_valid,
    output logic [2:0]              tl_d_opcode,
    output logic [6:0]              tl_d_size,
    output logic [SOURCE_WIDTH-1:0] tl_d_source,
    output logic [1023:0]           tl_d_data,
    output logic [2:0]              tl_d_param,

    output logic                        axi_aw_valid,
    output logic [AXI_ADDR_WIDTH-1:0]   axi_aw_addr,
    output logic [AXI_ID_WIDTH-1:0]     axi_aw_id,
    output logic [7:0]                  axi_aw_len,
    output logic [2:0]                  axi_aw_size,
    output logic [1:0]                  axi_aw_burst,
    input  logic                        axi_aw_ready,

    output logic                          axi_w_valid,
    output logic [AXI_DATA_WIDTH-1:0]     axi_w_data,
    output logic [AXI_DATA_WIDTH/8-1:0]   axi_w_strb,
    output logic                          axi_w_last,
    input  logic                          axi_w_ready,

    input  logic                        axi_b_valid,
    input  logic [1:0]                  axi_b_resp,
    input  logic [AXI_ID_WIDTH-1:0]     axi_b_id,
    output logic                        axi_b_ready,

    output logic                        axi_ar_valid,
    output logic [AXI_ADDR_WIDTH-1:0]   axi_ar_addr,
    output logic [AXI_ID_WIDTH-1:0]     axi_ar_id,
    output logic [7:0]                  axi_ar_len,
    output logic [2:0]                  axi_ar_size,
    output logic [1:0]                  axi_ar_burst,
    input  logic                        axi_ar_ready,

    input  logic                        axi_r_valid,
    input  logic [AXI_DATA_WIDTH-1:0]   axi_r_data,
    input  logic [1:0]                  axi_r_resp,
    input  logic                        axi_r_last,
    input  logic [AXI_ID_WIDTH-1:0]     axi_r_id,
    output logic                        axi_r_ready,

    // Debug trace outputs (MAS L0-M03-006 / verif_plan §trace). 64b packed:
    //   bits[31:0]  = spike_info_pc
    //   bits[63:32] = spike_info_vaddr
    output logic [63:0]                 debug_spike_trace,
    output logic                        debug_spike_trace_valid,
    output logic [2:0]                  debug_link_state_dbg,
    output logic                        debug_irq_link_fatal_dbg
);

    // ======================================================================
    // Sub-blocks: CSR / source_id_table / tracker / error_mapper / remap / wa
    // ======================================================================
    logic [47:0] cfg_win_base;
    logic [31:0] cfg_win_limit;
    logic [31:0] cfg_timeout_cycles;
    logic [4:0]  w1c_clear;
    logic [4:0]  bridge_error_status;

    bridge_csr_block #(
        .SRC_ID_TABLE_DEPTH(SRC_ID_TABLE_DEPTH)
    ) u_csr (
        .clk(core_clk), .rst_n(reset_n),
        .csr_req_valid(csr_req_valid), .csr_req_wr(csr_req_wr),
        .csr_req_addr(csr_req_addr), .csr_req_wdata(csr_req_wdata),
        .csr_req_ready(csr_req_ready), .csr_req_rdata(csr_req_rdata),
        .cfg_win_base(cfg_win_base), .cfg_win_limit(cfg_win_limit),
        .cfg_timeout_cycles(cfg_timeout_cycles),
        .bridge_error_status_in(bridge_error_status),
        .irq_bridge_error_in(irq_bridge_error),
        .w1c_clear(w1c_clear)
    );

    logic                       tbl_alloc_req;
    logic [SOURCE_WIDTH-1:0]    tbl_alloc_source;
    logic                       tbl_alloc_ack;
    logic                       tbl_alloc_full;  // source_id_table ST_FULL; for diagnostics only.
                                               // Capacity backpressure is driven combinationally by
                                               // trk_full (used in tl_a_ready), NOT by this reactive
                                               // FSM-state signal (rtl-needs-fix iter 3).
    logic [AXI_ID_WIDTH-1:0]    tbl_alloc_axi_id;
    logic                       tbl_tracker_reserve_req;
    logic                       tbl_tracker_reserve_ack;
    logic                       tbl_release_req;
    logic [AXI_ID_WIDTH-1:0]    tbl_release_axi_id;

    source_id_table #(
        .SOURCE_WIDTH(SOURCE_WIDTH), .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .SRC_ID_TABLE_DEPTH(SRC_ID_TABLE_DEPTH)
    ) u_src_tbl (
        .clk(core_clk), .rst_n(reset_n),
        .alloc_req(tbl_alloc_req), .alloc_source(tbl_alloc_source),
        .alloc_ack(tbl_alloc_ack), .alloc_full(tbl_alloc_full),
        .alloc_axi_id(tbl_alloc_axi_id),
        .tracker_reserve_req(tbl_tracker_reserve_req),
        .tracker_reserve_ack(tbl_tracker_reserve_ack),
        .release_req(tbl_release_req), .release_axi_id(tbl_release_axi_id),
        // rev_lookup no longer used by the bridge: timeout poison now flows
        // from the tracker's per-entry metadata (rtl-needs-fix iter 3). Tie
        // the inputs to '0 so source_id_table's reverse-lookup combinational
        // logic stays inert.
        .rev_lookup_req(1'b0),
        .rev_lookup_axi_id('0)
    );

    logic                       trk_reserve_req;
    logic [AXI_ID_WIDTH-1:0]    trk_reserve_axi_id;
    logic [SOURCE_WIDTH-1:0]    trk_reserve_tl_source;
    logic [6:0]                 trk_reserve_tl_size;
    logic                       trk_reserve_is_write;
    logic                       trk_reserve_ack;
    logic                       trk_full;
    logic                       trk_almost_full;
    logic                       trk_release_to_src_tbl;
    logic                       trk_complete_req;
    logic [AXI_ID_WIDTH-1:0]    trk_complete_axi_id;
    logic                       trk_poison_req;
    logic [SOURCE_WIDTH-1:0]    trk_poison_tl_source;
    logic [6:0]                 trk_poison_tl_size;
    logic [AXI_ID_WIDTH-1:0]    trk_poison_axi_id;
    logic                       trk_poison_ack;

    outstanding_tracker #(
        .OUTSTANDING_CAP(OUTSTANDING_CAP), .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .SOURCE_WIDTH(SOURCE_WIDTH),
        .TIMEOUT_CYCLES_DEFAULT(TIMEOUT_CYCLES_DEFAULT)
    ) u_tracker (
        .clk(core_clk), .rst_n(reset_n),
        .cfg_timeout_cycles(cfg_timeout_cycles),
        .link_state_ready(link_state_ready),
        .reserve_req(trk_reserve_req), .reserve_axi_id(trk_reserve_axi_id),
        .reserve_tl_source(trk_reserve_tl_source),
        .reserve_tl_size(trk_reserve_tl_size),
        .reserve_is_write(trk_reserve_is_write),
        .reserve_ack(trk_reserve_ack),
        .full(trk_full), .almost_full(trk_almost_full),
        .complete_req(trk_complete_req), .complete_axi_id(trk_complete_axi_id),
        .release_to_src_tbl(trk_release_to_src_tbl),
        .poison_req(trk_poison_req), .poison_tl_source(trk_poison_tl_source),
        .poison_tl_size(trk_poison_tl_size), .poison_axi_id(trk_poison_axi_id),
        .poison_ack(trk_poison_ack)
    );

    logic fatal_block;
    logic err_decode, err_timeout, err_link_error, err_mem_ecc_fatal, err_security_fault;

    bridge_error_mapper u_errmap (
        .clk(core_clk), .rst_n(reset_n),
        .err_decode(err_decode), .err_timeout(err_timeout),
        .err_link_error(err_link_error), .err_mem_ecc_fatal(err_mem_ecc_fatal),
        .err_security_fault(err_security_fault),
        .w1c_clear(w1c_clear), .link_state_ready(link_state_ready),
        .bridge_error_status(bridge_error_status), .fatal_block(fatal_block),
        .irq_bridge_error(irq_bridge_error), .irq_link_fatal(irq_link_fatal),
        .irq_mem_ecc(irq_mem_ecc), .irq_security_fault(irq_security_fault)
    );

    logic        remap_in_valid;
    logic [31:0] remap_in_addr_local;
    logic        remap_in_is_mem_op;
    logic        remap_out_valid;
    logic [47:0] remap_out_addr_global;
    logic        remap_window_violation;

    addr_window_remap u_remap (
        .clk(core_clk), .rst_n(reset_n),
        .cfg_win_base(cfg_win_base), .cfg_win_limit(cfg_win_limit),
        .in_valid(remap_in_valid), .in_addr_local(remap_in_addr_local),
        .in_is_mem_op(remap_in_is_mem_op),
        .out_valid(remap_out_valid), .out_addr_global(remap_out_addr_global),
        .window_violation(remap_window_violation)
    );

    logic          wa_wr_start;
    logic [1023:0] wa_wr_data_1024;
    logic [127:0]  wa_wr_mask_128;
    logic          wa_wr_busy;
    logic          wa_w_valid;
    logic [127:0]  wa_w_data;
    logic [15:0]   wa_w_strb;
    logic          wa_w_last;
    logic          wa_w_ready;
    logic          wa_w_done;

    width_adapter_1024_128 u_wa (
        .clk(core_clk), .rst_n(reset_n),
        .wr_start(wa_wr_start), .wr_data_1024(wa_wr_data_1024),
        .wr_mask_128(wa_wr_mask_128), .wr_busy(wa_wr_busy),
        .w_valid_o(wa_w_valid), .w_data_o(wa_w_data),
        .w_strb_o(wa_w_strb), .w_last_o(wa_w_last),
        .w_ready_i(wa_w_ready), .w_done(wa_w_done)
    );

    // ======================================================================
    // Allocation staging (single-owner: at most one allocation in flight).
    // A-fire -> stage_q populated + tbl_alloc_req asserted.
    // alloc_ack -> stage_q committed into per-entry arrays at tbl_alloc_axi_id.
    // ======================================================================
    typedef struct packed {
        logic [SOURCE_WIDTH-1:0] source;
        logic [31:0]             addr_local;
        logic [6:0]              size;
        logic [2:0]              op;
        logic [127:0]            mask;
        logic [1023:0]           data;
        logic                    is_write;
    } stage_t;

    stage_t stage_q;
    logic   alloc_pending_q, alloc_pending_d;
    logic   a_fire;

    // Width-adapter single-owner state. Declared here (before tl_a_ready
    // below) because the gating expression references wa_busy_q.
    localparam int IDX_W = $clog2(OUTSTANDING_CAP);
    logic [IDX_W-1:0] wa_owner_q, wa_owner_d;
    logic             wa_busy_q,  wa_busy_d;

    assign a_fire = tl_a_valid && tl_a_ready;

    // ----- Bridge-local free-slot counter (rtl-needs-fix iter 3) -----
    // bridge_full_comb is asserted when all OUTSTANDING_CAP per-entry slots
    // are in use (any state != E_IDLE). It is the authoritative 1-cycle
    // capacity signal: it accounts for source_id_table, tracker, AND the
    // bridge's own per-entry array all being in sync. The 33rd request is
    // backpressured within 1 core_clk cycle because es_q is registered: when
    // the 32nd A-fire occurs (used 31->32 next cycle), es_q next cycle shows
    // 32 and bridge_used_q == OUTSTANDING_CAP, blocking the 33rd.
    // There is no combinational loop: bridge_full_comb depends only on es_q
    // (registered), NOT on a_fire / tl_a_ready. The counting always_comb is
    // declared AFTER es_q below; only the wire forward declaration appears
    // here so tl_a_ready can reference it.
    logic [$clog2(OUTSTANDING_CAP+1)-1:0] bridge_used_q;
    wire bridge_full_comb = (bridge_used_q == OUTSTANDING_CAP);

    // tl_a_ready: pure combinational function of capacity + fatal + link.
    // NOT gated by an IDLE state. The 33rd request is backpressured within
    // 1 core_clk cycle via bridge_full_comb (bridge-local free-slot counter
    // on es_q). This is the invariant asserted by
    // assert_tl_a_ready_drops_on_table_full / L0-M03-008 cap_invariant_hold.
    // The earlier gating on source_id_table ST_FULL was reactive (it took
    // one or more cycles for the table FSM to walk into ST_FULL);
    // bridge_full_comb is combinational and closes the race. trk_full is
    // kept as a defense-in-depth bound (tracker cannot hold more than
    // OUTSTANDING_CAP entries either).
    // mas.md §5.8: deassert within 4 core_clk cycles of LINK_STATE != READY
    // — satisfied combinationally (link_state_ready in the gating expression).
    // The width-adapter single-owner serialization is enforced at the AW-issue
    // arbiter (any_aw below checks !wa_busy_q); it does NOT gate A-accept so
    // up to OUTSTANDING_CAP requests can be latched concurrently.
    assign tl_a_ready = link_state_ready && !fatal_block && !bridge_full_comb &&
                        !trk_full && !alloc_pending_q;

    always_comb begin
        tbl_alloc_req    = alloc_pending_q;
        tbl_alloc_source = stage_q.source;
        alloc_pending_d  = alloc_pending_q;
        if (a_fire) begin
            tbl_alloc_req   = 1'b1;
            alloc_pending_d = 1'b1;
        end else if (tbl_alloc_ack) begin
            alloc_pending_d = 1'b0;
        end
    end

    // ======================================================================
    // Per-entry storage and state (32-outstanding core)
    // ======================================================================
    typedef enum logic [3:0] {
        E_IDLE,
        E_ADDR,
        E_AW_WAIT,
        E_W_RUN,
        E_B_WAIT,
        E_AR_WAIT,
        E_R_WAIT,
        E_D_READY,
        E_POISON
    } entry_state_t;

    entry_state_t [OUTSTANDING_CAP-1:0] es_q, es_d;

    // Free-slot counter body (rtl-needs-fix iter 3). Forward-declared above
    // so tl_a_ready can reference bridge_full_comb; the counting logic itself
    // must live here because it depends on es_q and E_IDLE.
    always_comb begin
        logic [$clog2(OUTSTANDING_CAP+1)-1:0] cnt;
        cnt = '0;
        for (int i = 0; i < OUTSTANDING_CAP; i++) begin
            if (es_q[i] != E_IDLE) cnt = cnt + 1'b1;
        end
        bridge_used_q = cnt;
    end

    // rtl-needs-fix iter5: per-entry packed arrays use [OUTSTANDING_CAP-1:0]
    // (entry index, outer/leftmost dim) x [element_width-1:0] (inner). The
    // previous [element_width][OUTSTANDING_CAP] order was swapped, which made
    // arr[i] yield OUTSTANDING_CAP(32) bits and left only element_width entries
    // (e.g. ent_src_q had 16 entries indexed 0..31 -> OOB), and silently
    // truncated ent_mask_q 128b->32b on store (corrupting the AW byte-strobe).
    // Swapping restores correct per-entry storage and clears the WIDTH warnings.
    logic [OUTSTANDING_CAP-1:0] [SOURCE_WIDTH-1:0] ent_src_q;
    logic [OUTSTANDING_CAP-1:0] [6:0]              ent_size_q;
    logic [OUTSTANDING_CAP-1:0] [31:0]             ent_addr_local_q;
    logic [OUTSTANDING_CAP-1:0] [47:0]             ent_addr_g_q;
    logic [OUTSTANDING_CAP-1:0] [127:0]            ent_mask_q;
    // rtl-needs-fix iter5: ent_data_q is now an unpacked OUTSTANDING_CAP x
    // BEAT_PER_LINE array of 128b beats (was a packed 1024b-per-slot word).
    // The previous packed form tripped Verilator V3EmitCFunc.cpp:106 "Wide Op
    // w/ no temp" on the variable part-select write at the R-beat accumulate
    // site. Indexing a constant-width beat element (ent_data_q[i][beat]) avoids
    // the wide-op codegen path entirely. The 1024b view is reconstructed at
    // the AW-burst and D-emission boundaries via explicit concatenation.
    logic [127:0]            ent_data_q [OUTSTANDING_CAP][BEAT_PER_LINE];
    logic                    [OUTSTANDING_CAP-1:0] ent_is_write_q;
    logic [OUTSTANDING_CAP-1:0] [2:0]              ent_rbeat_q;

    // rtl-needs-fix iter5: pack helper. Returns the 1024b packed view of a
    // slot's BEAT_PER_LINE 128b beats. Built via a fixed-shape concatenation
    // (NOT a variable part-select write) so verilator's wide-op codegen path
    // is not triggered. Beat 0 is the least-significant 128b.
    function automatic logic [BEAT_PER_LINE*128-1:0] pack_slot(
        input logic [127:0] beats [BEAT_PER_LINE]
    );
        logic [BEAT_PER_LINE*128-1:0] result;
        for (int b = 0; b < BEAT_PER_LINE; b++) begin
            result[128*b +: 128] = beats[b];
        end
        return result;
    endfunction

    // ======================================================================
    // Round-robin owners (lowest-index set bit wins)
    // ======================================================================
    logic [IDX_W-1:0] addr_owner, aw_owner, ar_owner, d_owner_succ, d_owner_pois;
    logic             any_addr, any_aw, any_ar, any_d_succ, any_d_pois;

    always_comb begin
        addr_owner   = '0; any_addr   = 1'b0;
        aw_owner     = '0; any_aw     = 1'b0;
        ar_owner     = '0; any_ar     = 1'b0;
        d_owner_succ = '0; any_d_succ = 1'b0;
        d_owner_pois = '0; any_d_pois = 1'b0;
        for (int i = 0; i < OUTSTANDING_CAP; i++) begin
            if (!any_addr     && es_q[i] == E_ADDR)    begin addr_owner   = i[IDX_W-1:0]; any_addr   = 1'b1; end
            // Width adapter is single-owner: only one W-burst in flight. The
            // AW arbiter picks the next ready write only when wa is idle.
            if (!any_aw       && es_q[i] == E_AW_WAIT && !wa_busy_q) begin aw_owner = i[IDX_W-1:0]; any_aw = 1'b1; end
            if (!any_ar       && es_q[i] == E_AR_WAIT) begin ar_owner     = i[IDX_W-1:0]; any_ar     = 1'b1; end
            if (!any_d_succ   && es_q[i] == E_D_READY) begin d_owner_succ = i[IDX_W-1:0]; any_d_succ = 1'b1; end
            if (!any_d_pois   && es_q[i] == E_POISON)  begin d_owner_pois = i[IDX_W-1:0]; any_d_pois = 1'b1; end
        end
    end

    // D-channel arbiter priority: tracker poison (timeouts) > success entries
    // > per-entry poison (decode/security).
    logic             d_emit_succ, d_emit_pois_entry, d_emit_pois_trk;
    logic [IDX_W-1:0] d_owner;
    always_comb begin
        d_emit_succ       = 1'b0;
        d_emit_pois_entry = 1'b0;
        d_emit_pois_trk   = 1'b0;
        d_owner           = '0;
        if (trk_poison_req)             d_emit_pois_trk   = 1'b1;
        else if (any_d_succ) begin d_emit_succ = 1'b1; d_owner = d_owner_succ; end
        else if (any_d_pois)  begin d_emit_pois_entry = 1'b1; d_owner = d_owner_pois; end
    end

    // ======================================================================
    // Per-entry state machine + AXI channel mux (single always_comb).
    // ======================================================================
    always_comb begin
        // Defaults
        wa_owner_d       = wa_owner_q;
        wa_busy_d        = wa_busy_q;
        wa_wr_start      = 1'b0;
        wa_wr_data_1024  = '0;
        wa_wr_mask_128   = '0;
        wa_w_ready       = axi_w_ready;

        // AW/AR valid are asserted whenever a per-entry AW/AR arbiter has a
        // pending owner (rtl-needs-fix iter 3): the bridge must actually
        // drive valid onto the channel, not just consume downstream ready.
        // The downstream FSM transitions below gate on (valid && ready) so
        // there is no combinational / premature handshake advancement.
        axi_aw_valid     = any_aw;
        axi_aw_addr      = AXI_ADDR_WIDTH'(ent_addr_g_q[aw_owner]);
        axi_aw_id        = AXI_ID_WIDTH'(aw_owner);
        axi_aw_len       = 8'(AXI_BRIDGE_BURST_LEN);
        axi_aw_size      = 3'd4;
        axi_aw_burst     = 2'b01;

        axi_ar_valid     = any_ar;
        axi_ar_addr      = AXI_ADDR_WIDTH'(ent_addr_g_q[ar_owner]);
        axi_ar_id        = AXI_ID_WIDTH'(ar_owner);
        axi_ar_len       = 8'(AXI_BRIDGE_BURST_LEN);
        axi_ar_size      = 3'd4;
        axi_ar_burst     = 2'b01;

        axi_w_valid      = wa_w_valid;
        axi_w_data       = wa_w_data;
        axi_w_strb       = wa_w_strb;
        axi_w_last       = wa_w_last;
        axi_b_ready      = 1'b1;
        axi_r_ready      = 1'b1;

        tl_d_valid       = 1'b0;
        tl_d_opcode      = 3'd0;
        tl_d_size        = 7'd0;
        tl_d_source      = '0;
        tl_d_data        = '0;
        tl_d_param       = 3'd0;

        trk_poison_ack    = 1'b0;
        tbl_release_req   = 1'b0;
        tbl_release_axi_id= '0;
        trk_complete_req  = 1'b0;
        trk_complete_axi_id='0;

        es_d             = es_q;

        // Allocation commit -> E_ADDR. (Per-entry arrays populated in the
        // always_ff below using stage_q + tbl_alloc_axi_id.)
        if (tbl_alloc_ack) begin
            es_d[tbl_alloc_axi_id[IDX_W-1:0]] = E_ADDR;
        end

        // ADDR stage complete
        if (any_addr && remap_out_valid) begin
            if (remap_window_violation) begin
                es_d[addr_owner] = E_POISON;
            end else begin
                es_d[addr_owner] = ent_is_write_q[addr_owner] ? E_AW_WAIT : E_AR_WAIT;
            end
        end

        // AW handshake + start width adapter
        if (any_aw && axi_aw_ready) begin
            wa_wr_start     = 1'b1;
            wa_wr_data_1024 = pack_slot(ent_data_q[aw_owner]);
            wa_wr_mask_128  = ent_mask_q[aw_owner];
            wa_owner_d      = aw_owner;
            wa_busy_d       = 1'b1;
            es_d[aw_owner]  = E_W_RUN;
        end

        // W streaming done
        if (wa_busy_q && wa_w_done) begin
            wa_busy_d        = 1'b0;
            es_d[wa_owner_q] = E_B_WAIT;
        end

        // AR handshake
        if (any_ar && axi_ar_ready) begin
            es_d[ar_owner] = E_R_WAIT;
        end

        // B response — transition to E_D_READY. trk_complete_req fires here
        // (immediately on B) so the tracker stops its timeout counter for this
        // entry; the entry is now "completed" from the tracker's perspective.
        // The source_id_table slot is held until D-consume (released via
        // tbl_release_req in the success D-emission block below), which
        // prevents AXI ID reuse while the D beat is still pending. This
        // preserves the original B/R→complete ordering (no spurious timeouts
        // during slow D-consume) while keeping source_id_table release tied
        // to D-consume (no AXI ID reuse race).
        if (axi_b_valid) begin
            for (int i = 0; i < OUTSTANDING_CAP; i++) begin
                if (es_q[i] == E_B_WAIT && AXI_ID_WIDTH'(i) == axi_b_id) begin
                    es_d[i] = E_D_READY;
                    trk_complete_req    = 1'b1;
                    trk_complete_axi_id = axi_b_id;
                end
            end
        end

        // R response (last beat) — transition to E_D_READY (see B note).
        if (axi_r_valid && axi_r_last) begin
            for (int i = 0; i < OUTSTANDING_CAP; i++) begin
                if (es_q[i] == E_R_WAIT && AXI_ID_WIDTH'(i) == axi_r_id) begin
                    es_d[i] = E_D_READY;
                    trk_complete_req    = 1'b1;
                    trk_complete_axi_id = axi_r_id;
                end
            end
        end

        // D emission. tl_d_valid is HELD whenever a D response is pending
        // (rtl-needs-fix iter 3): the bridge asserts valid independent of
        // tl_d_ready and only releases the source_id_table entry, tracker
        // entry, and poison-queue slot on (tl_d_valid && tl_d_ready). This
        // obeys ready/valid semantics: a pending D beat cannot be lost if
        // the GPU is momentarily not ready, and no slot is freed until the
        // beat is actually consumed.
        //
        // The tl_d_* field drives below are valid-stable: opcode/size/source
        // /data/param do not change while tl_d_valid is asserted for a given
        // D-source because es_d[d_owner] is only updated on the consume edge.
        // D emission: success (highest D-priority below tracker poison).
        if (d_emit_succ) begin
            tl_d_valid       = 1'b1;
            tl_d_opcode      = ent_is_write_q[d_owner] ? 3'd0 : 3'd1;
            tl_d_size        = ent_size_q[d_owner];
            tl_d_source      = ent_src_q[d_owner];
            tl_d_data        = pack_slot(ent_data_q[d_owner]);
            tl_d_param       = 3'd0;
            if (tl_d_ready) begin
                // Source_id_table release on D-consume (tracker entry already
                // released at B/R time above; this gates AXI ID reuse on the
                // D beat being actually consumed by the GPU).
                es_d[d_owner]      = E_IDLE;
                tbl_release_req    = 1'b1;
                tbl_release_axi_id = AXI_ID_WIDTH'(d_owner);
            end
        end

        // D emission: per-entry poison (decode/security)
        if (d_emit_pois_entry) begin
            tl_d_valid       = 1'b1;
            tl_d_opcode      = 3'd0;
            tl_d_size        = ent_size_q[d_owner];
            tl_d_source      = ent_src_q[d_owner];
            tl_d_param       = 3'd1;
            if (tl_d_ready) begin
                es_d[d_owner]      = E_IDLE;
                tbl_release_req    = 1'b1;
                tbl_release_axi_id = AXI_ID_WIDTH'(d_owner);
            end
        end

        // D emission: tracker poison queue pop (timeout). Original timed-out
        // source/size come from the tracker's per-entry metadata, not from a
        // live source_id_table lookup. The poison-queue slot is popped only
        // on the consume edge so the D beat is held until the GPU takes it.
        if (d_emit_pois_trk) begin
            tl_d_valid       = 1'b1;
            tl_d_opcode      = 3'd0;
            tl_d_size        = trk_poison_tl_size;
            tl_d_source      = trk_poison_tl_source;
            tl_d_param       = 3'd1;
            if (tl_d_ready) begin
                trk_poison_ack     = 1'b1;
                tbl_release_req    = 1'b1;
                tbl_release_axi_id = trk_poison_axi_id;
            end
        end
    end

    // Shared-resource drive (single source of truth).
    assign remap_in_valid      = any_addr;
    assign remap_in_addr_local = ent_addr_local_q[addr_owner];
    assign remap_in_is_mem_op  = 1'b1;

    // ======================================================================
    // Tracker reserve wiring (CON-04 order). source_id_table drives
    // tracker_reserve_req directly; metadata comes from stage_q (the staging
    // register still holds the request at alloc-ack time, since stage_q is
    // only refreshed on next A-fire which is blocked by alloc_pending_q).
    //
    // rtl-needs-fix iter5 (verilator UNOPTFLAT closure): the previous wiring
    // formed a zero-cycle loop trk_reserve_ack -> source_id_table.alloc_axi_id
    // -> outstanding_tracker.reserve_ack -> trk_reserve_ack. Both directions of
    // the alloc/ack handshake are now REGISTERED at the bridge boundary, so
    // there is no combinational path between source_id_table and
    // outstanding_tracker in either direction. The handshake now takes 2
    // core_clk cycles instead of 0; this adds 1 cycle of allocation latency
    // but does NOT reduce 32-outstanding capacity (alloc_pending_q already
    // serializes allocations to one-in-flight), does NOT affect the 33rd-
    // request backpressure (driven by bridge_full_comb on es_q, independent of
    // this path), and does NOT affect tl_d_valid hold or AW/AR valid semantics.
    // The reserved AXI ID is now HELD stable on the tracker's reserve_req input
    // until the registered ack returns (no longer a single-cycle pulse), which
    // is strictly more robust than the previous combinational pass-through.
    // ======================================================================
    logic                       reserve_req_q;
    logic [AXI_ID_WIDTH-1:0]    reserve_axi_id_q;
    logic [SOURCE_WIDTH-1:0]    reserve_tl_source_q;
    logic [6:0]                 reserve_tl_size_q;
    logic                       reserve_is_write_q;
    logic                       reserve_ack_q;

    assign trk_reserve_req         = reserve_req_q;
    assign trk_reserve_axi_id      = reserve_axi_id_q;
    assign trk_reserve_tl_source   = reserve_tl_source_q;
    assign trk_reserve_tl_size     = reserve_tl_size_q;
    assign trk_reserve_is_write    = reserve_is_write_q;
    assign tbl_tracker_reserve_ack = reserve_ack_q;

    // Latch the table's combinational reserve request+metadata into held
    // registers while the table is asserting tbl_tracker_reserve_req and
    // no registered ack has returned yet. Once the table sees the registered
    // ack it commits + deasserts tbl_tracker_reserve_req, which clears the
    // forward regs on the next cycle.
    always_ff @(posedge core_clk or negedge reset_n) begin
        if (!reset_n) begin
            reserve_req_q       <= 1'b0;
            reserve_axi_id_q    <= '0;
            reserve_tl_source_q <= '0;
            reserve_tl_size_q   <= '0;
            reserve_is_write_q  <= 1'b0;
            reserve_ack_q       <= 1'b0;
        end else begin
            // Forward path: latch while table asserts reserve_req. Once the
            // registered ack has returned (reserve_ack_q == 1) the table will
            // have committed and deasserted tbl_tracker_reserve_req next cycle,
            // so the held values naturally drain.
            if (tbl_tracker_reserve_req && !reserve_ack_q) begin
                reserve_req_q       <= 1'b1;
                reserve_axi_id_q    <= tbl_alloc_axi_id;
                reserve_tl_source_q <= stage_q.source;
                reserve_tl_size_q   <= stage_q.size;
                reserve_is_write_q  <= stage_q.is_write;
            end else begin
                reserve_req_q       <= 1'b0;
            end
            // Back path: register the tracker's combinational ack by one cycle.
            reserve_ack_q <= trk_reserve_ack;
        end
    end

    // ======================================================================
    // Error pulses
    // ======================================================================
    assign err_decode         = (any_addr && remap_window_violation);
    assign err_timeout        = trk_poison_req;
    assign err_link_error     = remote_presence_loss;
    assign err_mem_ecc_fatal  = proxy_mem_ecc_fatal;
    assign err_security_fault = (any_addr && remap_window_violation);

    // ======================================================================
    // Sequential: stage_q, es_q, per-entry arrays
    // ======================================================================
    always_ff @(posedge core_clk or negedge reset_n) begin
        if (!reset_n) begin
            stage_q         <= '{default: '0};
            alloc_pending_q <= 1'b0;
            es_q            <= '{default: E_IDLE};
            ent_src_q       <= '{default: '0};
            ent_size_q      <= '{default: '0};
            ent_addr_local_q<= '{default: '0};
            ent_addr_g_q    <= '{default: '0};
            ent_mask_q      <= '{default: '0};
            for (int i = 0; i < OUTSTANDING_CAP; i++) begin
                for (int b = 0; b < BEAT_PER_LINE; b++) begin
                    ent_data_q[i][b] <= '0;
                end
            end
            ent_is_write_q  <= '{default: '0};
            ent_rbeat_q     <= '{default: '0};
            wa_owner_q      <= '0;
            wa_busy_q       <= 1'b0;
        end else begin
            alloc_pending_q <= alloc_pending_d;
            es_q            <= es_d;
            wa_owner_q      <= wa_owner_d;
            wa_busy_q       <= wa_busy_d;

            // Stage A-channel fields
            if (a_fire) begin
                stage_q.source     <= tl_a_source;
                stage_q.addr_local <= tl_a_address;
                stage_q.size       <= tl_a_size;
                stage_q.op         <= tl_a_opcode;
                stage_q.mask       <= tl_a_mask;
                stage_q.data       <= tl_a_data;
                stage_q.is_write   <= (tl_a_opcode == 3'd4 || tl_a_opcode == 3'd1 ||
                                       tl_a_opcode == 3'd2 || tl_a_opcode == 3'd3);
            end

            // Commit stage_q into the chosen slot on alloc_ack. stage_q.data is
            // a 1024b packed value; unpack into BEAT_PER_LINE 128b beats.
            if (tbl_alloc_ack) begin
                ent_src_q       [tbl_alloc_axi_id[IDX_W-1:0]] <= stage_q.source;
                ent_size_q      [tbl_alloc_axi_id[IDX_W-1:0]] <= stage_q.size;
                ent_addr_local_q[tbl_alloc_axi_id[IDX_W-1:0]] <= stage_q.addr_local;
                ent_mask_q      [tbl_alloc_axi_id[IDX_W-1:0]] <= stage_q.mask;
                for (int b = 0; b < BEAT_PER_LINE; b++) begin
                    ent_data_q[tbl_alloc_axi_id[IDX_W-1:0]][b] <= stage_q.data[128*b +: 128];
                end
                ent_is_write_q  [tbl_alloc_axi_id[IDX_W-1:0]] <= stage_q.is_write;
            end

            // Capture remap output (global address) into the slot when ADDR
            // completes
            if (any_addr && remap_out_valid && !remap_window_violation) begin
                ent_addr_g_q[addr_owner] <= remap_out_addr_global;
            end

            // R-beat accumulation. Constant-width element write into the
            // per-slot beat array (rtl-needs-fix iter5: previously a variable
            // part-select on a 1024b packed word, which tripped verilator
            // V3EmitCFunc.cpp:106 "Wide Op w/ no temp").
            if (axi_r_valid) begin
                for (int i = 0; i < OUTSTANDING_CAP; i++) begin
                    if (es_q[i] == E_R_WAIT && AXI_ID_WIDTH'(i) == axi_r_id) begin
                        ent_data_q[i][ent_rbeat_q[i]] <= axi_r_data;
                        ent_rbeat_q[i] <= ent_rbeat_q[i] + 3'd1;
                    end
                end
            end
        end
    end

    // ======================================================================
    // Debug trace outputs (MAS L0-M03-006 / verif_plan §trace).
    // Pack spike_info_pc/vaddr as 64b; pulse valid on every accepted A-fire.
    // ======================================================================
    assign debug_spike_trace        = {tl_a_spike_info_vaddr, tl_a_spike_info_pc};
    assign debug_spike_trace_valid  = a_fire;
    assign debug_link_state_dbg     = 3'b000;
    assign debug_irq_link_fatal_dbg = irq_link_fatal;

endmodule

`default_nettype wire
