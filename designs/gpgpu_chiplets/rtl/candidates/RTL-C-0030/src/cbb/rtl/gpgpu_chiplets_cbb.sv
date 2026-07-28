//==============================================================================
// GPGPU Chiplets Common Building Blocks
//
// Scope:
//   Project-local reusable CBB starter library for wrapper/adaptor RTL.
//   This file must not be edited into the frozen rtl/gpgpu or rtl/dram trees.
//
// Source contracts:
//   wiki/cbb/sync/2ff-sync.md
//   wiki/cbb/clock-reset/reset-synchronizer-release-contract.md
//   wiki/cbb/fifo-buffer/async-fifo-gray-pointer-cdc-contract.md
//   wiki/cbb/fifo-buffer/sync-fifo.md
//   wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md
//   wiki/cbb/arbiters/round-robin-arbiter-contract.md
//==============================================================================

`default_nettype none

module cbb_sync_2ff #(
  parameter int Width = 1,
  parameter int Stages = 2,
  parameter logic ResetValue = 1'b0
) (
  input  logic             clk_dst_i,
  input  logic             rst_dst_ni,
  input  logic [Width-1:0] d_async_i,
  output logic [Width-1:0] q_sync_o
);
  (* async_reg = "true" *) logic [Width-1:0] sync_q [Stages];

  initial begin
    assert (Width > 0) else $fatal(1, "cbb_sync_2ff Width must be positive");
    assert (Stages >= 2) else $fatal(1, "cbb_sync_2ff Stages must be >= 2");
  end

  always_ff @(posedge clk_dst_i or negedge rst_dst_ni) begin
    if (!rst_dst_ni) begin
      for (int unsigned i = 0; i < Stages; i++) begin
        sync_q[i] <= {Width{ResetValue}};
      end
    end else begin
      sync_q[0] <= d_async_i;
      for (int unsigned i = 1; i < Stages; i++) begin
        sync_q[i] <= sync_q[i-1];
      end
    end
  end

  assign q_sync_o = sync_q[Stages-1];
endmodule

module cbb_reset_sync #(
  parameter int Stages = 2
) (
  input  logic clk_i,
  input  logic rst_async_ni,
  output logic rst_sync_ni
);
  logic sync_rst_n;

  cbb_sync_2ff #(
    .Width(1),
    .Stages(Stages),
    .ResetValue(1'b0)
  ) u_reset_sync (
    .clk_dst_i(clk_i),
    .rst_dst_ni(rst_async_ni),
    .d_async_i(1'b1),
    .q_sync_o(sync_rst_n)
  );

  assign rst_sync_ni = sync_rst_n;
endmodule

module cbb_pulse_toggle_sync #(
  parameter int SyncStages = 2
) (
  input  logic clk_src_i,
  input  logic rst_src_ni,
  input  logic pulse_src_i,
  input  logic clk_dst_i,
  input  logic rst_dst_ni,
  output logic pulse_dst_o
);
  logic toggle_src_q;
  logic toggle_dst_sync;
  logic toggle_dst_q;

  always_ff @(posedge clk_src_i or negedge rst_src_ni) begin
    if (!rst_src_ni) begin
      toggle_src_q <= 1'b0;
    end else if (pulse_src_i) begin
      toggle_src_q <= ~toggle_src_q;
    end
  end

  cbb_sync_2ff #(
    .Width(1),
    .Stages(SyncStages),
    .ResetValue(1'b0)
  ) u_toggle_sync (
    .clk_dst_i(clk_dst_i),
    .rst_dst_ni(rst_dst_ni),
    .d_async_i(toggle_src_q),
    .q_sync_o(toggle_dst_sync)
  );

  always_ff @(posedge clk_dst_i or negedge rst_dst_ni) begin
    if (!rst_dst_ni) begin
      toggle_dst_q <= 1'b0;
    end else begin
      toggle_dst_q <= toggle_dst_sync;
    end
  end

  assign pulse_dst_o = toggle_dst_sync ^ toggle_dst_q;
endmodule

module cbb_sync_fifo #(
  parameter int Width = 64,
  parameter int Depth = 4,
  localparam int PtrWidth = (Depth <= 1) ? 1 : $clog2(Depth),
  localparam int CountWidth = $clog2(Depth + 1)
) (
  input  logic                  clk_i,
  input  logic                  rst_ni,
  input  logic                  clr_i,
  input  logic                  wr_valid_i,
  output logic                  wr_ready_o,
  input  logic [Width-1:0]      wr_data_i,
  output logic                  rd_valid_o,
  input  logic                  rd_ready_i,
  output logic [Width-1:0]      rd_data_o,
  output logic                  full_o,
  output logic                  empty_o,
  output logic [CountWidth-1:0] depth_o
);
  logic [Width-1:0] mem_q [Depth];
  logic [PtrWidth-1:0] wr_ptr_q;
  logic [PtrWidth-1:0] rd_ptr_q;
  logic [CountWidth-1:0] count_q;

  wire do_write = wr_valid_i && wr_ready_o;
  wire do_read  = rd_valid_o && rd_ready_i;

  initial begin
    assert (Width > 0) else $fatal(1, "cbb_sync_fifo Width must be positive");
    assert (Depth > 0) else $fatal(1, "cbb_sync_fifo Depth must be positive");
  end

  assign full_o     = (count_q == CountWidth'(Depth));
  assign empty_o    = (count_q == '0);
  assign wr_ready_o = !full_o || do_read;
  assign rd_valid_o = !empty_o;
  assign rd_data_o  = mem_q[rd_ptr_q];
  assign depth_o    = count_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      wr_ptr_q <= '0;
      rd_ptr_q <= '0;
      count_q  <= '0;
    end else if (clr_i) begin
      wr_ptr_q <= '0;
      rd_ptr_q <= '0;
      count_q  <= '0;
    end else begin
      if (do_write) begin
        mem_q[wr_ptr_q] <= wr_data_i;
        wr_ptr_q <= (wr_ptr_q == PtrWidth'(Depth-1)) ? '0 : wr_ptr_q + 1'b1;
      end
      if (do_read) begin
        rd_ptr_q <= (rd_ptr_q == PtrWidth'(Depth-1)) ? '0 : rd_ptr_q + 1'b1;
      end

      unique case ({do_write, do_read})
        2'b10: count_q <= count_q + 1'b1;
        2'b01: count_q <= count_q - 1'b1;
        default: count_q <= count_q;
      endcase
    end
  end
endmodule

module cbb_skid_buffer #(
  parameter int Width = 64
) (
  input  logic             clk_i,
  input  logic             rst_ni,
  input  logic             in_valid_i,
  output logic             in_ready_o,
  input  logic [Width-1:0] in_data_i,
  output logic             out_valid_o,
  input  logic             out_ready_i,
  output logic [Width-1:0] out_data_o
);
  logic             full_q;
  logic [Width-1:0] data_q;

  initial begin
    assert (Width > 0) else $fatal(1, "cbb_skid_buffer Width must be positive");
  end

  assign in_ready_o  = !full_q || out_ready_i;
  assign out_valid_o = full_q || in_valid_i;
  assign out_data_o  = full_q ? data_q : in_data_i;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      full_q <= 1'b0;
      data_q <= '0;
    end else if (out_ready_i) begin
      if (full_q) begin
        if (in_valid_i) begin
          full_q <= 1'b1;
          data_q <= in_data_i;
        end else begin
          full_q <= 1'b0;
        end
      end
    end else if (!full_q && in_valid_i) begin
      full_q <= 1'b1;
      data_q <= in_data_i;
    end
  end
endmodule

module cbb_stream_register #(
  parameter int Width = 64
) (
  input  logic             clk_i,
  input  logic             rst_ni,
  input  logic             valid_i,
  output logic             ready_o,
  input  logic [Width-1:0] data_i,
  output logic             valid_o,
  input  logic             ready_i,
  output logic [Width-1:0] data_o
);
  cbb_skid_buffer #(
    .Width(Width)
  ) u_skid (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .in_valid_i(valid_i),
    .in_ready_o(ready_o),
    .in_data_i(data_i),
    .out_valid_o(valid_o),
    .out_ready_i(ready_i),
    .out_data_o(data_o)
  );
endmodule

module cbb_fixed_priority_arbiter #(
  parameter int NumReq = 4,
  parameter bit HighIndexPriority = 1'b0,
  localparam int IdxWidth = (NumReq <= 1) ? 1 : $clog2(NumReq)
) (
  input  logic [NumReq-1:0]   req_i,
  input  logic [NumReq-1:0]   mask_i,
  output logic [NumReq-1:0]   gnt_o,
  output logic                grant_valid_o,
  output logic [IdxWidth-1:0] grant_idx_o
);
  logic [NumReq-1:0] req_masked;

  initial begin
    assert (NumReq > 0) else $fatal(1, "cbb_fixed_priority_arbiter NumReq must be positive");
  end

  assign req_masked = req_i & mask_i;

  always_comb begin
    gnt_o = '0;
    grant_valid_o = 1'b0;
    grant_idx_o = '0;
    if (HighIndexPriority) begin
      for (int signed i = NumReq - 1; i >= 0; i--) begin
        if (!grant_valid_o && req_masked[i]) begin
          gnt_o[i] = 1'b1;
          grant_valid_o = 1'b1;
          grant_idx_o = IdxWidth'(i);
        end
      end
    end else begin
      for (int unsigned i = 0; i < NumReq; i++) begin
        if (!grant_valid_o && req_masked[i]) begin
          gnt_o[i] = 1'b1;
          grant_valid_o = 1'b1;
          grant_idx_o = IdxWidth'(i);
        end
      end
    end
  end
endmodule

module cbb_round_robin_arbiter #(
  parameter int NumReq = 4,
  localparam int IdxWidth = (NumReq <= 1) ? 1 : $clog2(NumReq)
) (
  input  logic                 clk_i,
  input  logic                 rst_ni,
  input  logic [NumReq-1:0]    req_i,
  input  logic [NumReq-1:0]    mask_i,
  input  logic                 consume_i,
  output logic [NumReq-1:0]    gnt_o,
  output logic                 grant_valid_o,
  output logic [IdxWidth-1:0]  grant_idx_o
);
  logic [IdxWidth-1:0] ptr_q;
  logic [NumReq-1:0] req_masked;

  initial begin
    assert (NumReq > 0) else $fatal(1, "cbb_round_robin_arbiter NumReq must be positive");
  end

  assign req_masked = req_i & mask_i;

  always_comb begin
    gnt_o = '0;
    grant_valid_o = 1'b0;
    grant_idx_o = '0;
    for (int unsigned off = 0; off < NumReq; off++) begin
      int unsigned idx;
      idx = (int'(ptr_q) + off) % NumReq;
      if (!grant_valid_o && req_masked[idx]) begin
        gnt_o[idx] = 1'b1;
        grant_valid_o = 1'b1;
        grant_idx_o = IdxWidth'(idx);
      end
    end
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      ptr_q <= '0;
    end else if (consume_i && grant_valid_o) begin
      ptr_q <= (grant_idx_o == IdxWidth'(NumReq-1)) ? '0 : grant_idx_o + 1'b1;
    end
  end
endmodule

module cbb_credit_scoreboard #(
  parameter int MaxOutstanding = 8,
  parameter int IdWidth = 4,
  localparam int CountWidth = $clog2(MaxOutstanding + 1),
  localparam int EntryIdxWidth = (MaxOutstanding <= 1) ? 1 : $clog2(MaxOutstanding)
) (
  input  logic                  clk_i,
  input  logic                  rst_ni,
  input  logic                  clear_i,
  input  logic                  alloc_valid_i,
  input  logic [IdWidth-1:0]    alloc_id_i,
  input  logic                  free_valid_i,
  input  logic [IdWidth-1:0]    free_id_i,
  output logic                  can_alloc_o,
  output logic [CountWidth-1:0] outstanding_o,
  output logic                  idle_o,
  output logic                  err_o
);
  logic [MaxOutstanding-1:0] active_q;
  logic [CountWidth-1:0] count_q;
  logic err_q;
  logic [EntryIdxWidth-1:0] alloc_idx;
  logic [EntryIdxWidth-1:0] free_idx;

  wire alloc_id_legal = (alloc_id_i < IdWidth'(MaxOutstanding));
  wire free_id_legal  = (free_id_i  < IdWidth'(MaxOutstanding));
  wire alloc_dup      = alloc_id_legal && active_q[alloc_idx];
  wire free_missing   = free_id_legal && !active_q[free_idx];
  wire alloc_full     = (count_q == CountWidth'(MaxOutstanding)) && alloc_valid_i && !free_valid_i;
  wire alloc_err      = alloc_valid_i && (!alloc_id_legal || alloc_dup || alloc_full);
  wire free_err       = free_valid_i && (!free_id_legal || free_missing);

  initial begin
    assert (MaxOutstanding > 0) else $fatal(1, "cbb_credit_scoreboard MaxOutstanding must be positive");
    assert (IdWidth > 0) else $fatal(1, "cbb_credit_scoreboard IdWidth must be positive");
    assert ((1 << IdWidth) >= MaxOutstanding) else $fatal(1, "IdWidth cannot address MaxOutstanding entries");
  end

  assign alloc_idx = alloc_id_i[EntryIdxWidth-1:0];
  assign free_idx  = free_id_i[EntryIdxWidth-1:0];
  assign can_alloc_o   = (count_q < CountWidth'(MaxOutstanding)) && !err_q;
  assign outstanding_o = count_q;
  assign idle_o        = (count_q == '0) && (active_q == '0);
  assign err_o         = err_q || alloc_err || free_err;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      active_q <= '0;
      count_q  <= '0;
      err_q    <= 1'b0;
    end else if (clear_i) begin
      active_q <= '0;
      count_q  <= '0;
      err_q    <= 1'b0;
    end else begin
      if (alloc_err || free_err) begin
        err_q <= 1'b1;
      end

      if (alloc_valid_i && !alloc_err) begin
        active_q[alloc_idx] <= 1'b1;
      end
      if (free_valid_i && !free_err) begin
        active_q[free_idx] <= 1'b0;
      end

      unique case ({alloc_valid_i && !alloc_err, free_valid_i && !free_err})
        2'b10: count_q <= count_q + 1'b1;
        2'b01: count_q <= count_q - 1'b1;
        default: count_q <= count_q;
      endcase
    end
  end
endmodule

module cbb_async_fifo_gray #(
  parameter int Width = 64,
  parameter int Depth = 4,
  parameter int SyncStages = 2,
  localparam int AddrWidth = (Depth <= 2) ? 1 : $clog2(Depth),
  localparam int PtrWidth = AddrWidth + 1
) (
  input  logic             clk_w_i,
  input  logic             rst_w_ni,
  input  logic             w_valid_i,
  output logic             w_ready_o,
  input  logic [Width-1:0] w_data_i,
  input  logic             clk_r_i,
  input  logic             rst_r_ni,
  output logic             r_valid_o,
  input  logic             r_ready_i,
  output logic [Width-1:0] r_data_o
);
  logic [Width-1:0] mem_q [Depth];
  logic [PtrWidth-1:0] wbin_q;
  logic [PtrWidth-1:0] rbin_q;
  logic [PtrWidth-1:0] wgray_q;
  logic [PtrWidth-1:0] rgray_q;
  logic [PtrWidth-1:0] wgray_sync_r;
  logic [PtrWidth-1:0] rgray_sync_w;
  logic full_q;
  logic empty_q;

  function automatic logic [PtrWidth-1:0] bin2gray(input logic [PtrWidth-1:0] bin);
    bin2gray = (bin >> 1) ^ bin;
  endfunction

  function automatic logic [PtrWidth-1:0] invert_gray_msb2(input logic [PtrWidth-1:0] gray);
    invert_gray_msb2 = gray;
    invert_gray_msb2[PtrWidth-1] = ~gray[PtrWidth-1];
    invert_gray_msb2[PtrWidth-2] = ~gray[PtrWidth-2];
  endfunction

  wire w_fire = w_valid_i && !full_q;
  wire r_fire = r_ready_i && !empty_q;
  wire [PtrWidth-1:0] wbin_next  = wbin_q + PtrWidth'(w_fire);
  wire [PtrWidth-1:0] rbin_next  = rbin_q + PtrWidth'(r_fire);
  wire [PtrWidth-1:0] wgray_next = bin2gray(wbin_next);
  wire [PtrWidth-1:0] rgray_next = bin2gray(rbin_next);
  wire full_next = (wgray_next == invert_gray_msb2(rgray_sync_w));
  wire empty_next = (rgray_next == wgray_sync_r);

  initial begin
    assert (Width > 0) else $fatal(1, "cbb_async_fifo_gray Width must be positive");
    assert (Depth >= 2) else $fatal(1, "cbb_async_fifo_gray Depth must be >= 2");
    assert ((Depth & (Depth - 1)) == 0) else $fatal(1, "cbb_async_fifo_gray Depth must be a power of two");
  end

  assign w_ready_o = !full_q;
  assign r_valid_o = !empty_q;
  assign r_data_o  = mem_q[rbin_q[AddrWidth-1:0]];

  cbb_sync_2ff #(
    .Width(PtrWidth),
    .Stages(SyncStages),
    .ResetValue(1'b0)
  ) u_rptr_to_wclk (
    .clk_dst_i(clk_w_i),
    .rst_dst_ni(rst_w_ni),
    .d_async_i(rgray_q),
    .q_sync_o(rgray_sync_w)
  );

  cbb_sync_2ff #(
    .Width(PtrWidth),
    .Stages(SyncStages),
    .ResetValue(1'b0)
  ) u_wptr_to_rclk (
    .clk_dst_i(clk_r_i),
    .rst_dst_ni(rst_r_ni),
    .d_async_i(wgray_q),
    .q_sync_o(wgray_sync_r)
  );

  always_ff @(posedge clk_w_i or negedge rst_w_ni) begin
    if (!rst_w_ni) begin
      wbin_q  <= '0;
      wgray_q <= '0;
      full_q  <= 1'b0;
    end else begin
      if (w_fire) begin
        mem_q[wbin_q[AddrWidth-1:0]] <= w_data_i;
        wbin_q  <= wbin_next;
        wgray_q <= wgray_next;
      end
      full_q <= full_next;
    end
  end

  always_ff @(posedge clk_r_i or negedge rst_r_ni) begin
    if (!rst_r_ni) begin
      rbin_q  <= '0;
      rgray_q <= '0;
      empty_q <= 1'b1;
    end else begin
      if (r_fire) begin
        rbin_q  <= rbin_next;
        rgray_q <= rgray_next;
      end
      empty_q <= empty_next;
    end
  end
endmodule

`default_nettype wire
