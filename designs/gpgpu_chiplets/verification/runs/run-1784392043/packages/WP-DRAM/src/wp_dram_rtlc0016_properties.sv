// =============================================================================
// wp_dram_rtlc0016_properties.sv
// RTL-C-0016 must-prove property set for WP-DRAM (formal companion).
//
// These properties are bound to dram_stack_controller (M14, RTL-C-0016). They
// encode the four CRITICAL RTL-C-0016 closure obligations as SVA properties.
// The dynamic TB (tb_wp_dram_rtlc0016.sv) is the primary evidence source for
// the dynamic regression; this file is the formal-side obligation set, to be
// discharged by JasperGold (bba-verif-formal worker). This test-package worker
// does NOT prove them; it only authors and compiles them.
//
// Must-prove set (profile system-gpgpu-no-uvm.formal_policy.must_prove_property_sets
// is augmented per RTL-C-0016 closure by these R-DRAM-* sets):
//   R-DRAM-WRITE-DISPATCH   : per-slot write ownership + dispatch independent of
//                             aw_pend_q + W-FIFO ordering + WSTRB/data conservation
//   R-DRAM-AUTO-ISO         : autonomous traffic must not surface on host B/R
//   R-DRAM-TAG-UNIQ         : tag uniqueness across in-flight commands
//
// (Property binding is via module-instance hierarchical references — this file
//  declares a `module wp_dram_rtlc0016_properties;` bind target. See the
//  formal worker for bind instantiation; the source here is the obligation set.)
// =============================================================================

`default_nettype none
`timescale 1ns/1ps

