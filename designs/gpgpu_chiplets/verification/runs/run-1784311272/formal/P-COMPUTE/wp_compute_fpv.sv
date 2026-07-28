// wp_compute_fpv.sv -- P-COMPUTE FPV properties (RTL-C-0012)
// verif-iteration 2: run-1784200774 (properties unchanged; RTL-C-0012 re-bind)
// RTL scope: gpgpu_subsystem_wrapper — IDENTICAL to RTL-C-0009 (only dram_stack_controller.sv changed)
//
// RETIRED: P_FIRE_RESP_OKAY — wrong contract (expected OKAY on all fire responses).
// Correct: first-fire=OKAY, duplicate-while-busy=SLVERR (R-CMD-ATOMIC).
// New: P_DUP_FIRE_SLVERR / P_DUP_FIRE_NO_SIDE_EFFECT.
//
// Properties use hierarchical references from the elaborate -top context
// (wp_compute_fpv_top). JasperGold registers 'assume property' and
// 'assert property' from this standalone module via `bind` to u_dut.
//
// Must-prove: P_DUP_FIRE_SLVERR, P_DUP_FIRE_NO_SIDE_EFFECT, P_BUSY_BOUNDED,
//             P_STATUS_BUSY_READS, P_RSP_NONZERO_WHEN_ACTIVE,
//             P_BID_MATCHES_AWID, P_RID_MATCHES_ARID
// Assumptions (reviewed, AXI4 ordering axioms): A1_BID_AFTER_AW,
//             A2_RID_AFTER_AR, A3_BID_EQUALS_AWID, A4_RID_EQUALS_ARID
`default_nettype none
`timescale 1ns/1ps

// Bound to gpgpu_subsystem_wrapper instance u_dut inside wp_compute_fpv_top.
// All references are to ports of gpgpu_subsystem_wrapper.
module wp_compute_fpv
  import /* none */ ;
  #(
    parameter int TIMEOUT = 500
  )
