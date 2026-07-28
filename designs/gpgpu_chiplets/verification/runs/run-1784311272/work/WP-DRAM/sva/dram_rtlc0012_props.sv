// =============================================================================
// dram_rtlc0012_props.sv
// WP-DRAM formal properties for RTL-C-0012
// Designed for JasperGold elaboration against dram_stack_controller module.
//
// rtl_candidate_id : RTL-C-0012
// run_tag          : run-1784311272
// package_id       : WP-DRAM
//
// Properties:
//   P-D001a  capture_on_accept       — txn_valid_q[slot] set cycle after AW-accept
//   P-D001b  id_captured_on_accept   — txn_id_q[slot] == awid one cycle after AW-accept
//   P-D001c  len_captured_on_accept  — txn_len_q[slot] == awlen one cycle after AW-accept
//   P-D001d  stability_during_occupied — txn_id_q/txn_len_q stable while txn_valid_q[s]
//   P-D001e  retire_on_b_completion  — txn_valid_q[s] clears after B handshake
//   P-8W-a   eight_w_bound           — wr_pending_count_q==8 implies !axi_awready
//   P-8W-b   awready_gate            — axi_awready de-asserts when wr_pending_count_q>=8
//   P-NBA-a  count_increments_on_alloc — alloc_wr_this_cycle && !free_wr_this_cycle -> +1
//   P-NBA-b  count_decrements_on_free  — free_wr_this_cycle && !alloc_wr_this_cycle -> -1
//   P-NBA-c  count_holds_on_collision  — alloc && free simultaneously -> count unchanged
//   P-NBA-d  id_length_conservation  — wr_pending_count_q always <= 8
// =============================================================================