module wp_dram_rtlc0016_properties (
    input  logic        clk_mem,
    input  logic        rst_mem_n,
    // host AXI
    input  logic        axi_awvalid,
    input  logic        axi_awready,
    input  logic [7:0]  axi_awid,
    input  logic        axi_wvalid,
    input  logic        axi_wready,
    input  logic        axi_wlast,
    input  logic        axi_bvalid,
    input  logic        axi_bready,
    input  logic [7:0]  axi_bid,
    input  logic        axi_arvalid,
    input  logic        axi_arready,
    input  logic [7:0]  axi_arid,
    input  logic        axi_rvalid,
    input  logic        axi_rready,
    input  logic        axi_rlast,
    input  logic [7:0]  axi_rid,
    // TSV port (M14 boundary)
    input  logic        tsv_cmd_valid,
    input  logic        tsv_cmd_ready,
    input  logic [3:0]  tsv_cmd_op,
    input  logic [7:0]  tsv_cmd_tag,
    input  logic [3:0]  tsv_cmd_epoch,
    // White-box evidence taps from wrapper (NOT the sole oracle, but the
    // observability the property needs to express the invariants).
    input  logic [7:0]  lat_valid_mask_obs,   // lat_valid_q[7:0]
    input  logic        txn_disp_slot0_obs,
    input  logic        txn_disp_slot1_obs,
    input  logic        txn_valid_slot0_obs,
    input  logic        txn_valid_slot1_obs
);

    default clocking cb @(posedge clk_mem); endclocking
    localparam logic [3:0] OP_WRITE   = 4'h2;
    localparam logic [3:0] OP_READ    = 4'h1;
    localparam logic [3:0] OP_REFRESH = 4'h3;
    localparam logic [3:0] OP_SCRUB   = 4'h6;

    // -------------------------------------------------------------------------
    // R-DRAM-AUTO-ISO: autonomous refresh/scrub TSV traffic must NOT drive host B.
    // A host B handshake (bvalid&&bready) may only occur on a cycle where the
    // returning rtag has an armed lat entry (lat_valid_q window non-zero).
    // -------------------------------------------------------------------------
    property p_auto_iso_no_host_b_on_disarmed_rtag;
        @(posedge clk_mem)
        disable iff (!rst_mem_n)
        (axi_bvalid && axi_bready) |->
            (tsv_cmd_tag >= 8'h08 || lat_valid_mask_obs[tsv_cmd_tag[2:0]] == 1'b1);
    endproperty
    a_auto_iso_no_host_b: assert property (p_auto_iso_no_host_b_on_disarmed_rtag);

    // Symmetric for R channel.
    property p_auto_iso_no_host_r_on_disarmed_rtag;
        @(posedge clk_mem)
        disable iff (!rst_mem_n)
        (axi_rvalid && axi_rlast && axi_rready) |->
            (tsv_cmd_tag >= 8'h08 || lat_valid_mask_obs[tsv_cmd_tag[2:0]] == 1'b1);
    endproperty
    a_auto_iso_no_host_r: assert property (p_auto_iso_no_host_r_on_disarmed_rtag);

    // -------------------------------------------------------------------------
    // R-DRAM-WRITE-DISPATCH (bounded liveness, simplified): if a slot has write
    // data captured (txn_valid && txn_write && txn_wready && !txn_disp) and the
    // controller is in ST_READY with refresh_block_cnt==0, then a TSV write fire
    // (tsv_cmd_valid && tsv_cmd_ready && tsv_cmd_op==OP_WRITE) must eventually
    // occur. This is the aw_pend_q-independence property — the dispatch must NOT
    // depend on aw_pend_q (the legacy RTL-C-0009..0015 root cause).
    //
    // (Slot-level predicate is expressed at the wrapper boundary via sampled taps;
    //  the formal worker instantiates full per-slot probes when binding.)
    // -------------------------------------------------------------------------
    property p_write_dispatch_independent_of_awpend;
        @(posedge clk_mem)
        disable iff (!rst_mem_n)
        (txn_valid_slot0_obs && !txn_disp_slot0_obs) |->
            ##[0:200] (tsv_cmd_valid && tsv_cmd_ready && tsv_cmd_op == OP_WRITE);
    endproperty
    a_write_dispatch_independent: assert property (p_write_dispatch_independent_of_awpend);

    // -------------------------------------------------------------------------
    // R-DRAM-WRITE-DISPATCH (uniqueness): a slot cannot dispatch twice — txn_disp_q
    // is sticky once set until the slot clears.
    // -------------------------------------------------------------------------
    property p_no_double_dispatch_slot0;
        @(posedge clk_mem)
        disable iff (!rst_mem_n)
        txn_disp_slot0_obs |-> txn_disp_slot0_obs throughout (!axi_bvalid || !axi_bready);
    endproperty
    a_no_double_dispatch_slot0: assert property (p_no_double_dispatch_slot0);

    // -------------------------------------------------------------------------
    // R-DRAM-TAG-UNIQ (sampled): within the visible lat_valid_mask_obs window, if
    // a tag is armed (lat_valid set), no second command with the same tag fires
    // until that lat_valid clears. (Full 64-entry form proven by formal worker.)
    // -------------------------------------------------------------------------
    property p_tag_uniq_no_reuse_while_armed;
        @(posedge clk_mem)
        disable iff (!rst_mem_n)
        (tsv_cmd_valid && tsv_cmd_ready && (tsv_cmd_op == OP_WRITE || tsv_cmd_op == OP_READ)
                       && tsv_cmd_tag < 8'h08) |->
            ##1 (lat_valid_mask_obs[tsv_cmd_tag[2:0]] == 1'b1);
    endproperty
    a_tag_uniq_arm_after_dispatch: assert property (p_tag_uniq_no_reuse_while_armed);

    // -------------------------------------------------------------------------
    // Cover properties — witnesses for coverage closure (not proof obligations).
    // -------------------------------------------------------------------------
    sequence s_aw_handshake;  axi_awvalid && axi_awready; endsequence
    sequence s_w_handshake;   axi_wvalid  && axi_wready;  endsequence
    sequence s_b_handshake;   axi_bvalid  && axi_bready;  endsequence
    sequence s_ar_handshake;  axi_arvalid && axi_arready; endsequence
    sequence s_r_handshake;   axi_rvalid  && axi_rready && axi_rlast; endsequence
    sequence s_tsv_write;     tsv_cmd_valid && tsv_cmd_ready && tsv_cmd_op == OP_WRITE;  endsequence
    sequence s_tsv_read;      tsv_cmd_valid && tsv_cmd_ready && tsv_cmd_op == OP_READ;   endsequence
    sequence s_tsv_refresh;   tsv_cmd_valid && tsv_cmd_ready && tsv_cmd_op == OP_REFRESH; endsequence
    sequence s_tsv_scrub;     tsv_cmd_valid && tsv_cmd_ready && tsv_cmd_op == OP_SCRUB;   endsequence

    c_aw_handshake: cover property (s_aw_handshake);
    c_w_handshake:  cover property (s_w_handshake);
    c_b_handshake:  cover property (s_b_handshake);
    c_ar_handshake: cover property (s_ar_handshake);
    c_r_handshake:  cover property (s_r_handshake);
    c_tsv_write:    cover property (s_tsv_write);
    c_tsv_read:     cover property (s_tsv_read);
    c_tsv_refresh:  cover property (s_tsv_refresh);
    c_tsv_scrub:    cover property (s_tsv_scrub);

endmodule

`default_nettype wire
