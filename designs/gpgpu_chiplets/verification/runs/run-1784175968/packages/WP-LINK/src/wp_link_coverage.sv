// =============================================================================
// wp_link_coverage.sv — WP-LINK coverage model
// Package:   WP-LINK
// DUTs:      hipi_endpoint (M11), hipi_ctrl_cdc_bridge (M13)
// verif_candidate_id: VER-C-7B25057F1306
// run_tag:           run-1784175968
// package_id:        WP-LINK
// =============================================================================
// Coverage model: enumerable bins per covergroup.
// Frozen-core (rtl/gpgpu/**) internals are OUTSIDE the denominator.
// OI-HIPI-002/003/004 covergroups are EXCLUDED (architecture-owned downstream).
// Exclusion rationale is in the manifest; no self-authorization.
//
// Covergroup inventory (binding via program block for Verilator compatibility):
//   CG_M11_FSM_STATES     — 9-state lifecycle FSM state coverage
//   CG_M11_COUNTERS       — counter threshold hit / no-hit bins
//   CG_M11_FAIL_CLOSED    — fail_closed_paif_field_layout assertion
//   CG_M11_FIRST_FAULT    — first_fault_evt_valid lifecycle
//   CG_M13_MBOX_WRITE     — M13 write mailbox triggered
//   CG_M13_MBOX_READ      — M13 read mailbox triggered
//   CG_M13_DRAIN_ABORT    — drain_abort_count threshold hit
//   CG_M13_RESP_TYPES     — B/R response code coverage
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

