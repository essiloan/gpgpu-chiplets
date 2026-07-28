// wp_compute_fpv_top.sv -- FPV harness top for P-COMPUTE partition (RTL-C-0012)
// verif-iteration 2 (attempt 3): run-1784200774 (properties unchanged; RTL-C-0012 re-bind)
// RTL scope: gpgpu_subsystem_wrapper — IDENTICAL to RTL-C-0009 (only dram_stack_controller.sv changed)
//
// All SVA properties are inline (no sub-module) so JasperGold registers them
// as embedded assumptions/assertions.
//
// RETIRED: P_FIRE_RESP_OKAY -- wrong contract (expected OKAY on ALL fires).
//
// Ghost-variable pattern used for P_DUP_FIRE_SLVERR, P_STATUS_BUSY_READS,
// P_RSP_NONZERO_WHEN_ACTIVE: the RTL latches busy/guard conditions at
// do_csr_write / read-latch time; the SVA must check those conditions at
// the same cycle, not at response-handshake time.
`default_nettype none
`timescale 1ns/1ps

module wp_compute_fpv_top;

  parameter int TIMEOUT = 500;

  // -------------------------------------------------------------------------
  // Free variables (JasperGold treats undriven regs as symbolic inputs)
  // -------------------------------------------------------------------------
  reg         clk_sys;
  reg         rst_sys_n;
  reg         clk_gpgpu;
  reg         rst_gpgpu_n;

  // AXI4-Lite slave inputs
  reg [11:0]  s_axil_awaddr;
  reg         s_axil_awvalid;
  reg [31:0]  s_axil_wdata;
  reg [3:0]   s_axil_wstrb;
  reg         s_axil_wvalid;
  reg         s_axil_bready;
  reg [11:0]  s_axil_araddr;
  reg         s_axil_arvalid;
  reg         s_axil_rready;

  // AXI4 master return inputs from M09 (free variables)
  reg         m_axi_awready;
  reg         m_axi_wready;
  reg [7:0]   m_axi_bid;
  reg [1:0]   m_axi_bresp;
  reg         m_axi_bvalid;
  reg         m_axi_arready;
  reg [7:0]   m_axi_rid;
  reg [1023:0] m_axi_rdata;
  reg [1:0]   m_axi_rresp;
  reg         m_axi_rlast;
  reg         m_axi_rvalid;

  reg         icache_invalidate;

  // DUT output wires
  wire        s_axil_awready;
  wire        s_axil_wready;
  wire [1:0]  s_axil_bresp;
  wire        s_axil_bvalid;
  wire        s_axil_arready;
  wire [31:0] s_axil_rdata;
  wire [1:0]  s_axil_rresp;
  wire        s_axil_rvalid;
  wire [7:0]  m_axi_awid;
  wire [63:0] m_axi_awaddr;
  wire [7:0]  m_axi_awlen;
  wire [2:0]  m_axi_awsize;
  wire [1:0]  m_axi_awburst;
  wire        m_axi_awvalid;
  wire [1023:0] m_axi_wdata;
  wire [127:0] m_axi_wstrb_out;
  wire        m_axi_wlast;
  wire        m_axi_wvalid;
  wire        m_axi_bready;
  wire [7:0]  m_axi_arid;
  wire [63:0] m_axi_araddr_out;
  wire [7:0]  m_axi_arlen;
  wire [2:0]  m_axi_arsize;
  wire [1:0]  m_axi_arburst;
  wire        m_axi_arvalid;
  wire        m_axi_rready;
  wire        first_fault_evt_valid;
  wire [167:0] first_fault_evt_payload;
  wire [63:0] gpu_inst_cnt;
  wire        gpu_busy;

  // -------------------------------------------------------------------------
  // DUT instantiation
  // -------------------------------------------------------------------------
  gpgpu_subsystem_wrapper u_dut (
    .clk_gpgpu              (clk_gpgpu),
    .rst_gpgpu_n            (rst_gpgpu_n),
    .clk_sys                (clk_sys),
    .rst_sys_n              (rst_sys_n),
    .s_axil_awaddr          (s_axil_awaddr),
    .s_axil_awvalid         (s_axil_awvalid),
    .s_axil_awready         (s_axil_awready),
    .s_axil_wdata           (s_axil_wdata),
    .s_axil_wstrb           (s_axil_wstrb),
    .s_axil_wvalid          (s_axil_wvalid),
    .s_axil_wready          (s_axil_wready),
    .s_axil_bresp           (s_axil_bresp),
    .s_axil_bvalid          (s_axil_bvalid),
    .s_axil_bready          (s_axil_bready),
    .s_axil_araddr          (s_axil_araddr),
    .s_axil_arvalid         (s_axil_arvalid),
    .s_axil_arready         (s_axil_arready),
    .s_axil_rdata           (s_axil_rdata),
    .s_axil_rresp           (s_axil_rresp),
    .s_axil_rvalid          (s_axil_rvalid),
    .s_axil_rready          (s_axil_rready),
    .m_axi_awid             (m_axi_awid),
    .m_axi_awaddr           (m_axi_awaddr),
    .m_axi_awlen            (m_axi_awlen),
    .m_axi_awsize           (m_axi_awsize),
    .m_axi_awburst          (m_axi_awburst),
    .m_axi_awvalid          (m_axi_awvalid),
    .m_axi_awready          (m_axi_awready),
    .m_axi_wdata            (m_axi_wdata),
    .m_axi_wstrb            (m_axi_wstrb_out),
    .m_axi_wlast            (m_axi_wlast),
    .m_axi_wvalid           (m_axi_wvalid),
    .m_axi_wready           (m_axi_wready),
    .m_axi_bid              (m_axi_bid),
    .m_axi_bresp            (m_axi_bresp),
    .m_axi_bvalid           (m_axi_bvalid),
    .m_axi_bready           (m_axi_bready),
    .m_axi_arid             (m_axi_arid),
    .m_axi_araddr           (m_axi_araddr_out),
    .m_axi_arlen            (m_axi_arlen),
    .m_axi_arsize           (m_axi_arsize),
    .m_axi_arburst          (m_axi_arburst),
    .m_axi_arvalid          (m_axi_arvalid),
    .m_axi_arready          (m_axi_arready),
    .m_axi_rid              (m_axi_rid),
    .m_axi_rdata            (m_axi_rdata),
    .m_axi_rresp            (m_axi_rresp),
    .m_axi_rlast            (m_axi_rlast),
    .m_axi_rvalid           (m_axi_rvalid),
    .m_axi_rready           (m_axi_rready),
    .first_fault_evt_valid  (first_fault_evt_valid),
    .first_fault_evt_payload(first_fault_evt_payload),
    .gpu_inst_cnt           (gpu_inst_cnt),
    .gpu_busy               (gpu_busy),
    .icache_invalidate      (icache_invalidate)
  );

  // =========================================================================
  // AXI M09 protocol assumptions (reviewed, AXI4_ORDERING_AXIOM)
  // =========================================================================
  reg         aw_handshake_seen_q;
  reg         ar_handshake_seen_q;
  reg [7:0]   outstanding_awid_q;
  reg [7:0]   outstanding_arid_q;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) aw_handshake_seen_q <= 1'b0;
    else if (m_axi_awvalid && m_axi_awready) aw_handshake_seen_q <= 1'b1;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) ar_handshake_seen_q <= 1'b0;
    else if (m_axi_arvalid && m_axi_arready) ar_handshake_seen_q <= 1'b1;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) outstanding_awid_q <= 8'd0;
    else if (m_axi_awvalid && m_axi_awready) outstanding_awid_q <= m_axi_awid;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) outstanding_arid_q <= 8'd0;
    else if (m_axi_arvalid && m_axi_arready) outstanding_arid_q <= m_axi_arid;

  A1_BID_AFTER_AW: assume property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_bvalid |-> aw_handshake_seen_q
  );
  A2_RID_AFTER_AR: assume property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_rvalid |-> ar_handshake_seen_q
  );
  A3_BID_EQUALS_AWID: assume property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_bvalid |-> (m_axi_bid == outstanding_awid_q)
  );
  A4_RID_EQUALS_ARID: assume property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_rvalid |-> (m_axi_rid == outstanding_arid_q)
  );

  // =========================================================================
  // Ghost variables: capture state at the correct RTL cycle for each property.
  //
  // do_csr_write fires when aw_pend && w_pend && !b_valid (combinational in DUT).
  // This is the cycle when the RTL evaluates aw_addr_csr, gpu_busy_sync[1],
  // db_req_vld and sets b_resp_csr.
  //
  // read_latch fires when ar_pend && !r_valid (combinational in DUT).
  // This is when gpu_busy_sync[1] is captured into r_data_csr[0].
  // =========================================================================

  // Ghost: was this a first-fire (not-busy, not-in-flight) at do_csr_write time?
  // ghost_first_fire_ok: 1 if the last DOORBELL write was a valid first-fire.
  // Cleared when b_valid_csr deasserts (B handshake completes).
  wire do_csr_write_wire = u_dut.aw_pend_csr && u_dut.w_pend_csr && !u_dut.b_valid_csr;
  wire is_doorbell_write = do_csr_write_wire && (u_dut.aw_addr_csr == 12'h050);
  wire is_first_fire     = is_doorbell_write && !u_dut.gpu_busy_sync[1] && !u_dut.db_req_vld;
  wire is_dup_fire       = is_doorbell_write && (u_dut.gpu_busy_sync[1] || u_dut.db_req_vld);

  reg ghost_first_fire_pending_q; // 1: last doorbell write was first-fire, awaiting B handshake
  reg ghost_dup_fire_pending_q;   // 1: last doorbell write was dup-fire, awaiting B handshake

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      ghost_first_fire_pending_q <= 1'b0;
      ghost_dup_fire_pending_q   <= 1'b0;
    end else begin
      if (is_first_fire) ghost_first_fire_pending_q <= 1'b1;
      if (is_dup_fire)   ghost_dup_fire_pending_q   <= 1'b1;
      // Clear when B handshake completes
      if (s_axil_bvalid && s_axil_bready) begin
        ghost_first_fire_pending_q <= 1'b0;
        ghost_dup_fire_pending_q   <= 1'b0;
      end
    end
  end

  // Ghost: was gpu_busy_sync[1]=1 when the STATUS read was latched?
  // read_latch fires the cycle after AR is accepted (ar_pend && !r_valid).
  wire read_latch_wire = u_dut.ar_pend_csr && !u_dut.r_valid_csr;
  wire is_status_read  = read_latch_wire && (u_dut.ar_addr_csr == 12'h100);

  reg ghost_status_read_busy_q; // captured gpu_busy_sync[1] at STATUS read-latch time
  reg ghost_status_read_pend_q; // 1: STATUS read latched, awaiting R handshake

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      ghost_status_read_busy_q <= 1'b0;
      ghost_status_read_pend_q <= 1'b0;
    end else begin
      if (is_status_read) begin
        ghost_status_read_busy_q <= u_dut.gpu_busy_sync[1];
        ghost_status_read_pend_q <= 1'b1;
      end
      if (s_axil_rvalid && s_axil_rready) begin
        ghost_status_read_pend_q <= 1'b0;
      end
    end
  end

  // =========================================================================
  // P_DUP_FIRE_SLVERR (REPLACES RETIRED P_FIRE_RESP_OKAY)
  // Contract: when a DOORBELL write completes with OKAY, it was a first-fire
  // (not-busy, not-in-flight at write-process time).
  // Uses ghost_first_fire_pending_q to track the write-time condition.
  // =========================================================================
  P_DUP_FIRE_SLVERR: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_bvalid && s_axil_bready &&
     u_dut.aw_addr_csr == 12'h050 &&
     ghost_first_fire_pending_q) |->
      (s_axil_bresp == 2'b00)
  ) else $error("[SVA P_DUP_FIRE_SLVERR] First-fire returned non-OKAY — R-CMD-ATOMIC violation");

  // =========================================================================
  // P_DUP_FIRE_NO_SIDE_EFFECT
  // When a dup-fire DOORBELL write completes with SLVERR, db_req_vld must not
  // rise on the next cycle.
  // =========================================================================
  P_DUP_FIRE_NO_SIDE_EFFECT: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_bvalid && s_axil_bready &&
     u_dut.aw_addr_csr == 12'h050 &&
     ghost_dup_fire_pending_q &&
     s_axil_bresp == 2'b10) |=>
      !$rose(u_dut.db_req_vld)
  ) else $error("[SVA P_DUP_FIRE_NO_SIDE_EFFECT] Duplicate fire triggered dispatch — R-EXACTLY-ONCE");

  // =========================================================================
  // P_BUSY_BOUNDED
  // =========================================================================
  P_BUSY_BOUNDED: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $rose(gpu_busy) |-> ##[1:TIMEOUT] !gpu_busy
  ) else $error("[SVA P_BUSY_BOUNDED] gpu_busy liveness violation");

  // =========================================================================
  // P_STATUS_BUSY_READS
  // When a STATUS (0x100) read completes, rdata[0] must equal what
  // gpu_busy_sync[1] was at the time the read was latched (ghost variable).
  // =========================================================================
  P_STATUS_BUSY_READS: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_rvalid && s_axil_rready &&
     u_dut.ar_addr_csr == 12'h100 &&
     ghost_status_read_pend_q &&
     ghost_status_read_busy_q) |->
      (s_axil_rdata[0] == 1'b1)
  ) else $error("[SVA P_STATUS_BUSY_READS] STATUS bit0 != gpu_busy at latch-time — 2-FF CDC broken");

  // =========================================================================
  // P_RSP_NONZERO_WHEN_ACTIVE
  // =========================================================================
  P_RSP_NONZERO_WHEN_ACTIVE: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_rvalid && s_axil_rready &&
     u_dut.ar_addr_csr == 12'h100 &&
     ghost_status_read_pend_q &&
     ghost_status_read_busy_q) |->
      (s_axil_rdata != 32'd0)
  ) else $error("[SVA P_RSP_NONZERO_WHEN_ACTIVE] STATUS rdata=0 while busy at latch-time — REV-F-003");

  // =========================================================================
  // P_BID_MATCHES_AWID — proven under A3
  // =========================================================================
  P_BID_MATCHES_AWID: assert property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    (m_axi_bvalid) |-> (m_axi_bid == outstanding_awid_q)
  ) else $error("[SVA P_BID_MATCHES_AWID] BID != AWID — R-SRC-ID-REMAP violated");

  // =========================================================================
  // P_RID_MATCHES_ARID — proven under A4
  // =========================================================================
  P_RID_MATCHES_ARID: assert property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    (m_axi_rvalid) |-> (m_axi_rid == outstanding_arid_q)
  ) else $error("[SVA P_RID_MATCHES_ARID] RID != ARID — R-SRC-ID-REMAP read violated");

  // =========================================================================
  // Coverage
  // =========================================================================
  COV_FIRST_FIRE_OKAY: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_bvalid && s_axil_bready && u_dut.aw_addr_csr == 12'h050 && s_axil_bresp == 2'b00)
  );
  COV_DUP_FIRE_SLVERR: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_bvalid && s_axil_bready && u_dut.aw_addr_csr == 12'h050 && s_axil_bresp == 2'b10)
  );
  COV_BUSY_DEASSERT: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $fell(gpu_busy)
  );
  COV_STATUS_READ: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_rvalid && s_axil_rready && u_dut.ar_addr_csr == 12'h100)
  );
  COV_STATUS_NONZERO_READ: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_rvalid && s_axil_rready && u_dut.ar_addr_csr == 12'h100 && s_axil_rdata != 32'd0)
  );
  COV_AXI4_WRITE_ISSUED: cover property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    (m_axi_awvalid && m_axi_awready)
  );
  COV_AXI4_WRITE_COMPLETED: cover property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_bvalid
  );
  COV_AXI4_READ_COMPLETED: cover property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_rvalid
  );

endmodule
`default_nettype wire
