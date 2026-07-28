// MUTATION: M6 — re-introduce one-shot specifically in the RSP mailbox path.
// A dedicated `cbb_req_ack_sync_oneshot` module (with the original `!toggle_src`
// guard) is used for u_rsp_mbox only; u_req_mbox stays fixed. So writes/reads
// can be issued indefinitely but only the FIRST B/R response ever returns to
// clk_hipi — the second response is silently lost, MS_INFLIGHT never exits
// normally on the 2nd txn, drain_abort fires.
// Expected detection: S1_txn2_completed=0 (or S1_txn_completed < 2),
//   S1_b_pulses_observed + S1_r_pulses_observed < 120, A_normal_inflight_exit=0
//   on 2nd+ inflight, drain_abort fires under normal traffic.
`default_nettype none
`timescale 1ns/1ps

// Fixed module (used for u_req_mbox)
module cbb_req_ack_sync #(
  parameter WIDTH       = 8,
  parameter SYNC_STAGES = 2
)(
  input  wire             src_clk,
  input  wire             src_rst_n,
  input  wire             src_valid,
  input  wire [WIDTH-1:0] src_data,
  output wire             src_ack,
  input  wire             dst_clk,
  input  wire             dst_rst_n,
  output wire             dst_valid,
  output wire [WIDTH-1:0] dst_data,
  input  wire             dst_ack
);
  reg             toggle_src;
  reg [SYNC_STAGES-1:0] toggle_dst_sync;
  reg             toggle_dst_prev;
  reg [SYNC_STAGES-1:0] toggle_ack_src_sync;
  reg             toggle_ack_src_prev;
  reg [WIDTH-1:0] data_latch;
  reg             data_valid_dst;
  wire src_ack_edge = (toggle_ack_src_sync[SYNC_STAGES-1] != toggle_ack_src_prev);
  wire src_idle = (toggle_src == toggle_ack_src_sync[SYNC_STAGES-1]);
  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin toggle_src <= 0; data_latch <= 0; end
    else if (src_valid && src_idle) begin toggle_src <= ~toggle_src; data_latch <= src_data; end
  end
  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) begin
      toggle_dst_sync <= 0; toggle_dst_prev <= 0; data_valid_dst <= 0;
    end else begin
      toggle_dst_sync <= {toggle_dst_sync[SYNC_STAGES-2:0], toggle_src};
      toggle_dst_prev <= toggle_dst_sync[SYNC_STAGES-1];
      data_valid_dst  <= (toggle_dst_sync[SYNC_STAGES-1] != toggle_dst_prev);
    end
  end
  assign dst_valid = data_valid_dst;
  assign dst_data  = data_latch;
  reg toggle_ack;
  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) toggle_ack <= 0;
    else if (data_valid_dst && dst_ack) toggle_ack <= ~toggle_ack;
  end
  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin toggle_ack_src_sync <= 0; toggle_ack_src_prev <= 0; end
    else begin
      toggle_ack_src_sync <= {toggle_ack_src_sync[SYNC_STAGES-2:0], toggle_ack};
      toggle_ack_src_prev <= toggle_ack_src_sync[SYNC_STAGES-1];
    end
  end
  assign src_ack = src_ack_edge;
endmodule

