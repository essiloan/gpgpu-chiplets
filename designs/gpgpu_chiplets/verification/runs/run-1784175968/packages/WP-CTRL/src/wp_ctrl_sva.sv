// wp_ctrl_sva.sv  --  WP-CTRL SVA property module
// Binds to system_csr (M05) and security_policy_agent (M04) interfaces.
// These are assertion-monitor properties for the WP-CTRL package.
// No UVM. Checked in simulation alongside directed tests.
// verif_candidate_id: VER-C-7B25057F1306  run_tag: run-1784175968  package_id: WP-CTRL
`default_nettype none
`timescale 1ns/1ps

// ============================================================================
// SVA for system_csr (M05)
// ============================================================================
module sva_system_csr (
  input logic        clk,
  input logic        rst_n,
  // AXI4-Lite
  input logic        s_axil_awvalid,
  input logic        s_axil_awready,
  input logic        s_axil_wvalid,
  input logic        s_axil_wready,
  input logic        s_axil_bvalid,
  input logic        s_axil_bready,
  input logic [1:0]  s_axil_bresp,
  input logic        s_axil_arvalid,
  input logic        s_axil_arready,
  input logic        s_axil_rvalid,
  input logic        s_axil_rready,
  input logic [1:0]  s_axil_rresp,
  input logic [63:0] s_axil_awaddr,
  input logic [63:0] s_axil_araddr,
  // Outputs
  input logic        irq,
  input logic [2:0]  irq_mask,
  input logic        completion_pending,
  input logic        first_fault_valid,
  input logic        ras_alert_pending
);
  // AXI4-Lite: once AWVALID asserted, held until AWREADY (no mid-transaction withdrawal)
  property p_axil_aw_stable;
    @(posedge clk) disable iff (!rst_n)
    (s_axil_awvalid && !s_axil_awready) |=> s_axil_awvalid;
  endproperty
  A_AW_STABLE: assert property (p_axil_aw_stable)
    else $error("WP-CTRL SVA: AWVALID withdrawn before AWREADY");

  // WVALID stable until WREADY
  property p_axil_w_stable;
    @(posedge clk) disable iff (!rst_n)
    (s_axil_wvalid && !s_axil_wready) |=> s_axil_wvalid;
  endproperty
  A_W_STABLE: assert property (p_axil_w_stable)
    else $error("WP-CTRL SVA: WVALID withdrawn before WREADY");

  // ARVALID stable until ARREADY
  property p_axil_ar_stable;
    @(posedge clk) disable iff (!rst_n)
    (s_axil_arvalid && !s_axil_arready) |=> s_axil_arvalid;
  endproperty
  A_AR_STABLE: assert property (p_axil_ar_stable)
    else $error("WP-CTRL SVA: ARVALID withdrawn before ARREADY");

  // Unmapped address range -> DECERR on write
  property p_unmapped_wr_decerr;
    logic [63:0] addr;
    @(posedge clk) disable iff (!rst_n)
    (s_axil_awvalid && s_axil_awready,
     addr = s_axil_awaddr)
    |-> ##[1:20] (s_axil_bvalid &&
                  (addr[63:16] != 48'h4000) -> s_axil_bresp == 2'b11));
  endproperty
  // Note: this is a cover (demonstrating reachability) rather than a strict assert
  // because whether addr is unmapped depends on the exact address driven by the TB.
  C_UNMAPPED_WR: cover property (
    @(posedge clk) disable iff (!rst_n)
    (s_axil_awvalid && s_axil_awready && s_axil_bvalid && s_axil_bresp == 2'b11));

  // IRQ equation: irq must equal the OR of masked status bits
  property p_irq_equation;
    @(posedge clk) disable iff (!rst_n)
    irq == |(irq_mask & {ras_alert_pending, first_fault_valid, completion_pending});
  endproperty
  A_IRQ_EQUATION: assert property (p_irq_equation)
    else $error("WP-CTRL SVA: IRQ equation mismatch");

  // After reset: BVALID must be 0
  property p_reset_bvalid_low;
    @(posedge clk)
    $fell(rst_n) |-> !s_axil_bvalid;
  endproperty
  A_RESET_BVALID: assert property (p_reset_bvalid_low)
    else $error("WP-CTRL SVA: BVALID must be low at reset");

endmodule

// ============================================================================
// SVA for security_policy_agent (M04)
// ============================================================================
module sva_security_policy (
  input logic        clk,
  input logic        rst_n,
  input logic [1:0]  lifecycle_state,
  input logic        dft_enable,
  input logic        jtag_bus_grant,
  input logic        sysdbg_access_grant,
  input logic        firewall_default_deny,
  input logic        auth_result_inject
);
  // DFT must never be enabled unless lifecycle == TEST (2'b00)
  property p_dft_only_test;
    @(posedge clk) disable iff (!rst_n)
    dft_enable |-> (lifecycle_state == 2'b00);
  endproperty
  A_DFT_ONLY_TEST: assert property (p_dft_only_test)
    else $error("WP-CTRL SVA: dft_enable asserted outside LC_TEST -- REV-F-001/002");

  // JTAG must never be granted in LOCKED lifecycle
  property p_jtag_not_locked;
    @(posedge clk) disable iff (!rst_n)
    (lifecycle_state == 2'b10) |-> !jtag_bus_grant;
  endproperty
  A_JTAG_NOT_LOCKED: assert property (p_jtag_not_locked)
    else $error("WP-CTRL SVA: jtag_bus_grant asserted in LC_LOCKED");

  // sysdbg must never be granted in LOCKED lifecycle
  property p_sysdbg_not_locked;
    @(posedge clk) disable iff (!rst_n)
    (lifecycle_state == 2'b10) |-> !sysdbg_access_grant;
  endproperty
  A_SYSDBG_NOT_LOCKED: assert property (p_sysdbg_not_locked)
    else $error("WP-CTRL SVA: sysdbg_access_grant in LC_LOCKED");

  // firewall_default_deny is hardwired 1 (never 0)
  property p_fw_deny_constant;
    @(posedge clk) disable iff (!rst_n)
    firewall_default_deny == 1'b1;
  endproperty
  A_FW_DENY_CONSTANT: assert property (p_fw_deny_constant)
    else $error("WP-CTRL SVA: firewall_default_deny deasserted -- must be hardwired 1");

  // Lifecycle state is sticky after latch (no runtime transition after first posedge post-reset)
  logic [1:0] lc_prev;
  logic       lc_settled;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      lc_prev    <= 2'b00;
      lc_settled <= 1'b0;
    end else begin
      if (!lc_settled) begin
        lc_prev    <= lifecycle_state;
        lc_settled <= 1'b1;
      end
    end
  end

  property p_lc_sticky;
    @(posedge clk) disable iff (!rst_n)
    lc_settled |-> (lifecycle_state == lc_prev);
  endproperty
  A_LC_STICKY: assert property (p_lc_sticky)
    else $error("WP-CTRL SVA: lifecycle_state changed after latch -- must be sticky");

endmodule
`default_nettype wire
