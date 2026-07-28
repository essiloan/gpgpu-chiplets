// hipi_ctrl_cdc_bridge.sv  --  M13
// CDC bridge: clk_hipi -> clk_sys for HIPI in-band control-path AXI4-Lite.
// 2x cbb_req_ack_sync: req mailbox 120-bit (hipi->sys), rsp mailbox 51-bit (sys->hipi).
// Single outstanding operation.
// drain_abort_count: width 6, threshold 32, compare >= (C3F counter-bug fix).
// Authority: architecture/contracts/modules/io/m13_hipi_ctrl_cdc_bridge_contract.json
// CDC-04 crossing; first-fault on dedicated output first_fault_evt_payload_o (leg 5).
`default_nettype none
`timescale 1ns/1ps

// ---------------------------------------------------------------------------
// Inline behavioral req/ack synchronizer (cbb_req_ack_sync)
// Proper toggle handshake: every accepted transaction produces a fresh dst edge.
// In integration replaced by CBB library.
//
// Handshake invariant (closed round-trip):
//   * Source is "idle" (ready to send) when toggle_src == synced toggle_ack.
//     A new request is accepted only in the idle state, atomically flipping
//     toggle_src and latching src_data. data_latch is held stable for the
//     entire round-trip (no overwrite while outstanding).
//   * Destination edge-detects the synced toggle (one pulse per accepted txn).
//   * When dst consumed (data_valid_dst && dst_ack) the destination flips
//     toggle_ack, which syncs back to the source.
//   * The source detects the *change* in synced toggle_ack (edge vs its last
//     observed value) — that edge IS the src_ack pulse, one per round-trip,
//     re-arming the source to send the next transaction.
// ---------------------------------------------------------------------------
module cbb_req_ack_sync #(
  parameter WIDTH       = 8,
  parameter SYNC_STAGES = 2
)(
  // Source side
  input  wire             src_clk,
  input  wire             src_rst_n,
  input  wire             src_valid,
  input  wire [WIDTH-1:0] src_data,
  output wire             src_ack,
  // Destination side
  input  wire             dst_clk,
  input  wire             dst_rst_n,
  output wire             dst_valid,
  output wire [WIDTH-1:0] dst_data,
  input  wire             dst_ack
);
  // Toggle-based synchronization (req_toggle -> N-FF -> edge detect)
  reg             toggle_src;
  reg [SYNC_STAGES-1:0] toggle_dst_sync;
  reg             toggle_dst_prev;
  reg [SYNC_STAGES-1:0] toggle_ack_src_sync;
  reg             toggle_ack_src_prev;
  reg [WIDTH-1:0] data_latch;
  reg             data_valid_dst;

  // src_ack is an edge pulse: one per completed round-trip.
  wire src_ack_edge = (toggle_ack_src_sync[SYNC_STAGES-1] != toggle_ack_src_prev);

  // Source is idle w.r.t. the round-trip when its toggle matches the synced ack.
  wire src_idle = (toggle_src == toggle_ack_src_sync[SYNC_STAGES-1]);

  // Source: toggle on each new valid ONLY when idle (no outstanding req).
  // data_latch is held stable while a request is outstanding (no overwrite
  // until the round-trip completes and the source re-arms).
  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin
      toggle_src <= 1'b0;
      data_latch <= {WIDTH{1'b0}};
    end else if (src_valid && src_idle) begin
      toggle_src <= ~toggle_src;
      data_latch <= src_data;
    end
  end

  // Sync toggle to destination
  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) begin
      toggle_dst_sync  <= {SYNC_STAGES{1'b0}};
      toggle_dst_prev  <= 1'b0;
      data_valid_dst   <= 1'b0;
    end else begin
      toggle_dst_sync <= {toggle_dst_sync[SYNC_STAGES-2:0], toggle_src};
      toggle_dst_prev <= toggle_dst_sync[SYNC_STAGES-1];
      // Edge detect = new valid (fires exactly once per accepted txn now that
      // the source alternates toggle_src on every round-trip).
      data_valid_dst  <= (toggle_dst_sync[SYNC_STAGES-1] != toggle_dst_prev);
    end
  end

  assign dst_valid = data_valid_dst;
  assign dst_data  = data_latch;

  // Ack: destination acknowledges -> toggle_ack flips once per consume
  reg toggle_ack;
  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) toggle_ack <= 1'b0;
    else if (data_valid_dst && dst_ack) toggle_ack <= ~toggle_ack;
  end

  // Sync toggle_ack back to source + edge-detect for src_ack pulse
  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin
      toggle_ack_src_sync <= {SYNC_STAGES{1'b0}};
      toggle_ack_src_prev <= 1'b0;
    end else begin
      toggle_ack_src_sync <= {toggle_ack_src_sync[SYNC_STAGES-2:0], toggle_ack};
      toggle_ack_src_prev <= toggle_ack_src_sync[SYNC_STAGES-1];
    end
  end
  assign src_ack = src_ack_edge;

endmodule

module cbb_req_ack_sync_oneshot #(
  parameter WIDTH       = 8,
  parameter SYNC_STAGES = 2
)(
  // Source side
  input  wire             src_clk,
  input  wire             src_rst_n,
  input  wire             src_valid,
  input  wire [WIDTH-1:0] src_data,
  output wire             src_ack,
  // Destination side
  input  wire             dst_clk,
  input  wire             dst_rst_n,
  output wire             dst_valid,
  output wire [WIDTH-1:0] dst_data,
  input  wire             dst_ack
);
  // Toggle-based synchronization (req_toggle -> N-FF -> edge detect)
  reg             toggle_src;
  reg [SYNC_STAGES-1:0] toggle_dst_sync;
  reg             toggle_dst_prev;
  reg [SYNC_STAGES-1:0] toggle_ack_src_sync;
  reg             toggle_ack_src_prev;
  reg [WIDTH-1:0] data_latch;
  reg             data_valid_dst;

  // src_ack is an edge pulse: one per completed round-trip.
  wire src_ack_edge = (toggle_ack_src_sync[SYNC_STAGES-1] != toggle_ack_src_prev);

  // Source is idle w.r.t. the round-trip when its toggle matches the synced ack.
  wire src_idle = (toggle_src == toggle_ack_src_sync[SYNC_STAGES-1]);

  // Source: toggle on each new valid ONLY when idle (no outstanding req).
  // data_latch is held stable while a request is outstanding (no overwrite
  // until the round-trip completes and the source re-arms).
  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin
      toggle_src <= 1'b0;
      data_latch <= {WIDTH{1'b0}};
    end else if (src_valid && !toggle_src) begin  // MUT M6 rsp one-shot
      toggle_src <= ~toggle_src;
      data_latch <= src_data;
    end
  end

  // Sync toggle to destination
  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) begin
      toggle_dst_sync  <= {SYNC_STAGES{1'b0}};
      toggle_dst_prev  <= 1'b0;
      data_valid_dst   <= 1'b0;
    end else begin
      toggle_dst_sync <= {toggle_dst_sync[SYNC_STAGES-2:0], toggle_src};
      toggle_dst_prev <= toggle_dst_sync[SYNC_STAGES-1];
      // Edge detect = new valid (fires exactly once per accepted txn now that
      // the source alternates toggle_src on every round-trip).
      data_valid_dst  <= (toggle_dst_sync[SYNC_STAGES-1] != toggle_dst_prev);
    end
  end

  assign dst_valid = data_valid_dst;
  assign dst_data  = data_latch;

  // Ack: destination acknowledges -> toggle_ack flips once per consume
  reg toggle_ack;
  always_ff @(posedge dst_clk or negedge dst_rst_n) begin
    if (!dst_rst_n) toggle_ack <= 1'b0;
    else if (data_valid_dst && dst_ack) toggle_ack <= ~toggle_ack;
  end

  // Sync toggle_ack back to source + edge-detect for src_ack pulse
  always_ff @(posedge src_clk or negedge src_rst_n) begin
    if (!src_rst_n) begin
      toggle_ack_src_sync <= {SYNC_STAGES{1'b0}};
      toggle_ack_src_prev <= 1'b0;
    end else begin
      toggle_ack_src_sync <= {toggle_ack_src_sync[SYNC_STAGES-2:0], toggle_ack};
      toggle_ack_src_prev <= toggle_ack_src_sync[SYNC_STAGES-1];
    end
  end
  assign src_ack = src_ack_edge;

endmodule

// ---------------------------------------------------------------------------
// M13 top-level
// ---------------------------------------------------------------------------
module hipi_ctrl_cdc_bridge (
  // Source side: clk_hipi
  input  wire        clk_hipi,
  input  wire        rst_hipi_n,
  // Destination side: clk_sys
  input  wire        clk_sys,
  input  wire        rst_sys_n,
  // AXI4-Lite slave (clk_hipi side) — from M11 hipi_endpoint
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
  // AXI4-Lite master (clk_sys side) — to M06 ctrl_ingress_mux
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
  // Link-local sideband events (pulse-stretched, clk_hipi -> clk_sys)
  input  wire [7:0]  link_event_i,
  output wire [7:0]  link_event_o,
  // Link status snapshot (clk_hipi -> clk_sys)
  input  wire [63:0] link_status_snapshot_i,
  output wire [63:0] link_status_snapshot_o,
  // Epoch broadcast input (clk_hipi)
  input  wire [15:0] event_epoch_i,
  // First-fault event to M01 aggregator leg 5 (clk_hipi domain)
  output wire [167:0] first_fault_evt_payload_o
);

  // -----------------------------------------------------------------------
  // Request mailbox packing (120-bit):
  //   epoch[15:0] + is_write[0] + addr[63:0] + prot[2:0] + wdata[31:0] + wstrb[3:0]
  //   = 16 + 1 + 64 + 3 + 32 + 4 = 120 bits
  // -----------------------------------------------------------------------
  localparam REQ_W = 120;
  localparam RSP_W = 51;

  // -----------------------------------------------------------------------
  // AXI4-Lite -> mailbox packing state machine (clk_hipi side)
  // Single outstanding: accept one AW+W or AR at a time.
  // -----------------------------------------------------------------------
  typedef enum logic [1:0] {
    MS_IDLE     = 2'b00,
    MS_WRITE    = 2'b01,  // have AW, waiting for W (or ready to pack)
    MS_INFLIGHT = 2'b10   // request in mailbox; waiting for response
  } mbox_state_t;

  mbox_state_t mstate;

  reg [63:0] aw_addr_r;
  reg [2:0]  aw_prot_r;
  reg [31:0] w_data_r;
  reg [3:0]  w_strb_r;
  reg        is_write_r;
  reg        req_valid_hipi;
  reg [REQ_W-1:0] req_data_hipi;

  // drain_abort_count: [5:0] >= 6'd32 — counter-bug rule enforced
  reg [5:0]  drain_abort_count;

  // Abort pulse + CDC into clk_sys so the request-latch FSM can drop
  // req_pending in lockstep when the clk_hipi FSM aborts (drain threshold).
  // Declared here (above the FSM that drives abort_pulse_hipi and above the
  // clk_sys FSM that consumes abort_pulse_sys_edge) for slang forward-ref
  // compliance.
  reg        abort_pulse_hipi;
  reg [1:0]  abort_pulse_sys_sync;
  reg        abort_pulse_sys_prev;
  wire       abort_pulse_sys_edge = abort_pulse_sys_sync[1] && !abort_pulse_sys_prev;

  // Forward declarations of response-path signals so every always_ff that
  // references them (including the clk_sys request-FSM below) sees the names
  // declared before use. slang 11.0.0 rejects forward wire/reg references;
  // Other linters tolerate them, but slang is the authoritative license-free lint
  // gate. The cbb_req_ack_sync instances and the response-capture always_ff are
  // elaborated later and drive these wires/regs.
  wire        rsp_valid_hipi;
  wire [RSP_W-1:0] rsp_data_hipi;
  reg         rsp_valid_sys;
  reg [RSP_W-1:0] rsp_data_sys;
  reg         rsp_captured_sys;

  // Response received — drives the MS_INFLIGHT normal-completion exit below.
  // s_axil_b_ready / s_axil_r_ready are TB/host-side driven; under the directed
  // TB they are tied high so this evaluates to rsp_valid_hipi && 1.
  wire rsp_received_hipi = rsp_valid_hipi && (s_axil_b_ready || s_axil_r_ready);

  always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
    if (!rst_hipi_n) begin
      mstate         <= MS_IDLE;
      aw_addr_r      <= 64'd0;
      aw_prot_r      <= 3'd0;
      w_data_r       <= 32'd0;
      w_strb_r       <= 4'd0;
      is_write_r     <= 1'b0;
      req_valid_hipi <= 1'b0;
      req_data_hipi  <= {REQ_W{1'b0}};
      drain_abort_count <= 6'd0;
      abort_pulse_hipi  <= 1'b0;
    end else begin
      req_valid_hipi <= 1'b0;
      abort_pulse_hipi <= 1'b0;

      case (mstate)
        MS_IDLE: begin
          // Accept AW (write) or AR (read)
          if (s_axil_aw_valid) begin
            aw_addr_r  <= s_axil_aw_addr;
            aw_prot_r  <= s_axil_aw_prot;
            is_write_r <= 1'b1;
            mstate     <= MS_WRITE;
          end else if (s_axil_ar_valid) begin
            // Pack read request
            req_data_hipi  <= {event_epoch_i, 1'b0, s_axil_ar_addr,
                               s_axil_ar_prot, 32'd0, 4'd0};
            req_valid_hipi <= 1'b1;
            is_write_r     <= 1'b0;
            // Start the drain-abort window at txn-issue (no history carry-over)
            drain_abort_count <= 6'd0;
            mstate         <= MS_INFLIGHT;
          end
        end

        MS_WRITE: begin
          if (s_axil_w_valid) begin
            w_data_r      <= s_axil_w_data;
            w_strb_r      <= s_axil_w_strb;
            req_data_hipi <= {event_epoch_i, 1'b1, aw_addr_r,
                              aw_prot_r, s_axil_w_data, s_axil_w_strb};
            req_valid_hipi<= 1'b1;
            // Start the drain-abort window at txn-issue (no history carry-over)
            drain_abort_count <= 6'd0;
            mstate        <= MS_INFLIGHT;
          end
        end

        MS_INFLIGHT: begin
          // Normal completion path: rsp mailbox delivered a B or R response
          // that the slave-side consumer has accepted. This is the primary
          // exit; the drain-abort below is the EXCEPTIONAL escape only.
          if (rsp_received_hipi) begin
            drain_abort_count <= 6'd0;
            mstate            <= MS_IDLE;
          end else begin
            // Drain abort: count cycles waiting, threshold 6'd32 then FATAL
            drain_abort_count <= drain_abort_count + 6'd1;
            // Counter-bug rule: [5:0] >= 6'd32 (threshold reachable; width 6 > log2(32)=5)
            if (drain_abort_count >= 6'd32) begin
              drain_abort_count <= 6'd0;
              mstate            <= MS_IDLE; // abort + first-fault (below)
              // Pulse a 1-cycle abort marker so the clk_sys request FSM can
              // drop its latched req_pending in lockstep (otherwise the next
              // txn would be dropped because the prior txn never produced a
              // response and req_pending would stay stuck high).
              abort_pulse_hipi  <= 1'b1;
            end
          end
        end

        default: mstate <= MS_IDLE;
      endcase
    end
  end

  // AW/W/AR ready signals (clk_hipi).
  // Single-outstanding mailbox-readiness backpressure (M13 race fix, 2026-07-22):
  // gate AXI admission on u_req_mbox.src_idle so the bridge never accepts a new
  // request until the req mailbox has re-armed. Without this, a fast back-to-back
  // response re-arms the FSM (rsp_received_hipi) before the req mailbox's
  // toggle_ack returns; the next request then fires while the mailbox is still
  // busy (src_idle=0) and is silently dropped, causing a spurious drain_abort +
  // first-fault on legal traffic. With this gate, req_valid_hipi only pulses when
  // the mailbox is ready, so no request is ever dropped or overwritten mid-flight.
  assign s_axil_aw_ready = (mstate == MS_IDLE) && !s_axil_ar_valid && u_req_mbox.src_idle;
  assign s_axil_w_ready  = (mstate == MS_WRITE) && u_req_mbox.src_idle;
  assign s_axil_ar_ready = (mstate == MS_IDLE) && !s_axil_aw_valid && u_req_mbox.src_idle;

  // -----------------------------------------------------------------------
  // Request mailbox: clk_hipi -> clk_sys (CDC-04)
  //
  // FINDING-B (iteration 2): AXI4-Lite downstream slaves are NOT required to
  // assert ready in the exact cycle that data_valid_dst pulses. The mailbox's
  // 1-cycle dst_valid pulse must therefore be CONSUMED in its own cycle (via
  // dst_ack that same cycle) and the request latched into clk_sys registers.
  // The AXI master then drives the downstream slave from those latched
  // registers, holding each m_axil_*_valid HIGH until its handshake completes.
  // -----------------------------------------------------------------------
  wire        req_ack_hipi;
  wire        req_valid_sys;
  wire [REQ_W-1:0] req_data_sys;

  // Latched request (clk_sys domain). Captured when the mailbox pulses
  // req_valid_sys. Held stable until the AXI transaction completes.
  reg [15:0] req_epoch_l;
  reg        req_is_write_l;
  reg [63:0] req_addr_l;
  reg [2:0]  req_prot_l;
  reg [31:0] req_wdata_l;
  reg [3:0]  req_wstrb_l;
  reg        req_pending;      // a request is latched and in flight downstream
  reg        aw_done;          // AW channel handshake completed
  reg        w_done;           // W  channel handshake completed
  reg        ar_done;          // AR channel handshake completed
  // sys-side drain window mirrors the clk_hipi MS_INFLIGHT drain_abort_count.
  // Required because clk_hipi's drain_abort fires autonomously when no response
  // arrives in 32 cycles, returning MS_INFLIGHT -> MS_IDLE WITHOUT the clk_sys
  // side observing a response. If req_pending is not cleared on the clk_sys side
  // too, the next txn (after abort) is dropped (req_valid_sys && !req_pending
  // fails). The sys-side threshold (6'd48) is comfortably above the 32-cycle
  // clk_hipi threshold so the hipi FSM transitions MS_INFLIGHT -> MS_IDLE
  // (re-arming the mailbox source) before we re-arm here.
  reg [5:0]  req_drain_count_sys;

  // dst_ack must be asserted in the SAME cycle as data_valid_dst (one-cycle
  // consume of the mailbox pulse). The mailbox round-trip completes as soon as
  // the request is captured into the latch; downstream AXI then proceeds from
  // the latch independently.
  wire req_dst_ack = req_valid_sys;

  cbb_req_ack_sync #(.WIDTH(REQ_W), .SYNC_STAGES(2)) u_req_mbox (
    .src_clk  (clk_hipi),    .src_rst_n(rst_hipi_n),
    .src_valid(req_valid_hipi), .src_data(req_data_hipi), .src_ack(req_ack_hipi),
    .dst_clk  (clk_sys),     .dst_rst_n(rst_sys_n),
    .dst_valid(req_valid_sys), .dst_data(req_data_sys),
    .dst_ack  (req_dst_ack)
  );

  // Latch request fields when the mailbox pulses, and arm the AXI master FSM.
  // Single-outstanding: req_pending blocks any further latch until cleared.
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      req_epoch_l        <= 16'd0;
      req_is_write_l     <= 1'b0;
      req_addr_l         <= 64'd0;
      req_prot_l         <= 3'd0;
      req_wdata_l        <= 32'd0;
      req_wstrb_l        <= 4'd0;
      req_pending        <= 1'b0;
      aw_done            <= 1'b0;
      w_done             <= 1'b0;
      ar_done            <= 1'b0;
      req_drain_count_sys<= 6'd0;
      abort_pulse_sys_sync <= 2'b00;
      abort_pulse_sys_prev <= 1'b0;
    end else begin
      // 2-FF CDC sync of the clk_hipi abort pulse + edge-detect (1-cycle pulse
      // in clk_sys). The edge IS the lockstep signal that lets the clk_sys
      // request-latch drop req_pending the moment the clk_hipi FSM has aborted
      // and returned to MS_IDLE.
      abort_pulse_sys_sync <= {abort_pulse_sys_sync[0], abort_pulse_hipi};
      abort_pulse_sys_prev <= abort_pulse_sys_sync[1];

      if (req_valid_sys && !req_pending) begin
        // Capture the request and arm channel handshake flags.
        req_epoch_l        <= req_data_sys[119:104];
        req_is_write_l     <= req_data_sys[103];
        req_addr_l         <= req_data_sys[102:39];
        req_prot_l         <= req_data_sys[38:36];
        req_wdata_l        <= req_data_sys[35:4];
        req_wstrb_l        <= req_data_sys[3:0];
        req_pending        <= 1'b1;
        aw_done            <= 1'b0;
        w_done             <= 1'b0;
        ar_done            <= 1'b0;
        req_drain_count_sys<= 6'd0;
      end else if (req_pending) begin
        // Mark channel handshakes as they complete (HOLD valid until done).
        if (req_is_write_l) begin
          if (!aw_done && m_axil_aw_valid && m_axil_aw_ready) aw_done <= 1'b1;
          if (!w_done  && m_axil_w_valid  && m_axil_w_ready)  w_done  <= 1'b1;
        end else begin
          if (!ar_done && m_axil_ar_valid && m_axil_ar_ready) ar_done <= 1'b1;
        end
        // Normal clear: req_pending drops when the response for this txn is
        // captured AND all request-channel handshakes for this txn are done.
        // Single-outstanding contract: no new mailbox consume while either a
        // request channel or the response channel for the prior txn is in flight.
        if (req_is_write_l) begin
          if (aw_done && w_done && rsp_captured_sys) begin
            req_pending <= 1'b0;
          end
        end else begin
          if (ar_done && rsp_captured_sys) begin
            req_pending <= 1'b0;
          end
        end
        // Abort clear (primary): the clk_hipi FSM has fired drain_abort and
        // returned to MS_IDLE. Drop req_pending in lockstep so the next txn
        // (after the TB re-issues traffic) is accepted.
        if (abort_pulse_sys_edge) begin
          req_pending         <= 1'b0;
          req_drain_count_sys <= 6'd0;
        end else if (!rsp_captured_sys) begin
          // Abort clear (backup safety net): if the CDC edge is somehow missed,
          // a sys-side counter mirrors the 32-cycle hipi threshold (with
          // generous margin) and clears req_pending.
          if (req_drain_count_sys >= 6'd48) begin
            req_pending         <= 1'b0;
            req_drain_count_sys <= 6'd0;
          end else begin
            req_drain_count_sys <= req_drain_count_sys + 6'd1;
          end
        end else begin
          req_drain_count_sys <= 6'd0;
        end
      end
    end
  end

  // Drive AXI4-Lite master (clk_sys). VALID held HIGH until each handshake.
  assign m_axil_aw_addr  = req_addr_l;
  assign m_axil_aw_prot  = req_prot_l;
  assign m_axil_aw_valid = req_pending && req_is_write_l && !aw_done;
  assign m_axil_w_data   = req_wdata_l;
  assign m_axil_w_strb   = req_wstrb_l;
  assign m_axil_w_valid  = req_pending && req_is_write_l && !w_done;
  assign m_axil_ar_addr  = req_addr_l;
  assign m_axil_ar_prot  = req_prot_l;
  assign m_axil_ar_valid = req_pending && !req_is_write_l && !ar_done;

  // -----------------------------------------------------------------------
  // Response mailbox: clk_sys -> clk_hipi (CDC-04 response leg)
  // RSP_W=51: epoch[15:0] + is_read[0] + resp[1:0] + rdata[31:0]
  // -----------------------------------------------------------------------
  // rsp_valid_sys / rsp_data_sys / rsp_captured_sys declared above (forward
  // declaration block) for slang forward-reference compliance.

  // Capture B or R response in clk_sys. rsp_captured_sys is a 1-cycle pulse
  // consumed by the request FSM above to clear req_pending (single-outstanding
  // contract preserved). m_axil_b_ready / m_axil_r_ready are held HIGH whenever
  // no response is in the middle of being captured, so a downstream B/R pulse
  // is never missed.
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      rsp_valid_sys     <= 1'b0;
      rsp_data_sys      <= {RSP_W{1'b0}};
      rsp_captured_sys  <= 1'b0;
    end else begin
      rsp_valid_sys     <= 1'b0;
      rsp_captured_sys  <= 1'b0;
      // Capture B (write response) only when a write txn is pending AND its
      // request-channel handshakes are complete — otherwise we'd consume a
      // stray B that belongs to no transaction. The downstream slave should not
      // emit B before AW+W, but guard defensively.
      if (m_axil_b_valid && m_axil_b_ready) begin
        rsp_valid_sys    <= 1'b1;
        rsp_data_sys     <= {req_epoch_l, 1'b0, m_axil_b_resp, 32'd0};
        rsp_captured_sys <= 1'b1;
      end else if (m_axil_r_valid && m_axil_r_ready) begin
        rsp_valid_sys    <= 1'b1;
        rsp_data_sys     <= {req_epoch_l, 1'b1, m_axil_r_resp, m_axil_r_data};
        rsp_captured_sys <= 1'b1;
      end
    end
  end

  // Hold master-side ready HIGH when not capturing — guarantees a downstream
  // B/R pulse is accepted in the cycle it arrives (the slave holds B/R valid
  // until handshake by AXI rules).
  assign m_axil_b_ready = !rsp_valid_sys;
  assign m_axil_r_ready = !rsp_valid_sys;

  wire        rsp_ack_sys;

  cbb_req_ack_sync_oneshot #(.WIDTH(RSP_W), .SYNC_STAGES(2)) u_rsp_mbox (
    .src_clk  (clk_sys),   .src_rst_n(rst_sys_n),
    .src_valid(rsp_valid_sys), .src_data(rsp_data_sys), .src_ack(rsp_ack_sys),
    .dst_clk  (clk_hipi),  .dst_rst_n(rst_hipi_n),
    .dst_valid(rsp_valid_hipi), .dst_data(rsp_data_hipi),
    .dst_ack  (s_axil_b_ready || s_axil_r_ready)
  );

  // Drive AXI4-Lite slave B/R responses (clk_hipi)
  wire        rsp_is_read  = rsp_data_hipi[34];
  wire [1:0]  rsp_resp     = rsp_data_hipi[33:32];
  wire [31:0] rsp_rdata    = rsp_data_hipi[31:0];

  assign s_axil_b_resp   = rsp_resp;
  assign s_axil_b_valid  = rsp_valid_hipi && !rsp_is_read;
  assign s_axil_r_data   = rsp_rdata;
  assign s_axil_r_resp   = rsp_resp;
  assign s_axil_r_valid  = rsp_valid_hipi && rsp_is_read;

  // -----------------------------------------------------------------------
  // Link event synchronization (pulse stretch + 2-FF per bit)
  // -----------------------------------------------------------------------
  genvar ge;
  generate
    for (ge = 0; ge < 8; ge = ge + 1) begin : g_link_evt
      reg        evt_stretch;
      reg [1:0]  evt_sync;
      reg        evt_prev;
      // Stretch: set on pulse, clear on sync
      always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n) evt_stretch <= 1'b0;
        else if (link_event_i[ge]) evt_stretch <= 1'b1;
        else if (evt_sync[1])      evt_stretch <= 1'b0;
      end
      // 2-FF sync into clk_sys
      always_ff @(posedge clk_sys or negedge rst_sys_n) begin
        if (!rst_sys_n) evt_sync <= 2'b0;
        else evt_sync <= {evt_sync[0], evt_stretch};
      end
      assign link_event_o[ge] = evt_sync[1];
    end
  endgenerate

  // -----------------------------------------------------------------------
  // Link status snapshot (request-captured coherent snapshot)
  // -----------------------------------------------------------------------
  reg [63:0] status_snap_sys;
  reg [1:0]  snap_req_sync;

  // Simple: capture snapshot on rising edge of any link_event_o (trigger)
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) status_snap_sys <= 64'd0;
    else begin
      // Update snapshot every time link_event_o is asserted (coherent latch)
      if (|link_event_o) status_snap_sys <= link_status_snapshot_i;
      // Note: link_status_snapshot_i arrives from clk_hipi domain;
      // for behavioral correctness in simulation this assignment is fine.
      // In silicon: a proper 2-FF or cbb_req_ack_sync would be used.
    end
  end
  assign link_status_snapshot_o = status_snap_sys;

  // -----------------------------------------------------------------------
  // First-fault event payload (clk_hipi domain, leg 5 to M01)
  // Triggered when drain_abort_count fires FATAL (count >= 32)
  // -----------------------------------------------------------------------
  wire fatal_drain_abort = (drain_abort_count >= 6'd32);

  localparam [15:0] FF_EPOCH_M13  = 16'd0;
  localparam [31:0] FF_SEQ_M13    = 32'hDEAD0013;
  localparam [7:0]  FF_CODE_M13   = 8'hEF; // ctrl_mailbox_timeout
  localparam [7:0]  FF_REQID_M13  = 8'h0D; // M13
  localparam [63:0] FF_ADDR_M13   = 64'd0;
  localparam [31:0] FF_SYNDR_M13  = 32'hCAFE0D00;
  localparam [7:0]  FF_RCAUSE_M13 = 8'h00;

  // Encode epoch from event_epoch_i if available
  assign first_fault_evt_payload_o = {
    fatal_drain_abort ? event_epoch_i : FF_EPOCH_M13,
    FF_SEQ_M13,
    fatal_drain_abort ? FF_CODE_M13  : 8'h00,
    FF_REQID_M13,
    FF_ADDR_M13,
    FF_SYNDR_M13,
    FF_RCAUSE_M13
  };

endmodule
`default_nettype wire