// MUTANT module: original one-shot behaviour (used for u_rsp_mbox only).
module cbb_req_ack_sync_oneshot #(
  parameter WIDTH       = 8,
  parameter SYNC_STAGES = 2
)(
  input  wire             src_clk,
  input  wire             src_rst_n,
  input  wire             src_valid,
  input  wire [WIDTH-1:0] src_data,
  output wire             src_ack,
  input  wire             dst_clk,
  input  wire             dst_rst_n,
  output wire             dst_valid,
  output wire [WIDTH-1:0] dst_data,
  input  wire             dst_ack
);
  reg             toggle_src;
  reg [SYNC_STAGES-1:0] toggle_dst_sync;
  reg             toggle_dst_prev;
  reg [SYNC_STAGES-1:0] toggle_ack_src_sync;
  reg             toggle_ack_src_prev;
  reg [WIDTH-1:0] data_latch;
  reg             data_valid_dst;
  wire src_ack_edge = (toggle_ack_src_sync[SYNC_STAGES-1] != toggle_ack_src_prev);
  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin toggle_src <= 0; data_latch <= 0; end
    // MUTATION: original one-shot guard `!toggle_src`.
    else if (src_valid && !toggle_src) begin toggle_src <= ~toggle_src; data_latch <= src_data; end
  end
  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) begin
      toggle_dst_sync <= 0; toggle_dst_prev <= 0; data_valid_dst <= 0;
    end else begin
      toggle_dst_sync <= {toggle_dst_sync[SYNC_STAGES-2:0], toggle_src};
      toggle_dst_prev <= toggle_dst_sync[SYNC_STAGES-1];
      data_valid_dst  <= (toggle_dst_sync[SYNC_STAGES-1] != toggle_dst_prev);
    end
  end
  assign dst_valid = data_valid_dst;
  assign dst_data  = data_latch;
  reg toggle_ack;
  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) toggle_ack <= 0;
    else if (data_valid_dst && dst_ack) toggle_ack <= ~toggle_ack;
  end
  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin toggle_ack_src_sync <= 0; toggle_ack_src_prev <= 0; end
    else begin
      toggle_ack_src_sync <= {toggle_ack_src_sync[SYNC_STAGES-2:0], toggle_ack};
      toggle_ack_src_prev <= toggle_ack_src_sync[SYNC_STAGES-1];
    end
  end
  assign src_ack = src_ack_edge;
endmodule

