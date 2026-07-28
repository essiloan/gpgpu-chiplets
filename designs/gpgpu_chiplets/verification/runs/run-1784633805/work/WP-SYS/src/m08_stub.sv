// =============================================================================
// m08_stub.sv -- WP-SYS behavioral M08 stub (frozen-core-excluded observation)
// run-1784633805 / RTL-C-0020 / VER-C-RTL-C-0020
//
// WHY THIS EXISTS (build-cost root cause / EXC-FROZEN-GPGPU-CORE):
//   The real gpgpu_subsystem_wrapper (M08) instantiates the frozen Ventus `GPU`
//   core, dragging all 285 rtl/gpgpu/** files into a `--binary --timing` build.
//   The prior WP-SYS run (run-1784602218) instantiated the REAL wrapper and the
//   build never finished (obj_dir filled with 1076 artifacts, 0-byte build log
//   -> killed by the harness watchdog before link). Per the WP-SYS package
//   contract and the profile exclusion EXC-FROZEN-GPGPU-CORE, the frozen core
//   is OUTSIDE the WP-SYS denominator and M08 is driven from the STUB SIDE.
//   This module is that sanctioned stub: it is port-compatible with
//   gpgpu_subsystem_wrapper so the TB body is unchanged, and it models ONLY the
//   observable M08 contract the six E2E scenarios exercise:
//     * AXI4-Lite CSR slave: provisioning writes -> OKAY; doorbell @0x050 sets
//       BUSY; STATUS @0x100 bit0=busy; RSP_WG_ID @0x104.
//     * AXI4 master: on launch, issues a bounded set of AW/AR bursts (IDs in the
//       GPGPU slot range 0x00..0x0F) so the chiplet-level conservation +
//       R-SRC-ID-REMAP oracles see real traffic.
//   It is NOT a model of Ventus compute; functional GPGPU verification is
//   WP-COMPUTE's scope. NO frozen RTL is edited or parameterized here.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module m08_stub #(
    parameter int unsigned BUSY_DURATION = 200,  // clk_sys cycles BUSY stays high
    parameter int unsigned N_WR_BURSTS   = 2,     // m_axi write bursts per launch
    parameter int unsigned N_RD_BURSTS   = 2      // m_axi read  bursts per launch
) (
    input  wire        clk_gpgpu,
    input  wire        rst_gpgpu_n,
    input  wire        clk_sys,
    input  wire        rst_sys_n,

    // AXI4-Lite CSR slave (clk_sys)
    input  wire [11:0] s_axil_awaddr,
    input  wire        s_axil_awvalid,
    output reg         s_axil_awready,
    input  wire [31:0] s_axil_wdata,
    input  wire [3:0]  s_axil_wstrb,
    input  wire        s_axil_wvalid,
    output reg         s_axil_wready,
    output reg  [1:0]  s_axil_bresp,
    output reg         s_axil_bvalid,
    input  wire        s_axil_bready,
    input  wire [11:0] s_axil_araddr,
    input  wire        s_axil_arvalid,
    output reg         s_axil_arready,
    output reg  [31:0] s_axil_rdata,
    output reg  [1:0]  s_axil_rresp,
    output reg         s_axil_rvalid,
    input  wire        s_axil_rready,

    // AXI4 master (clk_gpgpu) -> TB loopback responder
    output reg  [7:0]    m_axi_awid,
    output reg  [63:0]   m_axi_awaddr,
    output reg  [7:0]    m_axi_awlen,
    output reg  [2:0]    m_axi_awsize,
    output reg  [1:0]    m_axi_awburst,
    output reg           m_axi_awvalid,
    input  wire          m_axi_awready,
    output reg  [1023:0] m_axi_wdata,
    output reg  [127:0]  m_axi_wstrb,
    output reg           m_axi_wlast,
    output reg           m_axi_wvalid,
    input  wire          m_axi_wready,
    input  wire [7:0]    m_axi_bid,
    input  wire [1:0]    m_axi_bresp,
    input  wire          m_axi_bvalid,
    output reg           m_axi_bready,
    output reg  [7:0]    m_axi_arid,
    output reg  [63:0]   m_axi_araddr,
    output reg  [7:0]    m_axi_arlen,
    output reg  [2:0]    m_axi_arsize,
    output reg  [1:0]    m_axi_arburst,
    output reg           m_axi_arvalid,
    input  wire          m_axi_arready,
    input  wire [7:0]    m_axi_rid,
    input  wire [1023:0] m_axi_rdata,
    input  wire [1:0]    m_axi_rresp,
    input  wire          m_axi_rlast,
    input  wire          m_axi_rvalid,
    output reg           m_axi_rready,

    output reg           first_fault_evt_valid,
    output reg  [167:0]  first_fault_evt_payload,
    output reg  [63:0]   gpu_inst_cnt,
    output reg           gpu_busy,
    input  wire          icache_invalidate
);

  // ---------------------------------------------------------------------------
  // Register file (only the fields the E2E scenarios observe)
  // ---------------------------------------------------------------------------
  reg [31:0] rsp_wg_id_q;
  reg [31:0] busy_timer_q;    // clk_sys busy countdown; STATUS bit0 = (timer!=0)
  reg        launch_tgl_q;    // toggles on every accepted doorbell (clk_sys)
  wire       status_busy = (busy_timer_q != 32'h0);

  // ---------------------------------------------------------------------------
  // AXI4-Lite CSR slave (clk_sys). Single-outstanding, always-OKAY. Doorbell is
  // a write to 0x050 with wdata[0]=1: sets BUSY for BUSY_DURATION cycles and
  // toggles launch_tgl_q (crossed to clk_gpgpu below to kick the master FSM).
  // ---------------------------------------------------------------------------
  reg aw_seen, w_seen;
  reg [11:0] awaddr_q;
  always @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      s_axil_awready <= 1'b0; s_axil_wready <= 1'b0;
      s_axil_bvalid  <= 1'b0; s_axil_bresp  <= 2'b00;
      s_axil_arready <= 1'b0; s_axil_rvalid <= 1'b0;
      s_axil_rresp   <= 2'b00; s_axil_rdata  <= 32'h0;
      aw_seen <= 1'b0; w_seen <= 1'b0; awaddr_q <= 12'h0;
      rsp_wg_id_q  <= 32'h0;
      busy_timer_q <= 32'h0;
      launch_tgl_q <= 1'b0;
    end else begin
      // ---- Write address/data accept (accept independently, complete when both) ----
      s_axil_awready <= !aw_seen && !s_axil_bvalid;
      s_axil_wready  <= !w_seen  && !s_axil_bvalid;
      if (s_axil_awvalid && s_axil_awready) begin aw_seen <= 1'b1; awaddr_q <= s_axil_awaddr; end
      if (s_axil_wvalid  && s_axil_wready ) begin w_seen  <= 1'b1; end

      // ---- Busy countdown (default) ----
      if (busy_timer_q != 32'h0) busy_timer_q <= busy_timer_q - 32'h1;

      // ---- Write commit ----
      if (aw_seen && w_seen && !s_axil_bvalid) begin
        s_axil_bvalid <= 1'b1;
        s_axil_bresp  <= 2'b00;                 // always OKAY
        aw_seen <= 1'b0; w_seen <= 1'b0;
        if (awaddr_q == 12'h050 && s_axil_wdata[0]) begin
          busy_timer_q <= BUSY_DURATION;        // doorbell fire: (re)arm BUSY
          launch_tgl_q <= ~launch_tgl_q;        // kick master FSM (CDC below)
          rsp_wg_id_q  <= rsp_wg_id_q + 32'h1;  // completion tag advances
        end
      end else if (s_axil_bvalid && s_axil_bready) begin
        s_axil_bvalid <= 1'b0;
      end

      // ---- Read (single-outstanding) ----
      s_axil_arready <= !s_axil_rvalid;
      if (s_axil_arvalid && s_axil_arready) begin
        s_axil_rvalid <= 1'b1;
        s_axil_rresp  <= 2'b00;
        case (s_axil_araddr)
          12'h100: s_axil_rdata <= {31'h0, status_busy}; // STATUS bit0 = busy
          12'h104: s_axil_rdata <= rsp_wg_id_q;          // RSP_WG_ID
          default: s_axil_rdata <= 32'h0;
        endcase
      end else if (s_axil_rvalid && s_axil_rready) begin
        s_axil_rvalid <= 1'b0;
      end
    end
  end

  // ---------------------------------------------------------------------------
  // Doorbell CDC: 2-FF sync of launch_tgl_q into clk_gpgpu + edge detect.
  // (clk_sys and clk_gpgpu are both 500 MHz in this TB; the 2-FF sync is the
  //  correct structural form regardless.)
  // ---------------------------------------------------------------------------
  reg tgl_s1, tgl_s2, tgl_s3;
  wire launch_pulse = (tgl_s2 ^ tgl_s3);
  always @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin tgl_s1 <= 1'b0; tgl_s2 <= 1'b0; tgl_s3 <= 1'b0; end
    else begin tgl_s1 <= launch_tgl_q; tgl_s2 <= tgl_s1; tgl_s3 <= tgl_s2; end
  end

  // ---------------------------------------------------------------------------
  // AXI4 master launch FSM (clk_gpgpu). On launch_pulse: issue N_WR_BURSTS
  // single-beat writes then N_RD_BURSTS single-beat reads. IDs stay in the
  // GPGPU slot range 0x00..0x0F (R-SRC-ID-REMAP). Responses handled by the TB
  // loopback responder; we always accept B/R.
  // ---------------------------------------------------------------------------
  localparam [2:0] M_IDLE=3'd0, M_AW=3'd1, M_AR=3'd2, M_DONE=3'd3;
  reg [2:0] mst;
  reg [7:0] wr_cnt, rd_cnt;
  always @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      mst <= M_IDLE;
      m_axi_awvalid <= 1'b0; m_axi_wvalid <= 1'b0; m_axi_wlast <= 1'b0;
      m_axi_arvalid <= 1'b0; m_axi_bready <= 1'b1; m_axi_rready <= 1'b1;
      m_axi_awid <= 8'h0; m_axi_awaddr <= 64'h0; m_axi_awlen <= 8'h0;
      m_axi_awsize <= 3'b111; m_axi_awburst <= 2'b01;
      m_axi_wdata <= 1024'h0; m_axi_wstrb <= {128{1'b1}};
      m_axi_arid <= 8'h0; m_axi_araddr <= 64'h0; m_axi_arlen <= 8'h0;
      m_axi_arsize <= 3'b111; m_axi_arburst <= 2'b01;
      wr_cnt <= 8'h0; rd_cnt <= 8'h0;
      gpu_busy <= 1'b0; gpu_inst_cnt <= 64'h0;
      first_fault_evt_valid <= 1'b0; first_fault_evt_payload <= 168'h0;
    end else begin
      m_axi_bready <= 1'b1; m_axi_rready <= 1'b1;
      first_fault_evt_valid <= 1'b0;   // level-0 default; no fault injected in E2E
      case (mst)
        M_IDLE: begin
          gpu_busy <= 1'b0;
          if (launch_pulse) begin
            mst <= M_AW; wr_cnt <= 8'h0; rd_cnt <= 8'h0;
            m_axi_awid    <= 8'h01;
            m_axi_awaddr  <= 64'h1000;
            m_axi_awvalid <= 1'b1;
            m_axi_wdata   <= 1024'hA5;
            m_axi_wvalid  <= 1'b1; m_axi_wlast <= 1'b1;
            gpu_busy      <= 1'b1;
          end
        end
        M_AW: begin
          gpu_busy <= 1'b1;
          if (m_axi_awvalid && m_axi_awready) m_axi_awvalid <= 1'b0;
          if (m_axi_wvalid  && m_axi_wready ) m_axi_wvalid  <= 1'b0;
          if (!m_axi_awvalid && !m_axi_wvalid) begin
            gpu_inst_cnt <= gpu_inst_cnt + 64'h1;
            if (wr_cnt + 8'h1 >= N_WR_BURSTS[7:0]) begin
              mst <= M_AR;
              m_axi_arid    <= 8'h02;
              m_axi_araddr  <= 64'h2000;
              m_axi_arvalid <= 1'b1;
            end else begin
              wr_cnt <= wr_cnt + 8'h1;
              m_axi_awid    <= 8'h01 + wr_cnt + 8'h1;
              m_axi_awaddr  <= 64'h1000 + ((wr_cnt + 8'h1) << 6);
              m_axi_awvalid <= 1'b1;
              m_axi_wvalid  <= 1'b1; m_axi_wlast <= 1'b1;
            end
          end
        end
        M_AR: begin
          gpu_busy <= 1'b1;
          if (m_axi_arvalid && m_axi_arready) begin
            if (rd_cnt + 8'h1 >= N_RD_BURSTS[7:0]) begin
              m_axi_arvalid <= 1'b0;
              mst <= M_DONE;
            end else begin
              rd_cnt <= rd_cnt + 8'h1;
              m_axi_arid   <= 8'h02 + rd_cnt + 8'h1;
              m_axi_araddr <= 64'h2000 + ((rd_cnt + 8'h1) << 6);
            end
          end
        end
        M_DONE: begin
          gpu_busy <= 1'b0;
          mst <= M_IDLE;
        end
        default: mst <= M_IDLE;
      endcase
    end
  end

endmodule
`default_nettype wire
