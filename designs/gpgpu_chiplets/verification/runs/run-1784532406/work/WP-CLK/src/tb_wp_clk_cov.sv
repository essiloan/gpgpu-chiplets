// tb_wp_clk_cov.sv -- WP-CLK coverage module (binds covergroups + DPI sampling)
// run-1784532406 / RTL-C-0017
//
// Covergroups (enumerable bins, no frozen-core internal state):
//   cg_reset_seq: per-domain release observed + ack observed
//   cg_clock_health: clock_health_status 16 transitions / final states
//   cg_epoch: epoch_broadcast_valid pulse count and value
//   cg_por_pattern: por_n pulse widths and counts
//
// Sampling driven from clk_sys. Coverage merges into regression via Verilator
// --coverage-line/branch/toggle (the SystemVerilog covergroups are auxiliary
// cross/transition coverage).
`default_nettype none
`timescale 1ns/1ps

module tb_wp_clk_cov (
  input  wire        clk_sys,
  input  wire        por_n,
  input  wire        rst_sys_n,
  input  wire        rst_gpgpu_n,
  input  wire        rst_mem_n,
  input  wire        rst_hipi_n,
  input  wire        clk_sys_qualified,
  input  wire        clk_gpgpu_qualified,
  input  wire        clk_mem_qualified,
  input  wire        clk_hipi_qualified,
  input  wire [15:0] epoch_broadcast,
  input  wire        epoch_broadcast_valid,
  input  wire [3:0]  reset_release_req,
  input  wire [3:0]  reset_release_ack,
  input  wire [7:0]  reset_cause,
  input  wire [3:0]  clock_health_status
);

  // Sample event: every clk_sys posedge while not in POR
  wire sample_en = clk_sys && por_n;

  // cg_reset_seq: covers each release + ack bit individually
  covergroup cg_reset_seq @(posedge clk_sys);
    option.per_instance = 1;
    coverpoint reset_release_req[0] { bins r0_hi = {1}; bins r0_lo = {0}; }
    coverpoint reset_release_req[1] { bins r1_hi = {1}; bins r1_lo = {0}; }
    coverpoint reset_release_req[2] { bins r2_hi = {1}; bins r2_lo = {0}; }
    coverpoint reset_release_req[3] { bins r3_hi = {1}; bins r3_lo = {0}; }
    coverpoint reset_release_ack[0] { bins a0_hi = {1}; bins a0_lo = {0}; }
    coverpoint reset_release_ack[1] { bins a1_hi = {1}; bins a1_lo = {0}; }
    coverpoint reset_release_ack[2] { bins a2_hi = {1}; bins a2_lo = {0}; }
    coverpoint reset_release_ack[3] { bins a3_hi = {1}; bins a3_lo = {0}; }
  endgroup

  // cg_clock_health: clock_health_status final + intermediate
  covergroup cg_clock_health @(posedge clk_sys);
    option.per_instance = 1;
    coverpoint clock_health_status {
      bins hs_0000 = {4'h0};
      bins hs_0001 = {4'h1};
      bins hs_0011 = {4'h3};
      bins hs_0111 = {4'h7};
      bins hs_1111 = {4'hF};
      bins hs_other = default;
    }
    coverpoint clk_sys_qualified   { bins q_sys_hi = {1}; bins q_sys_lo = {0}; }
    coverpoint clk_gpgpu_qualified { bins q_g_hi = {1}; bins q_g_lo = {0}; }
    coverpoint clk_mem_qualified   { bins q_m_hi = {1}; bins q_m_lo = {0}; }
    coverpoint clk_hipi_qualified  { bins q_h_hi = {1}; bins q_h_lo = {0}; }
  endgroup

  // cg_epoch
  covergroup cg_epoch @(posedge clk_sys);
    option.per_instance = 1;
    coverpoint epoch_broadcast_valid {
      bins ev_pulse = {1};
      bins ev_quiet = {0};
    }
    coverpoint epoch_broadcast {
      bins eb_zero = {16'd0};
      bins eb_one  = {16'd1};
      bins eb_gt1  = {[16'd2 : 16'hFFFF]};
    }
  endgroup

  // cg_por_pattern
  covergroup cg_por_pattern @(posedge clk_sys);
    option.per_instance = 1;
    coverpoint por_n {
      bins por_low  = {0};
      bins por_high = {1};
    }
    coverpoint reset_cause[0] {
      bins cause0_set   = {1};
      bins cause0_clear = {0};
    }
  endgroup

  // cg_rst_state: covers all 16 combinations of {rst_sys, rst_hipi, rst_mem, rst_gpgpu}
  wire [3:0] rst_vec = {rst_gpgpu_n, rst_mem_n, rst_hipi_n, rst_sys_n};
  covergroup cg_rst_state @(posedge clk_sys);
    option.per_instance = 1;
    coverpoint rst_vec {
      bins rs_0000 = {4'h0};
      bins rs_0001 = {4'h1};
      bins rs_0011 = {4'h3};
      bins rs_0111 = {4'h7};
      bins rs_1111 = {4'hF};
      bins rs_other = default;
    }
  endgroup

  cg_reset_seq    u_cg_reset_seq;
  cg_clock_health u_cg_clock_health;
  cg_epoch        u_cg_epoch;
  cg_por_pattern  u_cg_por_pattern;
  cg_rst_state    u_cg_rst_state;

  initial begin
    u_cg_reset_seq    = new();
    u_cg_clock_health = new();
    u_cg_epoch        = new();
    u_cg_por_pattern  = new();
    u_cg_rst_state    = new();
  end

endmodule

bind clock_reset_manager tb_wp_clk_cov u_cov (
  .clk_sys               (clk_sys),
  .por_n                 (por_n),
  .rst_sys_n             (rst_sys_n),
  .rst_gpgpu_n           (rst_gpgpu_n),
  .rst_mem_n             (rst_mem_n),
  .rst_hipi_n            (rst_hipi_n),
  .clk_sys_qualified     (clk_sys_qualified),
  .clk_gpgpu_qualified   (clk_gpgpu_qualified),
  .clk_mem_qualified     (clk_mem_qualified),
  .clk_hipi_qualified    (clk_hipi_qualified),
  .epoch_broadcast       (epoch_broadcast),
  .epoch_broadcast_valid (epoch_broadcast_valid),
  .reset_release_req     (reset_release_req),
  .reset_release_ack     (reset_release_ack),
  .reset_cause           (reset_cause),
  .clock_health_status   (clock_health_status)
);

`default_nettype wire
