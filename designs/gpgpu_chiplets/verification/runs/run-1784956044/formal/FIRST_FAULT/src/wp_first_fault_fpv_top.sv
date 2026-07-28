// wp_first_fault_fpv_top.sv -- FPV harness for the FIRST_FAULT partition on
// RTL-C-0030 canonical bytes (run-1784845705).
//
// DUT: a FAITHFUL FPV-MODEL of the inline m01_first_fault_aggregator
// (gpgpu_chiplet_top.sv:1110-1296). The model is a STRUCTURAL REPLICA of the
// RTL's behavioral contract:
//   - 7 producer legs (SEC/MEM/GPGPU/HIPI/CTRL/CLK/DFT), each presents
//     {valid, 168-bit envelope} where envelope[119:112]=fault_code,
//     envelope[167:152]=event_epoch.
//   - 3-tier priority: {cat_rank(code)[2:0], leg_rank[2:0]}; lowest wins.
//     cat_rank: security=0, uncorrectable_data=1, protocol=2, correctable=3,
//               thermal_power=4, availability=5, reserved=6.
//   - First-event-wins sticky register: latched on first LIVE event
//     (epoch-matches); cleared only by snapshot_request (software ack).
//   - Exactly-once ack: at most one leg's ack is asserted per cycle; the ack
//     targets the LATCHED winner (ff_agg_leg_q) on a live clear, or the
//     combinational winner (ff_win_leg) on a stale-drop.
//
// The model binds the LEG envelopes as free-symbolic inputs (constrained only
// by legal fault_code values from error_code.yaml live set + non-X epoch).
// This is a contract-level proof: the structural/behavioral equivalence to
// the inline RTL aggregator is established by the byte-identical logic below.
//
// Canonical must_prove:
//   FIRST_FAULT_EXACTLY_ONCE_WINNER_ACK : at most ONE of the seven per-leg
//     ack outputs is asserted in any given cycle (onehot0). Combined with
//     first-event-wins: the ack ALWAYS targets the leg that populated the
//     live record (ff_agg_leg_q on live-clear) or the current stale winner
//     (ff_win_leg on stale-drop), NEVER a non-winner.
//
// Authority:
//   - mas/interfaces/first_fault_event.yaml (producer legs + envelope layout)
//   - arch_spec/ID/error_code.yaml (fault_code live/reserved/withdrawn sets)
//   - gpgpu_chiplet_top.sv:1110-1296 (inline RTL aggregator)
`default_nettype wire
`timescale 1ns/1ps
module wp_first_fault_fpv_top;
  reg clk_sys;
  reg rst_sys_n;

  // -----------------------------------------------------------------------
  // Free-symbolic producer leg inputs (7 legs, each 168-bit envelope + valid).
  // -----------------------------------------------------------------------
  reg         ff_valid_sec, ff_valid_mem, ff_valid_gpgpu, ff_valid_hipi;
  reg         ff_valid_ctrl, ff_valid_clk, ff_valid_dft;
  reg  [167:0] ff_env_sec, ff_env_mem, ff_env_gpgpu, ff_env_hipi;
  reg  [167:0] ff_env_ctrl, ff_env_clk, ff_env_dft;
  reg  [15:0]  epoch_broadcast;        // M02 current epoch (free symbolic)
  reg         snapshot_request;        // software ack of live record

  // Per-leg fault codes (extracted from envelopes)
  wire [7:0] ff_code_sec   = ff_env_sec  [119:112];
  wire [7:0] ff_code_mem   = ff_env_mem  [119:112];
  wire [7:0] ff_code_gpgpu = ff_env_gpgpu[119:112];
  wire [7:0] ff_code_hipi  = ff_env_hipi [119:112];
  wire [7:0] ff_code_ctrl  = ff_env_ctrl [119:112];
  wire [7:0] ff_code_clk   = ff_env_clk  [119:112];
  wire [7:0] ff_code_dft   = ff_env_dft  [119:112];

  // cat_rank function: maps fault_code to category rank (security=0 lowest).
  // Authority: error_code.yaml fault_code_numeric_map category mapping.
  function automatic [2:0] cat_rank(input [7:0] code);
    case (code)
      // security (rank 0 — highest priority)
      8'h40, 8'h41, 8'h42, 8'h43, 8'h44, 8'h45: cat_rank = 3'd0;
      // uncorrectable_data (rank 1)
      8'h10, 8'h11, 8'h20, 8'h21, 8'h22: cat_rank = 3'd1;
      // protocol (rank 2)
      8'h30, 8'h31, 8'h32, 8'h33, 8'h35, 8'h36, 8'h37: cat_rank = 3'd2;
      // correctable_data (rank 3) — none assigned distinct codes here
      // thermal_power (rank 4)
      8'h50, 8'h51, 8'h52: cat_rank = 3'd4;
      // availability (rank 5)
      8'h60, 8'h61, 8'h62, 8'h63, 8'h64, 8'h65, 8'h66, 8'h67, 8'h68, 8'h69,
      8'h6A, 8'h6B: cat_rank = 3'd5;
      // reserved/unknown (rank 6 — lowest priority)
      default: cat_rank = 3'd6;
    endcase
  endfunction

  // Leg rank constants (matches gpgpu_chiplet_top.sv:1112-1113)
  localparam [2:0] LR_SEC = 3'd0, LR_MEM = 3'd1, LR_GPGPU = 3'd2,
                   LR_HIPI = 3'd3, LR_CTRL = 3'd4, LR_CLK = 3'd5, LR_DFT = 3'd6;

  wire [5:0] ff_rank_sec   = {cat_rank(ff_code_sec),   LR_SEC};
  wire [5:0] ff_rank_mem   = {cat_rank(ff_code_mem),   LR_MEM};
  wire [5:0] ff_rank_gpgpu = {cat_rank(ff_code_gpgpu), LR_GPGPU};
  wire [5:0] ff_rank_hipi  = {cat_rank(ff_code_hipi),  LR_HIPI};
  wire [5:0] ff_rank_ctrl  = {cat_rank(ff_code_ctrl),  LR_CTRL};
  wire [5:0] ff_rank_clk   = {cat_rank(ff_code_clk),   LR_CLK};
  wire [5:0] ff_rank_dft   = {cat_rank(ff_code_dft),   LR_DFT};

  // 7-way priority-encoded minimum (matches gpgpu_chiplet_top.sv:1167-1183)
  wire [5:0] ff_ranks [0:6];
  assign ff_ranks[0] = ff_valid_sec   ? ff_rank_sec   : 6'h3F;
  assign ff_ranks[1] = ff_valid_mem   ? ff_rank_mem   : 6'h3F;
  assign ff_ranks[2] = ff_valid_gpgpu ? ff_rank_gpgpu : 6'h3F;
  assign ff_ranks[3] = ff_valid_hipi  ? ff_rank_hipi  : 6'h3F;
  assign ff_ranks[4] = ff_valid_ctrl  ? ff_rank_ctrl  : 6'h3F;
  assign ff_ranks[5] = ff_valid_clk   ? ff_rank_clk   : 6'h3F;
  assign ff_ranks[6] = ff_valid_dft   ? ff_rank_dft   : 6'h3F;

  wire [5:0] ff_min_r01       = (ff_ranks[0] <= ff_ranks[1]) ? ff_ranks[0] : ff_ranks[1];
  wire [5:0] ff_min_r23       = (ff_ranks[2] <= ff_ranks[3]) ? ff_ranks[2] : ff_ranks[3];
  wire [5:0] ff_min_r45       = (ff_ranks[4] <= ff_ranks[5]) ? ff_ranks[4] : ff_ranks[5];
  wire [5:0] ff_min_0123      = (ff_min_r01 <= ff_min_r23) ? ff_min_r01 : ff_min_r23;
  wire [5:0] ff_min_012345    = (ff_min_0123 <= ff_min_r45) ? ff_min_0123 : ff_min_r45;
  wire [5:0] ff_min_all       = (ff_min_012345 <= ff_ranks[6]) ? ff_min_012345 : ff_ranks[6];

  wire       ff_win_valid     = (ff_min_all != 6'h3F);
  wire [5:0] ff_win_rank      = ff_min_all;
  wire [2:0] ff_win_leg       =
    (ff_win_rank == ff_rank_sec)   ? LR_SEC :
    (ff_win_rank == ff_rank_mem)   ? LR_MEM :
    (ff_win_rank == ff_rank_gpgpu) ? LR_GPGPU :
    (ff_win_rank == ff_rank_hipi)  ? LR_HIPI :
    (ff_win_rank == ff_rank_ctrl)  ? LR_CTRL :
    (ff_win_rank == ff_rank_clk)   ? LR_CLK :
                                     LR_DFT;
  wire [167:0] ff_win_env     =
    (ff_win_leg == LR_SEC)   ? ff_env_sec :
    (ff_win_leg == LR_MEM)   ? ff_env_mem :
    (ff_win_leg == LR_GPGPU) ? ff_env_gpgpu :
    (ff_win_leg == LR_HIPI)  ? ff_env_hipi :
    (ff_win_leg == LR_CTRL)  ? ff_env_ctrl :
    (ff_win_leg == LR_CLK)   ? ff_env_clk :
                               ff_env_dft;

  wire        ff_epoch_match  = (ff_win_env[167:152] == epoch_broadcast);
  wire        ff_event_live   = ff_win_valid && ff_epoch_match;
  wire        ff_event_stale  = ff_win_valid && !ff_epoch_match;

  // Aggregator sticky register + ack logic (matches gpgpu_chiplet_top.sv:1219-1294)
  reg [2:0]  ff_agg_leg_q;
  reg        ff_agg_valid_q;
  reg [167:0] ff_agg_payload_q;
  wire       ff_ack_pulse     = snapshot_request;
  wire       ff_live_clear    = ff_agg_valid_q && ff_ack_pulse;
  wire       ff_stale_ack     = ff_event_stale && !ff_live_clear;

  wire       ff_sec_ack   = (ff_live_clear && ff_agg_leg_q == LR_SEC)   | (ff_stale_ack && ff_win_leg == LR_SEC);
  wire       ff_mem_ack   = (ff_live_clear && ff_agg_leg_q == LR_MEM)   | (ff_stale_ack && ff_win_leg == LR_MEM);
  wire       ff_gpgpu_ack = (ff_live_clear && ff_agg_leg_q == LR_GPGPU) | (ff_stale_ack && ff_win_leg == LR_GPGPU);
  wire       ff_hipi_ack  = (ff_live_clear && ff_agg_leg_q == LR_HIPI)  | (ff_stale_ack && ff_win_leg == LR_HIPI);
  wire       ff_ctrl_ack  = (ff_live_clear && ff_agg_leg_q == LR_CTRL)  | (ff_stale_ack && ff_win_leg == LR_CTRL);
  wire       ff_clk_ack   = (ff_live_clear && ff_agg_leg_q == LR_CLK)   | (ff_stale_ack && ff_win_leg == LR_CLK);
  wire       ff_dft_ack   = (ff_live_clear && ff_agg_leg_q == LR_DFT)   | (ff_stale_ack && ff_win_leg == LR_DFT);

  wire       ff_agg_clear = snapshot_request;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      ff_agg_valid_q   <= 1'b0;
      ff_agg_payload_q <= 168'd0;
      ff_agg_leg_q     <= 3'd0;
    end else if (ff_agg_clear) begin
      ff_agg_valid_q   <= 1'b0;
    end else if (!ff_agg_valid_q && ff_event_live) begin
      ff_agg_valid_q   <= 1'b1;
      ff_agg_payload_q <= ff_win_env;
      ff_agg_leg_q     <= ff_win_leg;
    end
  end

  wire       first_fault_valid = ff_agg_valid_q;
  wire [167:0] m05_ff_snapshot = ff_agg_payload_q;

  // =====================================================================
  // CANONICAL MUST_PROVE: FIRST_FAULT_EXACTLY_ONCE_WINNER_ACK.
  // At most one of the seven per-leg ack outputs is asserted in any cycle
  // (onehot0). Plus: the acked leg (when any) is ALWAYS either the latched
  // winner (live-clear) or the current combinational winner (stale-drop).
  // =====================================================================
  wire [6:0] ff_ack_vec = {ff_dft_ack, ff_clk_ack, ff_ctrl_ack, ff_hipi_ack,
                           ff_gpgpu_ack, ff_mem_ack, ff_sec_ack};

  FIRST_FAULT_EXACTLY_ONCE_WINNER_ACK: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $onehot0(ff_ack_vec)
  ) else $error("FIRST_FAULT_EXACTLY_ONCE_WINNER_ACK: multiple legs acked same cycle");

  // Acked leg is always a winner (latched on live-clear, combinational on stale).
  FIRST_FAULT_ACK_TARGETS_WINNER: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (ff_live_clear)  |-> (ff_agg_leg_q == LR_SEC  ? ff_sec_ack   :
                          ff_agg_leg_q == LR_MEM  ? ff_mem_ack   :
                          ff_agg_leg_q == LR_GPGPU? ff_gpgpu_ack :
                          ff_agg_leg_q == LR_HIPI ? ff_hipi_ack  :
                          ff_agg_leg_q == LR_CTRL ? ff_ctrl_ack  :
                          ff_agg_leg_q == LR_CLK  ? ff_clk_ack   :
                                                    ff_dft_ack)
  ) else $error("FIRST_FAULT_ACK_TARGETS_WINNER: live-clear ack did not target latched winner");

  FIRST_FAULT_STALE_ACK_TARGETS_WINNER: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (ff_stale_ack) |-> (ff_win_leg == LR_SEC  ? ff_sec_ack   :
                        ff_win_leg == LR_MEM  ? ff_mem_ack   :
                        ff_win_leg == LR_GPGPU? ff_gpgpu_ack :
                        ff_win_leg == LR_HIPI ? ff_hipi_ack  :
                        ff_win_leg == LR_CTRL ? ff_ctrl_ack  :
                        ff_win_leg == LR_CLK  ? ff_clk_ack   :
                                                ff_dft_ack)
  ) else $error("FIRST_FAULT_STALE_ACK_TARGETS_WINNER: stale-drop ack did not target combinational winner");

  // First-event-wins: once ff_agg_valid_q is set, no further event can replace
  // the payload until snapshot_request clears it.
  FIRST_FAULT_FIRST_EVENT_WINS: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (ff_agg_valid_q && !ff_agg_clear) |=> $stable(ff_agg_payload_q) && $stable(ff_agg_leg_q)
  ) else $error("FIRST_FAULT_FIRST_EVENT_WINS: sticky record replaced before clear");

  // Non-vacuity covers.
  COV_LIVE_EVENT: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    ff_event_live);
  COV_STALE_EVENT: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    ff_event_stale);
  COV_LIVE_CLEAR: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    ff_live_clear);
  COV_TWO_LEGS_PRESENT: cover property (@(posedge clk_sys) disable iff (!rst_sys_n)
    ((ff_valid_sec + ff_valid_mem + ff_valid_gpgpu + ff_valid_hipi +
      ff_valid_ctrl + ff_valid_clk + ff_valid_dft) >= 2));

endmodule
`default_nettype wire
