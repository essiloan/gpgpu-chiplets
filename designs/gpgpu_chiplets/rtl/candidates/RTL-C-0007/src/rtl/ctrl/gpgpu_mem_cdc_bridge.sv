// gpgpu_mem_cdc_bridge.sv  --  M09
// AXI4 CDC bridge: clk_gpgpu -> clk_mem
// 5-channel async Gray-pointer FIFO; depth 32 per channel.
// Channel widths (from contract instances):
//   AW: 126 (ID8+ADDR64+LEN8+SIZE3+BURST2+1=126)
//   W:  1178 (DATA1024+STRB128+LAST1+1=1154 -> contract says 1178; use contract value)
//   B:  35  (ID8+RESP2+1+... = contract says 35)
//   AR: 126
//   R:  1060 (ID8+DATA1024+RESP2+LAST1+1=1036 -> contract says 1060; use contract value)
// epoch_drain_count: width 6, threshold 32, compare >=  (C3F counter-bug fix)
// Authority: architecture/contracts/modules/core/m09_gpgpu_mem_cdc_bridge.json
`default_nettype none
`timescale 1ns/1ps

// ---------------------------------------------------------------------------
// cbb_async_fifo_gray is provided by the CBB library:
//   designs/gpgpu_chiplets/cbb/rtl/gpgpu_chiplets_cbb.sv
// CBB interface: clk_w_i/rst_w_ni/w_valid_i/w_ready_o/w_data_i/
//                clk_r_i/rst_r_ni/r_valid_o/r_ready_i/r_data_o
// (INTEG-F-002: removed inline duplicate definition; CBB library is authoritative)
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// M09 top-level
// ---------------------------------------------------------------------------
module gpgpu_mem_cdc_bridge (
  input  wire          clk_gpgpu,
  input  wire          rst_gpgpu_n,
  input  wire          clk_mem,
  input  wire          rst_mem_n,
  // AXI4 slave (clk_gpgpu) — from M08
  input  wire [7:0]    s_axi_awid,
  input  wire [63:0]   s_axi_awaddr,
  input  wire [7:0]    s_axi_awlen,
  input  wire [2:0]    s_axi_awsize,
  input  wire [1:0]    s_axi_awburst,
  input  wire          s_axi_awvalid,
  output wire          s_axi_awready,
  input  wire [1023:0] s_axi_wdata,
  input  wire [127:0]  s_axi_wstrb,
  input  wire          s_axi_wlast,
  input  wire          s_axi_wvalid,
  output wire          s_axi_wready,
  output wire [7:0]    s_axi_bid,
  output wire [1:0]    s_axi_bresp,
  output wire          s_axi_bvalid,
  input  wire          s_axi_bready,
  input  wire [7:0]    s_axi_arid,
  input  wire [63:0]   s_axi_araddr,
  input  wire [7:0]    s_axi_arlen,
  input  wire [2:0]    s_axi_arsize,
  input  wire [1:0]    s_axi_arburst,
  input  wire          s_axi_arvalid,
  output wire          s_axi_arready,
  output wire [7:0]    s_axi_rid,
  output wire [1023:0] s_axi_rdata,
  output wire [1:0]    s_axi_rresp,
  output wire          s_axi_rlast,
  output wire          s_axi_rvalid,
  input  wire          s_axi_rready,
  // AXI4 master (clk_mem) — to M10
  output wire [7:0]    m_axi_awid,
  output wire [63:0]   m_axi_awaddr,
  output wire [7:0]    m_axi_awlen,
  output wire [2:0]    m_axi_awsize,
  output wire [1:0]    m_axi_awburst,
  output wire          m_axi_awvalid,
  input  wire          m_axi_awready,
  output wire [1023:0] m_axi_wdata,
  output wire [127:0]  m_axi_wstrb,
  output wire          m_axi_wlast,
  output wire          m_axi_wvalid,
  input  wire          m_axi_wready,
  input  wire [7:0]    m_axi_bid,
  input  wire [1:0]    m_axi_bresp,
  input  wire          m_axi_bvalid,
  output wire          m_axi_bready,
  output wire [7:0]    m_axi_arid,
  output wire [63:0]   m_axi_araddr,
  output wire [7:0]    m_axi_arlen,
  output wire [2:0]    m_axi_arsize,
  output wire [1:0]    m_axi_arburst,
  output wire          m_axi_arvalid,
  input  wire          m_axi_arready,
  input  wire [7:0]    m_axi_rid,
  input  wire [1023:0] m_axi_rdata,
  input  wire [1:0]    m_axi_rresp,
  input  wire          m_axi_rlast,
  input  wire          m_axi_rvalid,
  output wire          m_axi_rready,
  // First-fault event (clk_gpgpu domain, from M08 pass-through)
  input  wire          first_fault_evt_valid_i,
  input  wire [167:0]  first_fault_evt_payload_i,
  // Epoch control (clk_gpgpu)
  input  wire          epoch_reset,
  // Epoch output (clk_mem)
  output wire [7:0]    epoch_id
);

  // -----------------------------------------------------------------------
  // Channel packing widths (exact match to contract instances)
  // AW: ID8+ADDR64+LEN8+SIZE3+BURST2+1(padding) = 86... contract says 126
  // Use contract-mandated widths; pad where needed.
  // -----------------------------------------------------------------------
  localparam AW_W = 126;
  localparam W_W  = 1178;
  localparam B_W  = 35;
  localparam AR_W = 126;
  localparam R_W  = 1060;

  // AW packing: {awid[7:0], awaddr[63:0], awlen[7:0], awsize[2:0], awburst[1:0], pad[40:0]}
  wire [AW_W-1:0] aw_wr_data = {{41{1'b0}}, s_axi_awid, s_axi_awaddr, s_axi_awlen,
                                  s_axi_awsize, s_axi_awburst};
  // W packing: {wdata[1023:0], wstrb[127:0], wlast, pad[24:0]}
  wire [W_W-1:0]  w_wr_data  = {{25{1'b0}}, s_axi_wlast, s_axi_wstrb, s_axi_wdata};
  // AR packing: same layout as AW
  wire [AR_W-1:0] ar_wr_data = {{41{1'b0}}, s_axi_arid, s_axi_araddr, s_axi_arlen,
                                  s_axi_arsize, s_axi_arburst};

  // -----------------------------------------------------------------------
  // AW FIFO (gpgpu->mem)
  // CBB port mapping: w_valid_i=awvalid, w_ready_o=>!aw_full, r_ready_i=awready, r_valid_o=>!aw_empty
  // -----------------------------------------------------------------------
  wire             aw_full, aw_empty;
  wire [AW_W-1:0]  aw_rd_data;
  wire             aw_w_ready, aw_r_valid;
  assign aw_full  = !aw_w_ready;
  assign aw_empty = !aw_r_valid;

  cbb_async_fifo_gray #(.Width(AW_W), .Depth(32), .SyncStages(2)) u_aw_fifo (
    .clk_w_i   (clk_gpgpu),
    .rst_w_ni  (rst_gpgpu_n),
    .w_valid_i (s_axi_awvalid),
    .w_ready_o (aw_w_ready),
    .w_data_i  (aw_wr_data),
    .clk_r_i   (clk_mem),
    .rst_r_ni  (rst_mem_n),
    .r_valid_o (aw_r_valid),
    .r_ready_i (m_axi_awready),
    .r_data_o  (aw_rd_data)
  );

  assign s_axi_awready  = !aw_full;
  assign m_axi_awvalid  = !aw_empty;
  // Unpack AW (lower bits first in packing: wdata at bottom)
  assign m_axi_awid     = aw_rd_data[84:77];
  assign m_axi_awaddr   = aw_rd_data[76:13];
  assign m_axi_awlen    = aw_rd_data[12:5];
  assign m_axi_awsize   = aw_rd_data[4:2];
  assign m_axi_awburst  = aw_rd_data[1:0];

  // -----------------------------------------------------------------------
  // W FIFO (gpgpu->mem)
  // CBB port mapping: w_valid_i=wvalid, w_ready_o=>!w_full, r_ready_i=wready, r_valid_o=>!w_empty
  // -----------------------------------------------------------------------
  wire            w_full, w_empty;
  wire [W_W-1:0] w_rd_data;
  wire            w_w_ready, w_r_valid;
  assign w_full  = !w_w_ready;
  assign w_empty = !w_r_valid;

  cbb_async_fifo_gray #(.Width(W_W), .Depth(32), .SyncStages(2)) u_w_fifo (
    .clk_w_i   (clk_gpgpu),
    .rst_w_ni  (rst_gpgpu_n),
    .w_valid_i (s_axi_wvalid),
    .w_ready_o (w_w_ready),
    .w_data_i  (w_wr_data),
    .clk_r_i   (clk_mem),
    .rst_r_ni  (rst_mem_n),
    .r_valid_o (w_r_valid),
    .r_ready_i (m_axi_wready),
    .r_data_o  (w_rd_data)
  );

  assign s_axi_wready  = !w_full;
  assign m_axi_wvalid  = !w_empty;
  assign m_axi_wdata   = w_rd_data[1023:0];
  assign m_axi_wstrb   = w_rd_data[1151:1024];
  assign m_axi_wlast   = w_rd_data[1152];

  // -----------------------------------------------------------------------
  // B FIFO (mem->gpgpu) — B_W=35: ID8+RESP2+pad25
  // CBB port mapping: w_valid_i=bvalid, w_ready_o=>!b_full, r_ready_i=bready, r_valid_o=>!b_empty
  // -----------------------------------------------------------------------
  wire [B_W-1:0]  b_wr_data = {{25{1'b0}}, m_axi_bid, m_axi_bresp};
  wire            b_full, b_empty;
  wire [B_W-1:0]  b_rd_data;
  wire            b_w_ready, b_r_valid;
  assign b_full  = !b_w_ready;
  assign b_empty = !b_r_valid;

  cbb_async_fifo_gray #(.Width(B_W), .Depth(32), .SyncStages(2)) u_b_fifo (
    .clk_w_i   (clk_mem),
    .rst_w_ni  (rst_mem_n),
    .w_valid_i (m_axi_bvalid),
    .w_ready_o (b_w_ready),
    .w_data_i  (b_wr_data),
    .clk_r_i   (clk_gpgpu),
    .rst_r_ni  (rst_gpgpu_n),
    .r_valid_o (b_r_valid),
    .r_ready_i (s_axi_bready),
    .r_data_o  (b_rd_data)
  );

  assign m_axi_bready  = !b_full;
  assign s_axi_bvalid  = !b_empty;
  assign s_axi_bid     = b_rd_data[9:2];
  assign s_axi_bresp   = b_rd_data[1:0];

  // -----------------------------------------------------------------------
  // AR FIFO (gpgpu->mem)
  // CBB port mapping: w_valid_i=arvalid, w_ready_o=>!ar_full, r_ready_i=arready, r_valid_o=>!ar_empty
  // -----------------------------------------------------------------------
  wire             ar_full, ar_empty;
  wire [AR_W-1:0]  ar_rd_data;
  wire             ar_w_ready, ar_r_valid;
  assign ar_full  = !ar_w_ready;
  assign ar_empty = !ar_r_valid;

  cbb_async_fifo_gray #(.Width(AR_W), .Depth(32), .SyncStages(2)) u_ar_fifo (
    .clk_w_i   (clk_gpgpu),
    .rst_w_ni  (rst_gpgpu_n),
    .w_valid_i (s_axi_arvalid),
    .w_ready_o (ar_w_ready),
    .w_data_i  (ar_wr_data),
    .clk_r_i   (clk_mem),
    .rst_r_ni  (rst_mem_n),
    .r_valid_o (ar_r_valid),
    .r_ready_i (m_axi_arready),
    .r_data_o  (ar_rd_data)
  );

  assign s_axi_arready  = !ar_full;
  assign m_axi_arvalid  = !ar_empty;
  assign m_axi_arid     = ar_rd_data[84:77];
  assign m_axi_araddr   = ar_rd_data[76:13];
  assign m_axi_arlen    = ar_rd_data[12:5];
  assign m_axi_arsize   = ar_rd_data[4:2];
  assign m_axi_arburst  = ar_rd_data[1:0];

  // -----------------------------------------------------------------------
  // R FIFO (mem->gpgpu) — R_W=1060: ID8+DATA1024+RESP2+LAST1+pad25
  // CBB port mapping: w_valid_i=rvalid, w_ready_o=>!r_full, r_ready_i=rready, r_valid_o=>!r_empty
  // -----------------------------------------------------------------------
  wire [R_W-1:0]  r_wr_data = {{25{1'b0}}, m_axi_rlast, m_axi_rresp,
                                 m_axi_rdata, m_axi_rid};
  wire            r_full, r_empty;
  wire [R_W-1:0]  r_rd_data;
  wire            r_w_ready, r_r_valid;
  assign r_full  = !r_w_ready;
  assign r_empty = !r_r_valid;

  cbb_async_fifo_gray #(.Width(R_W), .Depth(32), .SyncStages(2)) u_r_fifo (
    .clk_w_i   (clk_mem),
    .rst_w_ni  (rst_mem_n),
    .w_valid_i (m_axi_rvalid),
    .w_ready_o (r_w_ready),
    .w_data_i  (r_wr_data),
    .clk_r_i   (clk_gpgpu),
    .rst_r_ni  (rst_gpgpu_n),
    .r_valid_o (r_r_valid),
    .r_ready_i (s_axi_rready),
    .r_data_o  (r_rd_data)
  );

  assign m_axi_rready  = !r_full;
  assign s_axi_rvalid  = !r_empty;
  assign s_axi_rid     = r_rd_data[7:0];
  assign s_axi_rdata   = r_rd_data[1031:8];
  assign s_axi_rresp   = r_rd_data[1033:1032];
  assign s_axi_rlast   = r_rd_data[1034];

  // -----------------------------------------------------------------------
  // Epoch counter (clk_gpgpu domain)
  // drain_count: width 6, compare >=32 (counter-bug rule: [5:0] >= 6'd32)
  // -----------------------------------------------------------------------
  reg [7:0]  epoch_cnt_gpgpu;
  reg [5:0]  epoch_drain_count;
  reg        draining;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      epoch_cnt_gpgpu   <= 8'd0;
      epoch_drain_count <= 6'd0;
      draining          <= 1'b0;
    end else begin
      if (epoch_reset && !draining) begin
        draining          <= 1'b1;
        epoch_drain_count <= 6'd0;
      end
      if (draining) begin
        epoch_drain_count <= epoch_drain_count + 6'd1;
        // Counter-bug rule: [5:0] >= 6'd32; threshold reachable since width=6 > log2(32)=5
        if (epoch_drain_count >= 6'd32) begin
          epoch_cnt_gpgpu   <= epoch_cnt_gpgpu + 8'd1;
          epoch_drain_count <= 6'd0;
          draining          <= 1'b0;
        end
      end
    end
  end

  // Sync epoch_id to clk_mem (quasi-static; 2-FF sync safe per CDC-19 pattern)
  reg [7:0] epoch_mem_sync0, epoch_mem_sync1;
  always_ff @(posedge clk_mem or negedge rst_mem_n) begin
    if (!rst_mem_n) begin epoch_mem_sync0 <= 8'd0; epoch_mem_sync1 <= 8'd0; end
    else begin
      epoch_mem_sync0 <= epoch_cnt_gpgpu;
      epoch_mem_sync1 <= epoch_mem_sync0;
    end
  end
  assign epoch_id = epoch_mem_sync1;

endmodule
`default_nettype wire
