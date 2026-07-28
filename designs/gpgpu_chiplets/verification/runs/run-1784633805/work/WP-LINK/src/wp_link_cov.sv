// wp_link_cov.sv  --  WP-LINK enumerable coverage model (no-UVM)
// Pure covergroups instantiated inside a sample-once monitor module.
// Covergroups are bound from each TB top via the cov_hapi Mon.
// Exclusions: see test_package_manifest.json::coverage_model.exclusions.
// verif_candidate_id: VER-C-RTL-C-0020  run_tag: run-1784633805  package_id: WP-LINK
`default_nettype none
`timescale 1ns/1ps

module wp_link_cov #(
  parameter string SCOPE = "WP-LINK"
)(
  input  logic            clk,
  input  logic            rst_n,
  // M11 lifecycle state mirror
  input  logic [3:0]      hipi_link_state,
  input  logic            hipi_fail_closed,
  input  logic [3:0]      hipi_link_state_alt,
  // M12 drain FSM
  input  logic [1:0]      m12_drain_state,
  input  logic [5:0]      m12_drain_count,
  input  logic [7:0]      m12_overflow_count,
  input  logic            m12_ff_valid,
  // M13 ctrl
  input  logic [1:0]      m13_mstate,
  input  logic [5:0]      m13_drain_abort_count,
  input  logic            m13_ff_payload_code_nonzero
);
`ifndef SYNTHESIS
  // ---- M11 lifecycle state coverage ----
  covergroup cg_hipi_lifecycle @(posedge clk);
    option.per_instance = 1;
    cp_state: coverpoint hipi_link_state {
      bins st_reset          = {4'd0};
      bins st_sideband_alive = {4'd1};
      bins st_link_prof_chk  = {4'd2};
      bins st_training       = {4'd3};
      bins st_u0_mgmt        = {4'd4};
      bins st_sw_compat      = {4'd5};
      bins st_ready          = {4'd6}; // EXPECTED UNREACHED under fail-closed
      bins st_retrain        = {4'd7};
      bins st_fatal          = {4'd8};
      bins st_illegal        = default;
    }
    cp_fail_closed: coverpoint hipi_fail_closed {
      bins fc_low  = {1'b0};
      bins fc_high = {1'b1};
    }
  endgroup

  // ---- M12 drain FSM + counter coverage ----
  covergroup cg_m12_drain @(posedge clk);
    option.per_instance = 1;
    cp_dr_state: coverpoint m12_drain_state {
      bins dr_idle  = {2'b00};
      bins dr_drain = {2'b01};
      bins dr_fault = {2'b10};
      bins dr_resv  = default;
    }
    cp_dr_count: coverpoint m12_drain_count {
      bins zero        = {6'd0};
      bins mid         = {[6'd1 : 6'd30]};
      bins near_thresh = {6'd31};
      bins thresh      = {6'd32};
      bins sat         = {[6'd33 : 6'd63]};
    }
    cp_ov_count: coverpoint m12_overflow_count {
      bins zero        = {8'd0};
      bins low         = {[8'd1 : 8'd63]};
      bins mid         = {[8'd64 : 8'd126]};
      bins near_thresh = {8'd127};
      bins thresh_sat  = {8'd128}; // saturating threshold hit
    }
    cp_ff_valid: coverpoint m12_ff_valid {
      bins ff_lo = {1'b0};
      bins ff_hi = {1'b1};
    }
  endgroup

  // ---- M13 ctrl coverage ----
  covergroup cg_m13_ctrl @(posedge clk);
    option.per_instance = 1;
    cp_mstate: coverpoint m13_mstate {
      bins ms_idle      = {2'b00};
      bins ms_write     = {2'b01};
      bins ms_inflight  = {2'b10};
      bins ms_resv      = default;
    }
    cp_da_count: coverpoint m13_drain_abort_count {
      bins zero        = {6'd0};
      bins mid         = {[6'd1 : 6'd30]};
      bins near_thresh = {6'd31};
      bins thresh      = {6'd32};
      bins sat         = {[6'd33 : 6'd63]};
    }
    cp_ff_code: coverpoint m13_ff_payload_code_nonzero {
      bins ff_zero = {1'b0};
      bins ff_set  = {1'b1};
    }
  endgroup

  cg_hipi_lifecycle cg_lc;
  cg_m12_drain      cg_m12;
  cg_m13_ctrl       cg_m13;

  initial begin
    cg_lc  = new();
    cg_m12 = new();
    cg_m13 = new();
  end
`endif
endmodule

`default_nettype wire