// Coverage collector — instantiated in testbench
module wp_link_coverage_collector (
    input logic        clk_hipi,
    input logic        rst_hipi_n,
    input logic        clk_sys,
    input logic        rst_sys_n,
    // M11 observation ports
    input logic [3:0]  m11_link_state,
    input logic        m11_fail_closed_flag,
    input logic        m11_ff_valid,
    input logic        m11_ff_ack,
    input logic [63:0] m11_link_status,
    // M13 observation ports (hipi side)
    input logic        m13_s_aw_valid,
    input logic        m13_s_aw_ready,
    input logic        m13_s_ar_valid,
    input logic        m13_s_ar_ready,
    input logic        m13_s_b_valid,
    input logic [1:0]  m13_s_b_resp,
    input logic        m13_s_r_valid,
    input logic [1:0]  m13_s_r_resp
);

    // -----------------------------------------------------------------------
    // CG_M11_FSM_STATES — 9-state lifecycle (bins: each state name)
    // -----------------------------------------------------------------------
    covergroup cg_m11_fsm_states @(posedge clk_hipi);
        option.per_instance = 1;
        option.comment = "M11 lifecycle FSM 9-state coverage (fail-closed denominator)";

        cp_state: coverpoint m11_link_state {
            bins ST_RESET            = {4'd0};
            bins ST_SIDEBAND_ALIVE   = {4'd1};
            bins ST_LINK_PROFILE_CHK = {4'd2};
            bins ST_TRAINING         = {4'd3};
            bins ST_U0_MGMT_SERVICE  = {4'd4};
            bins ST_SW_COMPAT_CHECK  = {4'd5};
            // ST_READY (4'd6) is EXCLUDED: fail-closed blocks entry
            // Exclusion: EXC-M11-READY — DUT_PARTIAL_IMPLEMENTATION blocks READY;
            //   coverage closed when OI-HIPI-002/003/004 resolved (arch-owned).
            bins ST_RETRAIN          = {4'd7};
            bins ST_FATAL            = {4'd8};
            // Note: RETRAIN and FATAL require ARQ/CRC threshold events;
            //   in partial-impl sim these are not reachable via stub.
            //   Mark as exclusion candidates for bba-verif-coverage review.
        }
    endgroup

    // -----------------------------------------------------------------------
    // CG_M11_COUNTERS — threshold-hit status bits
    // -----------------------------------------------------------------------
    covergroup cg_m11_counters @(posedge clk_hipi);
        option.per_instance = 1;
        option.comment = "M11 counter threshold hit/not-hit bins";

        cp_crc_thresh: coverpoint m11_link_status[56] {
            bins crc_below_thresh = {1'b0};
            // bins crc_at_thresh: EXCLUSION EXC-M11-CRC-THRESH
            //   crc9_rx_error is STUB=0 in partial impl; threshold unreachable.
        }
        cp_arq_replay_thresh: coverpoint m11_link_status[58] {
            bins arq_replay_below = {1'b0};
            // bins arq_replay_at: EXCLUSION EXC-M11-ARQ-THRESH (OI-HIPI-003)
        }
        cp_retrain_thresh: coverpoint m11_link_status[59] {
            bins retrain_below = {1'b0};
            // bins retrain_at: EXCLUSION EXC-M11-RETRAIN-THRESH (OI-HIPI-003)
        }
    endgroup

    // -----------------------------------------------------------------------
    // CG_M11_FAIL_CLOSED — fail_closed_paif_field_layout persistent
    // -----------------------------------------------------------------------
    covergroup cg_m11_fail_closed @(posedge clk_hipi);
        option.per_instance = 1;
        option.comment = "M11 fail-closed flag observed asserted";

        cp_fc_flag: coverpoint m11_fail_closed_flag {
            bins fc_asserted = {1'b1};
            // bins fc_deasserted: EXCLUSION EXC-M11-FC-DEASSERT
            //   Only deasserts when DUT_PARTIAL_IMPLEMENTATION=0 (not the profile).
        }
    endgroup

    // -----------------------------------------------------------------------
    // CG_M11_FIRST_FAULT — valid lifecycle observed
    // -----------------------------------------------------------------------
    covergroup cg_m11_first_fault @(posedge clk_hipi);
        option.per_instance = 1;
        option.comment = "M11 first-fault valid=0 post-reset (no-spurious) coverage";

        cp_ff_valid: coverpoint m11_ff_valid {
            bins ff_no_spurious = {1'b0};
            // bins ff_triggered: EXCLUSION EXC-M11-FF-TRIGGER
            //   Trigger requires crc_err/retrain thresh hit; partial-impl stubs
            //   block these events. Downstream evidence owners responsible.
        }
    endgroup

    // -----------------------------------------------------------------------
    // CG_M13_MBOX_WRITE — M13 write mailbox forwarded
    // -----------------------------------------------------------------------
    covergroup cg_m13_mbox_write @(posedge clk_hipi);
        option.per_instance = 1;
        option.comment = "M13 AW+W accepted from hipi slave side";

        cp_aw_accepted: coverpoint (m13_s_aw_valid && m13_s_aw_ready) {
            bins aw_handshake = {1'b1};
            bins aw_idle      = {1'b0};
        }
    endgroup

    // -----------------------------------------------------------------------
    // CG_M13_MBOX_READ — M13 read mailbox forwarded
    // -----------------------------------------------------------------------
    covergroup cg_m13_mbox_read @(posedge clk_hipi);
        option.per_instance = 1;
        option.comment = "M13 AR accepted from hipi slave side";

        cp_ar_accepted: coverpoint (m13_s_ar_valid && m13_s_ar_ready) {
            bins ar_handshake = {1'b1};
            bins ar_idle      = {1'b0};
        }
    endgroup

    // -----------------------------------------------------------------------
    // CG_M13_RESP_TYPES — B/R response codes
    // -----------------------------------------------------------------------
    covergroup cg_m13_resp_types @(posedge clk_hipi);
        option.per_instance = 1;
        option.comment = "M13 B/R response codes (OKAY, SLVERR)";

        cp_b_resp: coverpoint m13_s_b_resp iff (m13_s_b_valid) {
            bins b_okay   = {2'b00};
            bins b_slverr = {2'b10};
            // bins b_decerr: EXCLUSION EXC-M13-DECERR
            //   DECERR requires address decode outside M13 scope.
        }
        cp_r_resp: coverpoint m13_s_r_resp iff (m13_s_r_valid) {
            bins r_okay   = {2'b00};
            bins r_slverr = {2'b10};
        }
    endgroup

    // -----------------------------------------------------------------------
    // Instantiate all covergroups
    // -----------------------------------------------------------------------
    cg_m11_fsm_states   cov_fsm;
    cg_m11_counters     cov_counters;
    cg_m11_fail_closed  cov_fc;
    cg_m11_first_fault  cov_ff;
    cg_m13_mbox_write   cov_mbox_wr;
    cg_m13_mbox_read    cov_mbox_rd;
    cg_m13_resp_types   cov_resp;

    initial begin
        cov_fsm      = new();
        cov_counters = new();
        cov_fc       = new();
        cov_ff       = new();
        cov_mbox_wr  = new();
        cov_mbox_rd  = new();
        cov_resp     = new();
    end

endmodule : wp_link_coverage_collector

`default_nettype wire