module hipi_ctrl_cdc_bridge (
  input  wire        clk_hipi,
  input  wire        rst_hipi_n,
  input  wire        clk_sys,
  input  wire        rst_sys_n,
  input  wire [63:0] s_axil_aw_addr,
  input  wire [2:0]  s_axil_aw_prot,
  input  wire        s_axil_aw_valid,
  output wire        s_axil_aw_ready,
  input  wire [31:0] s_axil_w_data,
  input  wire [3:0]  s_axil_w_strb,
  input  wire        s_axil_w_valid,
  output wire        s_axil_w_ready,
  output wire [1:0]  s_axil_b_resp,
  output wire        s_axil_b_valid,
  input  wire        s_axil_b_ready,
  input  wire [63:0] s_axil_ar_addr,
  input  wire [2:0]  s_axil_ar_prot,
  input  wire        s_axil_ar_valid,
  output wire        s_axil_ar_ready,
  output wire [31:0] s_axil_r_data,
  output wire [1:0]  s_axil_r_resp,
  output wire        s_axil_r_valid,
  input  wire        s_axil_r_ready,
  output wire [63:0] m_axil_aw_addr,
  output wire [2:0]  m_axil_aw_prot,
  output wire        m_axil_aw_valid,
  input  wire        m_axil_aw_ready,
  output wire [31:0] m_axil_w_data,
  output wire [3:0]  m_axil_w_strb,
  output wire        m_axil_w_valid,
  input  wire        m_axil_w_ready,
  input  wire [1:0]  m_axil_b_resp,
  input  wire        m_axil_b_valid,
  output wire        m_axil_b_ready,
  output wire [63:0] m_axil_ar_addr,
  output wire [2:0]  m_axil_ar_prot,
  output wire        m_axil_ar_valid,
  input  wire        m_axil_ar_ready,
  input  wire [31:0] m_axil_r_data,
  input  wire [1:0]  m_axil_r_resp,
  input  wire        m_axil_r_valid,
  output wire        m_axil_r_ready,
  input  wire [7:0]  link_event_i,
  output wire [7:0]  link_event_o,
  input  wire [63:0] link_status_snapshot_i,
  output wire [63:0] link_status_snapshot_o,
  input  wire [15:0] event_epoch_i,
  output wire [167:0] first_fault_evt_payload_o
);
  localparam REQ_W = 120; localparam RSP_W = 51;
  typedef enum logic [1:0] { MS_IDLE=2'b00, MS_WRITE=2'b01, MS_INFLIGHT=2'b10 } mbox_state_t;
  mbox_state_t mstate;
  reg [63:0] aw_addr_r; reg [2:0] aw_prot_r; reg [31:0] w_data_r;
  reg [3:0] w_strb_r; reg is_write_r; reg req_valid_hipi;
  reg [REQ_W-1:0] req_data_hipi; reg [5:0] drain_abort_count;
  wire rsp_received_hipi;
  always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
    if (!rst_hipi_n) begin
      mstate <= MS_IDLE; aw_addr_r <= 0; aw_prot_r <= 0; w_data_r <= 0;
      w_strb_r <= 0; is_write_r <= 0; req_valid_hipi <= 0;
      req_data_hipi <= 0; drain_abort_count <= 0;
    end else begin
      req_valid_hipi <= 0;
      case (mstate)
        MS_IDLE: begin
          if (s_axil_aw_valid) begin
            aw_addr_r <= s_axil_aw_addr; aw_prot_r <= s_axil_aw_prot;
            is_write_r <= 1; mstate <= MS_WRITE;
          end else if (s_axil_ar_valid) begin
            req_data_hipi <= {event_epoch_i, 1'b0, s_axil_ar_addr, s_axil_ar_prot, 32'd0, 4'd0};
            req_valid_hipi <= 1; is_write_r <= 0; drain_abort_count <= 0; mstate <= MS_INFLIGHT;
          end
        end
        MS_WRITE: begin
          if (s_axil_w_valid) begin
            w_data_r <= s_axil_w_data; w_strb_r <= s_axil_w_strb;
            req_data_hipi <= {event_epoch_i, 1'b1, aw_addr_r, aw_prot_r, s_axil_w_data, s_axil_w_strb};
            req_valid_hipi <= 1; drain_abort_count <= 0; mstate <= MS_INFLIGHT;
          end
        end
        MS_INFLIGHT: begin
          if (rsp_received_hipi) begin drain_abort_count <= 0; mstate <= MS_IDLE; end
          else begin
            drain_abort_count <= drain_abort_count + 1;
            if (drain_abort_count >= 6'd32) begin drain_abort_count <= 0; mstate <= MS_IDLE; end
          end
        end
        default: mstate <= MS_IDLE;
      endcase
    end
  end
  assign s_axil_aw_ready = (mstate == MS_IDLE) && !s_axil_ar_valid;
  assign s_axil_w_ready  = (mstate == MS_WRITE);
  assign s_axil_ar_ready = (mstate == MS_IDLE) && !s_axil_aw_valid;
  wire req_ack_hipi; wire req_valid_sys; wire [REQ_W-1:0] req_data_sys;
  cbb_req_ack_sync #(.WIDTH(REQ_W), .SYNC_STAGES(2)) u_req_mbox (
    .src_clk(clk_hipi), .src_rst_n(rst_hipi_n),
    .src_valid(req_valid_hipi), .src_data(req_data_hipi), .src_ack(req_ack_hipi),
    .dst_clk(clk_sys), .dst_rst_n(rst_sys_n),
    .dst_valid(req_valid_sys), .dst_data(req_data_sys),
    .dst_ack(m_axil_aw_ready || m_axil_ar_ready)
  );
  wire [15:0] req_epoch   = req_data_sys[119:104];
  wire        req_is_write= req_data_sys[103];
  wire [63:0] req_addr    = req_data_sys[102:39];
  wire [2:0]  req_prot    = req_data_sys[38:36];
  wire [31:0] req_wdata   = req_data_sys[35:4];
  wire [3:0]  req_wstrb   = req_data_sys[3:0];
  assign m_axil_aw_addr  = req_addr;
  assign m_axil_aw_prot  = req_prot;
  assign m_axil_aw_valid = req_valid_sys && req_is_write;
  assign m_axil_w_data   = req_wdata;
  assign m_axil_w_strb   = req_wstrb;
  assign m_axil_w_valid  = req_valid_sys && req_is_write;
  assign m_axil_ar_addr  = req_addr;
  assign m_axil_ar_prot  = req_prot;
  assign m_axil_ar_valid = req_valid_sys && !req_is_write;
  reg rsp_valid_sys; reg [RSP_W-1:0] rsp_data_sys;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin rsp_valid_sys <= 0; rsp_data_sys <= 0; end
    else begin
      rsp_valid_sys <= 0;
      if (m_axil_b_valid) begin
        rsp_valid_sys <= 1; rsp_data_sys <= {req_epoch, 1'b0, m_axil_b_resp, 32'd0};
      end else if (m_axil_r_valid) begin
        rsp_valid_sys <= 1; rsp_data_sys <= {req_epoch, 1'b1, m_axil_r_resp, m_axil_r_data};
      end
    end
  end
  assign m_axil_b_ready = !rsp_valid_sys;
  assign m_axil_r_ready = !rsp_valid_sys;
  wire rsp_ack_sys; wire rsp_valid_hipi; wire [RSP_W-1:0] rsp_data_hipi;
  // MUTATION: instantiate the oneshot variant for the response mailbox.
  cbb_req_ack_sync_oneshot #(.WIDTH(RSP_W), .SYNC_STAGES(2)) u_rsp_mbox (
    .src_clk(clk_sys), .src_rst_n(rst_sys_n),
    .src_valid(rsp_valid_sys), .src_data(rsp_data_sys), .src_ack(rsp_ack_sys),
    .dst_clk(clk_hipi), .dst_rst_n(rst_hipi_n),
    .dst_valid(rsp_valid_hipi), .dst_data(rsp_data_hipi),
    .dst_ack(s_axil_b_ready || s_axil_r_ready)
  );
  wire        rsp_is_read  = rsp_data_hipi[34];
  wire [1:0]  rsp_resp     = rsp_data_hipi[33:32];
  wire [31:0] rsp_rdata    = rsp_data_hipi[31:0];
  assign s_axil_b_resp   = rsp_resp;
  assign s_axil_b_valid  = rsp_valid_hipi && !rsp_is_read;
  assign s_axil_r_data   = rsp_rdata;
  assign s_axil_r_resp   = rsp_resp;
  assign s_axil_r_valid  = rsp_valid_hipi && rsp_is_read;
  assign rsp_received_hipi = rsp_valid_hipi && (s_axil_b_ready || s_axil_r_ready);
  genvar ge;
  generate
    for (ge = 0; ge < 8; ge = ge + 1) begin : g_link_evt
      reg evt_stretch; reg [1:0] evt_sync; reg evt_prev;
      always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n) evt_stretch <= 0;
        else if (link_event_i[ge]) evt_stretch <= 1;
        else if (evt_sync[1]) evt_stretch <= 0;
      end
      always_ff @(posedge clk_sys or negedge rst_sys_n) begin
        if (!rst_sys_n) evt_sync <= 0;
        else evt_sync <= {evt_sync[0], evt_stretch};
      end
      assign link_event_o[ge] = evt_sync[1];
    end
  endgenerate
  reg [63:0] status_snap_sys; reg [1:0] snap_req_sync;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) status_snap_sys <= 0;
    else if (|link_event_o) status_snap_sys <= link_status_snapshot_i;
  end
  assign link_status_snapshot_o = status_snap_sys;
  wire fatal_drain_abort = (drain_abort_count >= 6'd32);
  localparam [15:0] FF_EPOCH_M13 = 0; localparam [31:0] FF_SEQ_M13 = 32'hDEAD0013;
  localparam [7:0] FF_CODE_M13 = 8'hEF; localparam [7:0] FF_REQID_M13 = 8'h0D;
  localparam [63:0] FF_ADDR_M13 = 0; localparam [31:0] FF_SYNDR_M13 = 32'hCAFE0D00;
  localparam [7:0] FF_RCAUSE_M13 = 0;
  assign first_fault_evt_payload_o = {
    fatal_drain_abort ? event_epoch_i : FF_EPOCH_M13,
    FF_SEQ_M13,
    fatal_drain_abort ? FF_CODE_M13 : 8'h00,
    FF_REQID_M13, FF_ADDR_M13, FF_SYNDR_M13, FF_RCAUSE_M13
  };
endmodule
`default_nettype wire
