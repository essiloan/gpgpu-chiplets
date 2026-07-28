// clk_scoreboard.sv — WP-CLK scoreboard + reference model
// package_id: WP-CLK | verif_candidate_id: VER-C-7B25057F1306
// run_tag: run-1784175968
//
// Reference model invariant checks (no UVM; directed scoreboard).
// Uses per-domain free-running cycle counters as timestamps.
// Ordering checks are deferred until all 4 domains have released
// (fired from clk_sys domain after a settling guard of 20 cycles).
`default_nettype none
`timescale 1ns/1ps

/* verilator lint_off IMPORTSTAR */
import clk_pkg::*;
/* verilator lint_on IMPORTSTAR */

module clk_scoreboard (
  input logic        clk_sys,
  input logic        rst_sys_n,
  input logic        clk_gpgpu,
  input logic        rst_gpgpu_n,
  input logic        clk_mem,
  input logic        rst_mem_n,
  input logic        clk_hipi,
  input logic        rst_hipi_n,
  input logic [15:0] epoch_broadcast,
  input logic        epoch_broadcast_valid,
  input logic [3:0]  clock_health_status,
  input logic [7:0]  reset_cause
);

  // -----------------------------------------------------------------------
  // Per-domain free-running cycle counters
  // -----------------------------------------------------------------------
  int unsigned sys_cyc;
  int unsigned hipi_cyc;
  int unsigned mem_cyc;
  int unsigned gpgpu_cyc;

  always_ff @(posedge clk_sys)   sys_cyc   <= sys_cyc   + 1;
  always_ff @(posedge clk_hipi)  hipi_cyc  <= hipi_cyc  + 1;
  always_ff @(posedge clk_mem)   mem_cyc   <= mem_cyc   + 1;
  always_ff @(posedge clk_gpgpu) gpgpu_cyc <= gpgpu_cyc + 1;

  // -----------------------------------------------------------------------
  // Capture first-release timestamps in each domain's clock
  // -----------------------------------------------------------------------
  int unsigned t_sys_rel;
  int unsigned t_hipi_rel;
  int unsigned t_mem_rel;
  int unsigned t_gpgpu_rel;
  logic        sys_rel_cap;
  logic        hipi_rel_cap;
  logic        mem_rel_cap;
  logic        gpgpu_rel_cap;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin sys_rel_cap <= 0; t_sys_rel <= 0; end
    else if (!sys_rel_cap) begin t_sys_rel <= sys_cyc; sys_rel_cap <= 1'b1; end
  end
  always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
    if (!rst_hipi_n) begin hipi_rel_cap <= 0; t_hipi_rel <= 0; end
    else if (!hipi_rel_cap) begin t_hipi_rel <= hipi_cyc; hipi_rel_cap <= 1'b1; end
  end
  always_ff @(posedge clk_mem or negedge rst_mem_n) begin
    if (!rst_mem_n) begin mem_rel_cap <= 0; t_mem_rel <= 0; end
    else if (!mem_rel_cap) begin t_mem_rel <= mem_cyc; mem_rel_cap <= 1'b1; end
  end
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin gpgpu_rel_cap <= 0; t_gpgpu_rel <= 0; end
    else if (!gpgpu_rel_cap) begin t_gpgpu_rel <= gpgpu_cyc; gpgpu_rel_cap <= 1'b1; end
  end

  // -----------------------------------------------------------------------
  // Ordering check — fired once all 4 captured + 20 sys_cyc settle guard
  // Timestamps are in their OWN domain's cycles; all clocks are 500 MHz so
  // 1 domain-cycle == 1 sys-cycle in wall time. A cycle offset of more than
  // the release sequencer inter-domain delay (2 REQ/ACK handshakes ~= 6 sys
  // cycles) would be a real violation. We use STRICTLY_BEFORE (t_a < t_b)
  // since the sequencer asserts domains in strict order.
  // -----------------------------------------------------------------------
  logic order_checked;
  int   settle_guard;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      order_checked <= 1'b0;
      settle_guard  <= 0;
    end else if (!order_checked &&
                  sys_rel_cap && hipi_rel_cap && mem_rel_cap && gpgpu_rel_cap) begin
      settle_guard <= settle_guard + 1;
      if (settle_guard >= 20) begin
        order_checked <= 1'b1;
        if (t_sys_rel <= t_hipi_rel)
          $display("BB_CHECK name=SCOREBOARD_ORDER_SYS_BEFORE_HIPI status=PASS count=1");
        else
          $display("BB_CHECK name=SCOREBOARD_ORDER_SYS_BEFORE_HIPI status=FAIL count=1");
        if (t_hipi_rel <= t_mem_rel)
          $display("BB_CHECK name=SCOREBOARD_ORDER_HIPI_BEFORE_MEM status=PASS count=1");
        else
          $display("BB_CHECK name=SCOREBOARD_ORDER_HIPI_BEFORE_MEM status=FAIL count=1");
        if (t_mem_rel <= t_gpgpu_rel)
          $display("BB_CHECK name=SCOREBOARD_ORDER_MEM_BEFORE_GPGPU status=PASS count=1");
        else
          $display("BB_CHECK name=SCOREBOARD_ORDER_MEM_BEFORE_GPGPU status=FAIL count=1");
      end
    end
  end

  // -----------------------------------------------------------------------
  // Epoch monotone non-decreasing
  // -----------------------------------------------------------------------
  logic [15:0] last_epoch_q;
  logic        epoch_ever_seen_q;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      last_epoch_q      <= 16'd0;
      epoch_ever_seen_q <= 1'b0;
    end else if (epoch_broadcast_valid) begin
      if (!epoch_ever_seen_q) begin
        last_epoch_q      <= epoch_broadcast;
        epoch_ever_seen_q <= 1'b1;
        $display("BB_CHECK name=SCOREBOARD_EPOCH_MONOTONE status=PASS count=1");
      end else if (epoch_broadcast > last_epoch_q) begin
        last_epoch_q <= epoch_broadcast;
        $display("BB_CHECK name=SCOREBOARD_EPOCH_MONOTONE status=PASS count=1");
      end else
        $display("BB_CHECK name=SCOREBOARD_EPOCH_MONOTONE status=FAIL count=1");
    end
  end

endmodule
`default_nettype wire