`default_nettype none

// Bind-style property wrapper — Jasper can elaborate this as a checker module.
// Usage: jg -elaborate -top dram_stack_controller -bbox_m dram_stack_blackbox
//            -f file_list.f -sva_mode checker
//        The checker uses $global_clock and assumes clk_mem / rst_mem_n from DUT.

module dram_rtlc0012_props
    import dram_rtlc0012_pkg::*;
#(
    parameter int unsigned AXI_TXN_SLOTS = 24
) (
    input logic clk_mem,
    input logic rst_mem_n,

    // AXI AW channel (inputs to DUT — sampled here for properties)
    input logic        axi_awvalid,
    input logic        axi_awready,
    input logic [7:0]  axi_awid,
    input logic [3:0]  axi_awlen,

    // AXI B channel
    input logic        axi_bvalid,
    input logic        axi_bready,
    input logic [7:0]  axi_bid,

    // RTL-C-0012 internal state (from DUT internals via bind or direct port)
    input logic        txn_valid_q_0,      // txn_valid_q[0]
    input logic [7:0]  txn_id_q_0,         // txn_id_q[0]
    input logic [3:0]  txn_len_q_0,        // txn_len_q[0]
    input logic [3:0]  wr_pending_count_q,

    // Combinational signals exposed for collision property
    input logic        alloc_wr_this_cycle,
    input logic        free_wr_this_cycle
);

    // -----------------------------------------------------------------------
    // Default clock/reset for all properties
    // -----------------------------------------------------------------------
    default clocking dram_clk @(posedge clk_mem); endclocking
    default disable iff (!rst_mem_n);

    // -----------------------------------------------------------------------
    // P-D001a: After an AW-accept cycle, txn_valid_q[0] becomes 1 within 2
    // cycles (the controller buffers AW then allocates on the next free-slot
    // search cycle — at most 1 extra cycle).
    // Note: This property uses slot-0 as a representative slot; full
    // multi-slot coverage belongs to simulation (OBL-D001a).
    // -----------------------------------------------------------------------
    property capture_on_accept;
        (axi_awvalid && axi_awready) |-> ##[1:3] (|txn_valid_q_0);
    endproperty
    P_D001a_capture: assert property (capture_on_accept)
        else $error("P-D001a: txn_valid_q[0] not set within 3 cycles of AW-accept");

    // -----------------------------------------------------------------------
    // P-D001b: ID captured at slot allocation matches the accepted awid.
    // When AW is accepted (awvalid && awready), the id is latched into aw_id_q
    // first, then written to txn_id_q[free_slot] one cycle later.
    // Modeled here via slot-0 probe.
    // -----------------------------------------------------------------------
    property id_captured_on_accept;
        logic [7:0] saved_id;
        (axi_awvalid && axi_awready, saved_id = axi_awid)
        |-> ##[1:3] (txn_valid_q_0 && txn_id_q_0 == saved_id);
    endproperty
    P_D001b_id_captured: assert property (id_captured_on_accept)
        else $error("P-D001b: txn_id_q[0] does not match awid after AW-accept");

    // -----------------------------------------------------------------------
    // P-D001c: Length captured at slot allocation matches the accepted awlen.
    // -----------------------------------------------------------------------
    property len_captured_on_accept;
        logic [3:0] saved_len;
        (axi_awvalid && axi_awready, saved_len = axi_awlen)
        |-> ##[1:3] (txn_valid_q_0 && txn_len_q_0 == saved_len);
    endproperty
    P_D001c_len_captured: assert property (len_captured_on_accept)
        else $error("P-D001c: txn_len_q[0] does not match awlen after AW-accept");

    // -----------------------------------------------------------------------
    // P-D001d: While a slot is occupied (txn_valid_q[0]==1), id and len
    // must remain stable — no overwrite of a live slot.
    // -----------------------------------------------------------------------
    property stability_during_occupied;
        txn_valid_q_0 |-> $stable(txn_id_q_0) && $stable(txn_len_q_0);
    endproperty
    P_D001d_stability: assert property (stability_during_occupied)
        else $error("P-D001d: txn_id_q/txn_len_q changed while slot occupied");

    // -----------------------------------------------------------------------
    // P-D001e: After a B-channel handshake for id matching txn_id_q[0],
    // txn_valid_q[0] must clear within 1 cycle.
    // -----------------------------------------------------------------------
    property retire_on_b_completion;
        (axi_bvalid && axi_bready && txn_valid_q_0 && (txn_id_q_0 == axi_bid))
        |-> ##1 !txn_valid_q_0;
    endproperty
    P_D001e_retire: assert property (retire_on_b_completion)
        else $error("P-D001e: txn_valid_q[0] not cleared after B handshake");

    // -----------------------------------------------------------------------
    // P-8W-a: When wr_pending_count_q == 8, axi_awready must be deasserted.
    // This is the fundamental 8W backpressure invariant.
    // -----------------------------------------------------------------------
    property eight_w_bound;
        (wr_pending_count_q == 4'd8) |-> !axi_awready;
    endproperty
    P_8W_a_bound: assert property (eight_w_bound)
        else $error("P-8W-a: axi_awready asserted when wr_pending_count_q==8");

    // -----------------------------------------------------------------------
    // P-8W-b: wr_pending_count_q is always <= 8 (cannot exceed the cap).
    // -----------------------------------------------------------------------
    property count_bounded;
        wr_pending_count_q <= 4'd8;
    endproperty
    P_8W_b_bounded: assert property (count_bounded)
        else $error("P-8W-b: wr_pending_count_q exceeded 8");

    // -----------------------------------------------------------------------
    // P-NBA-a: Alloc without concurrent free increments count by exactly 1.
    // -----------------------------------------------------------------------
    property count_increments_on_alloc;
        (alloc_wr_this_cycle && !free_wr_this_cycle && wr_pending_count_q < 4'd8)
        |=> (wr_pending_count_q == $past(wr_pending_count_q) + 4'd1);
    endproperty
    P_NBA_a_increment: assert property (count_increments_on_alloc)
        else $error("P-NBA-a: wr_pending_count_q did not increment on alloc");

    // -----------------------------------------------------------------------
    // P-NBA-b: Free without concurrent alloc decrements count by exactly 1.
    // -----------------------------------------------------------------------
    property count_decrements_on_free;
        (free_wr_this_cycle && !alloc_wr_this_cycle && wr_pending_count_q > 4'd0)
        |=> (wr_pending_count_q == $past(wr_pending_count_q) - 4'd1);
    endproperty
    P_NBA_b_decrement: assert property (count_decrements_on_free)
        else $error("P-NBA-b: wr_pending_count_q did not decrement on free");

    // -----------------------------------------------------------------------
    // P-NBA-c: Simultaneous alloc + free: count must hold (net-zero collision).
    // This is the specific property that catches the pre-RTL-C-0011 dual-NBA
    // race condition.
    // -----------------------------------------------------------------------
    property count_holds_on_collision;
        (alloc_wr_this_cycle && free_wr_this_cycle)
        |=> (wr_pending_count_q == $past(wr_pending_count_q));
    endproperty
    P_NBA_c_collision: assert property (count_holds_on_collision)
        else $error("P-NBA-c: wr_pending_count_q changed on simultaneous alloc+free");

    // -----------------------------------------------------------------------
    // P-NBA-d: Count is non-negative (structural: unsigned, so just >= 0,
    // but also confirm it never wraps below 0 — which for unsigned 4-bit
    // would manifest as count==15 after a spurious decrement from 0).
    // -----------------------------------------------------------------------
    property no_underflow;
        !(free_wr_this_cycle && !alloc_wr_this_cycle && wr_pending_count_q == 4'd0)
        || ##1 (wr_pending_count_q == 4'd0);
    endproperty
    P_NBA_d_no_underflow: assert property (no_underflow)
        else $error("P-NBA-d: wr_pending_count_q underflowed");

    // -----------------------------------------------------------------------
    // Cover properties — used by Jasper to confirm reachability
    // -----------------------------------------------------------------------
    C_slot_allocated:  cover property (txn_valid_q_0);
    C_wr_count_8:      cover property (wr_pending_count_q == 4'd8);
    C_wr_count_gt0:    cover property (wr_pending_count_q > 4'd0);
    C_collision_cycle: cover property (alloc_wr_this_cycle && free_wr_this_cycle);

endmodule

`default_nettype wire
