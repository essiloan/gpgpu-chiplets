// wp_dram_fpv.sv -- P-DRAM FPV properties (RTL-C-0009)
// Verif-iteration 2: verif_candidate run-1784200774 / RTL-C-0009
//
// Must-prove:
//   P_DRAM_INIT_PROGRESS  — refresh_overdue_count_q stays 0 in M15 during BS_INIT/BS_RESET
//                            (no spurious FAILED escalation during bring-up)
//   P_READY_STABLE        — once M14 reaches ST_READY via legal init, it does not
//                            spontaneously drop to ST_FAILED absent a real fault
//
// Target: M14 dram_stack_controller (clk_mem/rst_mem_n) + M15 dram_stack_blackbox
// Clock/Reset: single domain clk_mem / rst_mem_n (async active-low)
// Assumptions: zero
`default_nettype none
`timescale 1ns/1ps

module wp_dram_fpv (
  // M14 dram_stack_controller internal signals (hierarchical refs from top)
  input wire         clk_mem,
  input wire         rst_mem_n,
  // M14 FSM state (for P_READY_STABLE)
  input wire [2:0]   ctrl_state_q,        // ST_RESET=0, ST_INIT=1, ST_READY=2, ST_DEGRADED=3, ST_FAILED=4
  // M14 fault inputs (legitimate reasons for FAILED)
  input wire         temp_crit,
  input wire         temp_warn,
  input wire [7:0]   ue_count_global_q,
  input wire [5:0]   refresh_debt_count_q, // M14 mandatory counter
  // M15 blackbox state and overdue counter (for P_DRAM_INIT_PROGRESS)
  input wire [2:0]   bb_state_q,           // BS_RESET=0, BS_INIT=1, BS_READY=2,..., BS_FAILED=5
  input wire [5:0]   refresh_overdue_count_q // M15 mandatory counter
);

  // FSM encoding constants (must match RTL-C-0009 dram_stack_controller.sv)
  localparam ST_RESET    = 3'b000;
  localparam ST_INIT     = 3'b001;
  localparam ST_READY    = 3'b010;
  localparam ST_DEGRADED = 3'b011;
  localparam ST_FAILED   = 3'b100;

  // FSM encoding constants for M15 dram_stack_blackbox.sv
  localparam BS_RESET    = 3'b000;
  localparam BS_INIT     = 3'b001;
  localparam BS_READY    = 3'b010;
  localparam BS_QUIESCED = 3'b011;
  localparam BS_DEGRADED = 3'b100;
  localparam BS_FAILED   = 3'b101;

  // REFRESH_DEBT_THRESH from M14 (parameter default 32; 6-bit counter >= compare)
  localparam [5:0] REFRESH_DEBT_THRESH = 6'd32;
  localparam [7:0] UE_CASCADE_THRESH   = 8'h10; // 16 UEs -> FAILED

  // =========================================================================
  // P_DRAM_INIT_PROGRESS
  // Contract (M15): During BS_INIT and BS_RESET states, refresh_overdue_count_q
  // must stay 0. The RTL-C-0009 fix gates timer decrement and overdue counter
  // accumulation to BS_READY/BS_DEGRADED only. A non-zero overdue count during
  // init means the fix is broken → spurious FAILED escalation.
  // =========================================================================
  P_DRAM_INIT_PROGRESS: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    ((bb_state_q == BS_INIT) || (bb_state_q == BS_RESET)) |->
      (refresh_overdue_count_q == 6'h0)
  ) else $error("[SVA P_DRAM_INIT_PROGRESS] refresh_overdue_count_q nonzero during INIT/RESET — RTL-C-0009 gate fix broken");

  // =========================================================================
  // P_READY_STABLE
  // Contract (M14): once ST_READY is reached and there is NO legitimate fault
  // (temp_crit=0, ue_count < cascade threshold, refresh_debt < threshold),
  // ctrl_state_q must NOT spontaneously transition to ST_FAILED on the next cycle.
  //
  // This checks that READY is stable absent real fault conditions — not that
  // READY is permanent (it can legitimately exit via the fault paths below).
  // =========================================================================
  P_READY_STABLE: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (ctrl_state_q == ST_READY &&
     !temp_crit &&
     ue_count_global_q < UE_CASCADE_THRESH &&
     refresh_debt_count_q < REFRESH_DEBT_THRESH) |=>
      (ctrl_state_q != ST_FAILED)
  ) else $error("[SVA P_READY_STABLE] ST_READY dropped to ST_FAILED without a legitimate fault — spurious failure");

  // =========================================================================
  // Auxiliary safety properties (non-must-prove; diagnostic)
  // =========================================================================

  // M14: once FAILED, stays FAILED (terminal state — only reset exits)
  P_FAILED_STICKY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (ctrl_state_q == ST_FAILED) |=> (ctrl_state_q == ST_FAILED)
  ) else $error("[SVA P_FAILED_STICKY] ST_FAILED transitioned without reset — FSM coding error");

  // M15: same terminal property
  P_BB_FAILED_STICKY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (bb_state_q == BS_FAILED) |=> (bb_state_q == BS_FAILED)
  ) else $error("[SVA P_BB_FAILED_STICKY] BS_FAILED transitioned without reset — FSM coding error");

  // M14: INIT precedes READY (legal sequencing: RESET->INIT->READY)
  P_INIT_BEFORE_READY: assert property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    $rose(ctrl_state_q == ST_READY) |->
      $past(ctrl_state_q == ST_INIT, 1)
  ) else $error("[SVA P_INIT_BEFORE_READY] ST_READY reached without going through ST_INIT");

  // =========================================================================
  // Coverage
  // =========================================================================
  COV_M14_REACHED_READY: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (ctrl_state_q == ST_READY)
  );

  COV_M14_REACHED_FAILED: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (ctrl_state_q == ST_FAILED)
  );

  COV_M15_REACHED_READY: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (bb_state_q == BS_READY)
  );

  COV_M15_OVERDUE_NONZERO_IN_READY: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (bb_state_q == BS_READY && refresh_overdue_count_q > 6'h0)
  );

  COV_M14_TEMP_CRIT_ESCALATION: cover property (
    @(posedge clk_mem) disable iff (!rst_mem_n)
    (ctrl_state_q == ST_READY && $rose(temp_crit))
  );

endmodule
`default_nettype wire
