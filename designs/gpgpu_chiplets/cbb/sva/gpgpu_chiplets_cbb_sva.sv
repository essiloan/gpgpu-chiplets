//==============================================================================
// GPGPU Chiplets CBB SVA Library
//
// Bindable assertion modules for designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv.
// Keep assumptions in formal harnesses; this file focuses on reusable guarantees.
//==============================================================================

`default_nettype none

module cbb_valid_ready_sva #(
  parameter int Width = 64
) (
  input logic             clk_i,
  input logic             rst_ni,
  input logic             valid_o,
  input logic             ready_i,
  input logic [Width-1:0] data_o
);
  initial begin
    assert (Width > 0) else $fatal(1, "cbb_valid_ready_sva Width must be positive");
  end

  property p_data_stable_when_stalled;
    @(posedge clk_i) disable iff (!rst_ni)
      valid_o && !ready_i |=> valid_o && $stable(data_o);
  endproperty

  a_data_stable_when_stalled: assert property (p_data_stable_when_stalled);
endmodule

module cbb_sync_fifo_sva #(
  parameter int Width = 64,
  parameter int Depth = 4,
  localparam int CountWidth = $clog2(Depth + 1)
) (
  input logic                  clk_i,
  input logic                  rst_ni,
  input logic                  clr_i,
  input logic                  wr_valid_i,
  input logic                  wr_ready_o,
  input logic                  rd_valid_o,
  input logic                  rd_ready_i,
  input logic [Width-1:0]      rd_data_o,
  input logic                  full_o,
  input logic                  empty_o,
  input logic [CountWidth-1:0] depth_o
);
  initial begin
    assert (Width > 0) else $fatal(1, "cbb_sync_fifo_sva Width must be positive");
    assert (Depth > 0) else $fatal(1, "cbb_sync_fifo_sva Depth must be positive");
  end

  a_depth_range: assert property (@(posedge clk_i) disable iff (!rst_ni)
    depth_o <= CountWidth'(Depth));

  a_full_depth: assert property (@(posedge clk_i) disable iff (!rst_ni)
    full_o |-> depth_o == CountWidth'(Depth));

  a_empty_depth: assert property (@(posedge clk_i) disable iff (!rst_ni)
    empty_o |-> depth_o == '0);

  a_no_write_when_not_ready: assert property (@(posedge clk_i) disable iff (!rst_ni)
    wr_valid_i && !wr_ready_o |-> full_o && !rd_ready_i);

  a_data_stable_when_stalled: assert property (@(posedge clk_i) disable iff (!rst_ni || clr_i)
    rd_valid_o && !rd_ready_i |=> rd_valid_o && $stable(rd_data_o));
endmodule

module cbb_arbiter_sva #(
  parameter int NumReq = 4
) (
  input logic [NumReq-1:0] req_i,
  input logic [NumReq-1:0] mask_i,
  input logic [NumReq-1:0] gnt_o,
  input logic              grant_valid_o
);
  initial begin
    assert (NumReq > 0) else $fatal(1, "cbb_arbiter_sva NumReq must be positive");
  end

  always_comb begin
    a_onehot0_grant: assert ($onehot0(gnt_o));
    a_grant_only_when_requested: assert ((gnt_o & ~(req_i & mask_i)) == '0);
    a_grant_valid_matches_grant: assert (grant_valid_o == (|gnt_o));
  end
endmodule

module cbb_credit_scoreboard_sva #(
  parameter int MaxOutstanding = 8,
  parameter int CountWidth = $clog2(MaxOutstanding + 1)
) (
  input logic                  clk_i,
  input logic                  rst_ni,
  input logic [CountWidth-1:0] outstanding_o,
  input logic                  idle_o,
  input logic                  err_o
);
  initial begin
    assert (MaxOutstanding > 0) else $fatal(1, "cbb_credit_scoreboard_sva MaxOutstanding must be positive");
  end

  a_outstanding_range: assert property (@(posedge clk_i) disable iff (!rst_ni)
    outstanding_o <= CountWidth'(MaxOutstanding));

  a_idle_implies_zero: assert property (@(posedge clk_i) disable iff (!rst_ni)
    idle_o |-> outstanding_o == '0);

  a_error_not_unknown: assert property (@(posedge clk_i) disable iff (!rst_ni)
    !$isunknown(err_o));
endmodule

module cbb_gray_pointer_sva #(
  parameter int PtrWidth = 3
) (
  input logic                clk_i,
  input logic                rst_ni,
  input logic [PtrWidth-1:0] gray_i
);
  initial begin
    assert (PtrWidth >= 2) else $fatal(1, "cbb_gray_pointer_sva PtrWidth must be >= 2");
  end

  a_gray_one_bit_or_hold: assert property (@(posedge clk_i) disable iff (!rst_ni)
    $countones(gray_i ^ $past(gray_i)) <= 1);
endmodule

`default_nettype wire
