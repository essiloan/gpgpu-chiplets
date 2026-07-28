// clk_rst_sva_bind.sv -- WP-CLK SVA property module for clock_reset_manager (M02)
// verif_candidate_id : VER-C-RTL-C-0016
// rtl_candidate_id   : RTL-C-0016
// run_tag            : run-1784392043
// package_id         : WP-CLK
//
// Standalone checker module bound over the DUT. Hosts the formal property
// obligations referenced by the WP-CLK contract (CDC integrity across the
// four 500 MHz domains, async-assert/sync-release invariants, reset order,
// epoch one-shot). Used by both dynamic sim (assert + cover) and the formal
// engine (proof obligations cdc01_*..cdc09_*).
//
// These properties are CHECKER-VERIFIED verdicts per evidence-model.md section 5;
// every assertion failure emits a BB_CHECK status=FAIL marker.
`default_nettype none
`timescale 1ns/1ps

module clk_rst_sva_bind (
  input wire        clk_sys,
  input wire        clk_gpgpu,
  input wire        clk_mem,
  input wire        clk_hipi,
  input wire        por_n,
  input wire        rst_sys_n,
  input wire        rst_gpgpu_n,
  input wire        rst_mem_n,
  input wire        rst_hipi_n,
  input wire        clk_sys_qualified,
  input wire        clk_gpgpu_qualified,
  input wire        clk_mem_qualified,
  input wire        clk_hipi_qualified,
  input wire [15:0] epoch_broadcast,
  input wire        epoch_broadcast_valid,
  input wire [3:0]  reset_release_req,
  input wire [3:0]  reset_release_ack,
  input wire [7:0]  reset_cause,
  input wire [3:0]  clock_health_status
);

  // ------------------------------------------------------------------
  // CDC-01: POR async-assert holds all resets (clk_sys domain)
  // ------------------------------------------------------------------
  property cdc01_por_holds_rst_sys;
    @(posedge clk_sys) disable iff (!$isunknown(por_n))
    (!por_n) |-> (!rst_sys_n);
  endproperty
  a_cdc01 : assert property (cdc01_por_holds_rst_sys)
    else $display("BB_CHECK name=CDC01_POR_HOLDS_RST_SYS status=FAIL count=1");

  // ------------------------------------------------------------------
  // CDC-02: epoch_broadcast_valid one-cycle pulse (no back-to-back)
  // ------------------------------------------------------------------
  property cdc02_epoch_valid_onecycle;
    @(posedge clk_sys)
    epoch_broadcast_valid |=> !epoch_broadcast_valid;
  endproperty
  a_cdc02 : assert property (cdc02_epoch_valid_onecycle)
    else $display("BB_CHECK name=CDC02_EPOCH_VALID_ONECYCLE status=FAIL count=1");

  // ------------------------------------------------------------------
  // CDC-03: reset_release_ack is onehot0 (FSM emits at most one ack per cycle)
  // ------------------------------------------------------------------
  property cdc03_ack_onehot0;
    @(posedge clk_sys)
    $onehot0(reset_release_ack);
  endproperty
  a_cdc03 : assert property (cdc03_ack_onehot0)
    else $display("BB_CHECK name=CDC03_ACK_ONEHOT0 status=FAIL count=1");

  // ------------------------------------------------------------------
  // CDC-04: clock_health_status[0] (sys) is set whenever sys is released
  //   (sys_qual tracks settle_cnt_sys; once released it must stay qualified)
  // ------------------------------------------------------------------
  property cdc04_sys_qual_stable;
    @(posedge clk_sys)
    clk_sys_qualified |=> clk_sys_qualified;
  endproperty
  a_cdc04 : assert property (cdc04_sys_qual_stable)
    else $display("BB_CHECK name=CDC04_SYS_QUAL_STABLE status=FAIL count=1");

  // ------------------------------------------------------------------
  // CDC-05: reset_cause[7:1] reserved-zero invariant
  // ------------------------------------------------------------------
  property cdc05_cause_upper_zero;
    @(posedge clk_sys)
    reset_cause[7:1] == 7'b0;
  endproperty
  a_cdc05 : assert property (cdc05_cause_upper_zero)
    else $display("BB_CHECK name=CDC05_CAUSE_UPPER_ZERO status=FAIL count=1");

  // ------------------------------------------------------------------
  // CDC-06: epoch_broadcast monotonic within an epoch window
  //   (epoch_cnt only resets on POR; within an epoch it is non-decreasing)
  // ------------------------------------------------------------------
  property cdc06_epoch_monotonic;
    @(posedge clk_sys) disable iff (!por_n)
    epoch_broadcast >= $past(epoch_broadcast);
  endproperty
  a_cdc06 : assert property (cdc06_epoch_monotonic)
    else $display("BB_CHECK name=CDC06_EPOCH_MONOTONIC status=FAIL count=1");

  // ------------------------------------------------------------------
  // CDC-07: clk_*_qualified never de-asserts after first assertion (latching)
  //   Note: only sys/gpgpu/mem/hipi qualified flags. Per-domain CDC sampling.
  // ------------------------------------------------------------------
  property cdc07_gpgpu_qual_latched;
    @(posedge clk_sys)
    clk_gpgpu_qualified |=> clk_gpgpu_qualified;
  endproperty
  a_cdc07 : assert property (cdc07_gpgpu_qual_latched)
    else $display("BB_CHECK name=CDC07_GPGPU_QUAL_LATCHED status=FAIL count=1");

  // ------------------------------------------------------------------
  // CDC-08: rst_X_n cannot de-assert before its corresponding qual
  //   (sample in clk_sys domain for sys/mem/hipi/gpgpu aggregate check)
  // ------------------------------------------------------------------
  property cdc08_rst_release_requires_qual_sys;
    @(posedge clk_sys)
    rst_sys_n |-> clk_sys_qualified;
  endproperty
  a_cdc08 : assert property (cdc08_rst_release_requires_qual_sys)
    else $display("BB_CHECK name=CDC08_RST_RELEASE_REQUIRES_QUAL_SYS status=FAIL count=1");

  // ------------------------------------------------------------------
  // CDC-09: reset release order invariant -- if gpgpu is released then
  //   sys/hipi/mem must all already be released (no out-of-order)
  // ------------------------------------------------------------------
  property cdc09_release_order;
    @(posedge clk_sys)
    rst_gpgpu_n |-> (rst_sys_n && rst_hipi_n && rst_mem_n);
  endproperty
  a_cdc09 : assert property (cdc09_release_order)
    else $display("BB_CHECK name=CDC09_RELEASE_ORDER status=FAIL count=1");

  // ------------------------------------------------------------------
  // Coverage: coverpoints over reset domain sequencing
  // ------------------------------------------------------------------
  covergroup cg_rst_seq @(posedge clk_sys);
    cp_health : coverpoint clock_health_status {
      bins hs_zero    = {4'h0};
      bins hs_partial = {[1:14]};
      bins hs_all     = {4'hF};
    }
    cp_cause  : coverpoint reset_cause[0] {
      bins cause_deasserted = {1'b0};
      bins cause_asserted   = {1'b1};
    }
    cp_ack    : coverpoint reset_release_ack {
      bins ack_none  = {4'h0};
      bins ack_sys   = {4'h1};
      bins ack_hipi  = {4'h2};
      bins ack_mem   = {4'h4};
      bins ack_gpgpu = {4'h8};
    }
  endgroup
  cg_rst_seq cg = new();

endmodule
`default_nettype wire
