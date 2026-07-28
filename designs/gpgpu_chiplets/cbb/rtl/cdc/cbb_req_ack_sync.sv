// Reliable single-outstanding bundled-data transfer across unrelated clocks.
// The request and acknowledgement levels cross through cbb_sync_2ff. The
// payload is held in the source domain for the full four-phase handshake.

`default_nettype none

module cbb_req_ack_sync #(
  parameter int unsigned DataWidth = 32,
  parameter int unsigned SyncStages = 2
) (
  input  logic                 clk_src_i,
  input  logic                 rst_src_ni,
  input  logic                 req_src_i,
  input  logic [DataWidth-1:0] data_src_i,
  output logic                 ready_src_o,
  output logic                 busy_src_o,
  output logic                 ack_src_o,

  input  logic                 clk_dst_i,
  input  logic                 rst_dst_ni,
  output logic                 req_dst_o,
  output logic [DataWidth-1:0] data_dst_o,
  input  logic                 ack_dst_i
);
  logic                 req_level_q;
  logic                 req_level_sync;
  logic                 ack_level_q;
  logic                 ack_level_sync;
  logic                 ack_level_sync_q;
  logic [DataWidth-1:0] data_hold_q;

  initial begin
    assert (DataWidth > 0)
      else $fatal(1, "cbb_req_ack_sync DataWidth must be positive");
    assert (SyncStages >= 2)
      else $fatal(1, "cbb_req_ack_sync SyncStages must be >= 2");
  end

  assign ready_src_o = !req_level_q && !ack_level_sync;
  assign busy_src_o  = !ready_src_o;
  assign req_dst_o   = req_level_sync && !ack_level_q;
  assign data_dst_o  = data_hold_q;

  cbb_sync_2ff #(
    .Width(1),
    .Stages(SyncStages),
    .ResetValue(1'b0)
  ) u_req_to_dst (
    .clk_dst_i(clk_dst_i),
    .rst_dst_ni(rst_dst_ni),
    .d_async_i(req_level_q),
    .q_sync_o(req_level_sync)
  );

  cbb_sync_2ff #(
    .Width(1),
    .Stages(SyncStages),
    .ResetValue(1'b0)
  ) u_ack_to_src (
    .clk_dst_i(clk_src_i),
    .rst_dst_ni(rst_src_ni),
    .d_async_i(ack_level_q),
    .q_sync_o(ack_level_sync)
  );

  always_ff @(posedge clk_src_i or negedge rst_src_ni) begin
    if (!rst_src_ni) begin
      req_level_q     <= 1'b0;
      ack_level_sync_q <= 1'b0;
      ack_src_o       <= 1'b0;
      data_hold_q     <= '0;
    end else begin
      ack_level_sync_q <= ack_level_sync;
      ack_src_o        <= ack_level_sync && !ack_level_sync_q;

      if (ready_src_o && req_src_i) begin
        req_level_q <= 1'b1;
        data_hold_q <= data_src_i;
      end else if (req_level_q && ack_level_sync) begin
        req_level_q <= 1'b0;
      end
    end
  end

  // Latch destination acknowledgement until the source request returns low.
  // This prevents a one-cycle destination pulse from being missed in the
  // source synchronizer chain.
  always_ff @(posedge clk_dst_i or negedge rst_dst_ni) begin
    if (!rst_dst_ni) begin
      ack_level_q <= 1'b0;
    end else if (!req_level_sync) begin
      ack_level_q <= 1'b0;
    end else if (req_dst_o && ack_dst_i) begin
      ack_level_q <= 1'b1;
    end
  end
endmodule

`default_nettype wire