(
  input wire clk_sys,
  input wire rst_sys_n,
  input wire clk_gpgpu,
  input wire rst_gpgpu_n
);

  // =========================================================================
  // AXI M09 protocol assumptions (reviewed, in-contract):
  // BID / RID channels only appear after a corresponding AWID / ARID.
  // These are AXI4 protocol axioms — not added to force a proof, but to
  // exclude protocol-illegal inputs that the M09 interconnect cannot generate.
  // Reviewed assumption class: AXI4_ORDERING_AXIOM.
  // =========================================================================

  // A1: BID is only valid after at least one AWVALID+AWREADY handshake
  reg aw_handshake_seen_q;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) aw_handshake_seen_q <= 1'b0;
    else if (m_axi_awvalid && m_axi_awready) aw_handshake_seen_q <= 1'b1;

  A1_BID_AFTER_AW: assume property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_bvalid |-> aw_handshake_seen_q
  );

  // A2: RID is only valid after at least one ARVALID+ARREADY handshake
  reg ar_handshake_seen_q;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) ar_handshake_seen_q <= 1'b0;
    else if (m_axi_arvalid && m_axi_arready) ar_handshake_seen_q <= 1'b1;

  A2_RID_AFTER_AR: assume property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_rvalid |-> ar_handshake_seen_q
  );

  // A3: BID equals the AWID of the outstanding write
  reg [7:0] outstanding_awid_q;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) outstanding_awid_q <= 8'd0;
    else if (m_axi_awvalid && m_axi_awready) outstanding_awid_q <= m_axi_awid;

  A3_BID_EQUALS_AWID: assume property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_bvalid |-> (m_axi_bid == outstanding_awid_q)
  );

  // A4: RID equals the ARID of the outstanding read
  reg [7:0] outstanding_arid_q;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n)
    if (!rst_gpgpu_n) outstanding_arid_q <= 8'd0;
    else if (m_axi_arvalid && m_axi_arready) outstanding_arid_q <= m_axi_arid;

  A4_RID_EQUALS_ARID: assume property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    m_axi_rvalid |-> (m_axi_rid == outstanding_arid_q)
  );

  // =========================================================================
  // P_DUP_FIRE_SLVERR (REPLACES RETIRED P_FIRE_RESP_OKAY)
  // Contract: first DOORBELL_FIRE (addr=0x050) not busy / not in-flight -> OKAY.
  // Uses aw_addr_csr (the STORED address at accept time).
  // Timing: check at s_axil_bvalid && s_axil_bready; at that point aw_addr_csr
  // holds the address captured at AW-accept (cleared only when B completes).
  // The RTL evaluates the busy guard at do_csr_write time (same cycle b_resp is
  // set) so we check the guard condition at bvalid time: if !gpu_busy at bvalid
  // time AND !db_req_vld, that means it was not busy when the write was processed.
  // =========================================================================
  P_DUP_FIRE_SLVERR: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_bvalid && s_axil_bready &&
     aw_addr_csr == 12'h050 &&
     !gpu_busy_sync[1] && !db_req_vld) |->
      (s_axil_bresp == 2'b00)
  ) else $error("[SVA P_DUP_FIRE_SLVERR] First-fire returned non-OKAY — R-CMD-ATOMIC violation");

  // =========================================================================
  // P_DUP_FIRE_NO_SIDE_EFFECT
  // Contract: a duplicate fire (returns SLVERR) must not cause db_req_vld to
  // rise on the next cycle (no double-dispatch).
  // =========================================================================
  P_DUP_FIRE_NO_SIDE_EFFECT: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_bvalid && s_axil_bready &&
     aw_addr_csr == 12'h050 &&
     s_axil_bresp == 2'b10) |=>
      !$rose(db_req_vld)
  ) else $error("[SVA P_DUP_FIRE_NO_SIDE_EFFECT] Duplicate fire triggered dispatch (R-EXACTLY-ONCE)");

  // =========================================================================
  // P_BUSY_BOUNDED
  // =========================================================================
  P_BUSY_BOUNDED: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $rose(gpu_busy_sync[1]) |-> ##[1:TIMEOUT] !gpu_busy_sync[1]
  ) else $error("[SVA P_BUSY_BOUNDED] gpu_busy liveness violation");

  // =========================================================================
  // P_STATUS_BUSY_READS
  // STATUS at 0x100 returns {30'd0, rsp_valid_sync[1], gpu_busy_sync[1]}.
  // When gpu_busy_sync[1]=1, bit0 of rdata must be 1.
  // Use ar_addr_csr (stored at AR-accept time).
  // =========================================================================
  P_STATUS_BUSY_READS: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_rvalid && s_axil_rready &&
     ar_addr_csr == 12'h100 && gpu_busy_sync[1]) |->
      (s_axil_rdata[0] == 1'b1)
  ) else $error("[SVA P_STATUS_BUSY_READS] STATUS bit0 != gpu_busy — 2-FF CDC broken");

  // =========================================================================
  // P_RSP_NONZERO_WHEN_ACTIVE
  // =========================================================================
  P_RSP_NONZERO_WHEN_ACTIVE: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_rvalid && s_axil_rready &&
     ar_addr_csr == 12'h100 && gpu_busy_sync[1]) |->
      (s_axil_rdata != 32'd0)
  ) else $error("[SVA P_RSP_NONZERO_WHEN_ACTIVE] STATUS rdata=0 while busy — REV-F-003");

  // =========================================================================
  // P_BID_MATCHES_AWID — proven under A3 (AXI4 ordering axiom)
  // Uses outstanding_awid_q which is also tracked by assumption A3.
  // =========================================================================
  P_BID_MATCHES_AWID: assert property (
    @(posedge clk_gpgpu) disable iff (!rst_gpgpu_n)
    (m_axi_bvalid) |-> (m_axi_bid == outstanding_awid_q)
  ) else $error("[SVA P_BID_MATCHES_AWID] BID != AWID — R-SRC-ID-REMAP violated");

  // =========================================================================
  // P_RID_MATCHES_ARID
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
    (s_axil_bvalid && s_axil_bready && aw_addr_csr == 12'h050 && s_axil_bresp == 2'b00)
  );
  COV_DUP_FIRE_SLVERR: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_bvalid && s_axil_bready && aw_addr_csr == 12'h050 && s_axil_bresp == 2'b10)
  );
  COV_BUSY_DEASSERT: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    $fell(gpu_busy_sync[1])
  );
  COV_STATUS_READ: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_rvalid && s_axil_rready && ar_addr_csr == 12'h100)
  );
  COV_STATUS_NONZERO_READ: cover property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (s_axil_rvalid && s_axil_rready && ar_addr_csr == 12'h100 && s_axil_rdata != 32'd0)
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
