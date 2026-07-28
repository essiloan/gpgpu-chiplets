// security_policy_agent.sv  --  M04
// 3-state lifecycle (TEST/DEV/LOCKED), address firewall policy, modeled auth-result.
// Authority: architecture/contracts/modules/mgmt/m04_security_policy_agent.json
// No RoT, no crypto, no OTP/eFuse — only modeled auth-result input.
`default_nettype none
`timescale 1ns/1ps

module security_policy_agent (
  input  wire        clk_sys,
  input  wire        rst_sys_n,
  // POR-sampled strap (async, latched at POR deassertion)
  input  wire [1:0]  lifecycle_strap,        // 2'b00=TEST 2'b01=DEV 2'b10=LOCKED
  // Modeled auth-result injection (verification only)
  input  wire        auth_result_inject,
  // Manifest match inputs
  input  wire        manifest_version_match,
  input  wire        manifest_build_match,
  // Outputs
  output wire [1:0]  lifecycle_state,
  output wire        debug_auth_ok,
  output wire        jtag_bus_grant,
  output wire        sysdbg_access_grant,
  output wire        firewall_default_deny,
  output wire [5:0]  firewall_aperture_enable,
  output wire        dft_enable,
  output wire        alert_escalation,
  output wire        audit_log_valid,
  output wire [31:0] audit_log_data,
  // First-fault event to M01 aggregator (168-bit envelope)
  output wire [167:0] first_fault_evt_payload_o,
  // First-fault enrichment (RTL-C-0023 REV-002/004): valid + ack + dynamic epoch
  output wire        m04_first_fault_valid_o,
  output wire [15:0] m04_first_fault_event_epoch_o,
  input  wire        m04_first_fault_ack_i,
  // M02 current_epoch tap (clk_sys-native); stamped into envelope[167:152] at fault time
  input  wire [15:0] event_epoch_i
);

  // -----------------------------------------------------------------------
  // Lifecycle state — latched from strap at first clk_sys rising edge after
  // rst_sys_n deasserts (POR-sampled, sticky until next POR).
  // -----------------------------------------------------------------------
  reg [1:0]  lifecycle_r;
  reg        strap_latched;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      lifecycle_r   <= 2'b00;
      strap_latched <= 1'b0;
    end else begin
      if (!strap_latched) begin
        lifecycle_r   <= lifecycle_strap;
        strap_latched <= 1'b1;
      end
      // No runtime transition after latch — sticky per contract
    end
  end

  assign lifecycle_state = lifecycle_r;

  // lifecycle_valid: strap has been POR-sampled/latched. Before this, the
  // lifecycle_state output is not yet authoritative, so ALL authorization
  // outputs must fail closed (RTLDEF-M04-006 POR default-deny). No test-mode
  // default-open: during the reset window / before latch, TEST does NOT grant.
  wire lifecycle_valid = strap_latched;

  // -----------------------------------------------------------------------
  // Debug-auth result (modeled: TEST always ok, DEV requires inject,
  //                    LOCKED never ok)
  // -----------------------------------------------------------------------
  reg  debug_auth_r;

  // Debug attempt counter — saturating, 8-bit, no threshold comparison
  reg [7:0] debug_unlock_attempt_count;
  reg       prev_auth_inject;
  reg       audit_valid_r;
  reg [31:0] audit_data_r;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      debug_auth_r                <= 1'b0;
      debug_unlock_attempt_count  <= 8'd0;
      prev_auth_inject            <= 1'b0;
      audit_valid_r               <= 1'b0;
      audit_data_r                <= 32'd0;
    end else begin
      audit_valid_r <= 1'b0; // default: single-cycle pulse

      // Rising edge of auth_result_inject counts as an attempt
      prev_auth_inject <= auth_result_inject;
      if (auth_result_inject && !prev_auth_inject) begin
        // Saturating increment
        if (debug_unlock_attempt_count < 8'hFF)
          debug_unlock_attempt_count <= debug_unlock_attempt_count + 8'd1;
        // Audit log
        audit_valid_r <= 1'b1;
        audit_data_r  <= {24'd0, debug_unlock_attempt_count};
      end

      case (lifecycle_r)
        2'b00: debug_auth_r <= lifecycle_valid ? 1'b1 : 1'b0; // TEST — allowed only once lifecycle valid
        2'b01: debug_auth_r <= lifecycle_valid ? auth_result_inject : 1'b0; // DEV — requires inject
        2'b10: debug_auth_r <= 1'b0;                // LOCKED — never
        default: debug_auth_r <= 1'b0;
      endcase
    end
  end

  assign debug_auth_ok = debug_auth_r;

  // -----------------------------------------------------------------------
  // JTAG bus grant  (RTLDEF-M04-006: fail-closed until lifecycle_valid)
  // TEST  : always granted (only after lifecycle valid)
  // DEV   : requires debug_auth_ok
  // LOCKED: never granted
  // -----------------------------------------------------------------------
  assign jtag_bus_grant = !lifecycle_valid    ? 1'b0 :
                          (lifecycle_r == 2'b00) ? 1'b1 :
                          (lifecycle_r == 2'b01) ? debug_auth_r :
                                                   1'b0;

  // -----------------------------------------------------------------------
  // SysDBG access grant (same policy as JTAG for this model; POR fail-closed)
  // -----------------------------------------------------------------------
  assign sysdbg_access_grant = !lifecycle_valid    ? 1'b0 :
                                (lifecycle_r == 2'b00) ? 1'b1 :
                                (lifecycle_r == 2'b01) ? debug_auth_r :
                                                         1'b0;

  // -----------------------------------------------------------------------
  // Firewall master default-deny gate (RTL-C-0029-REV-001).
  // M10 (axi_mem_fabric_2m1s) treats firewall_default_deny as the MASTER allow
  // gate: fw_allow = (!firewall_default_deny) && aperture_hit(addr). It is the
  // ONLY allow path. M04 must therefore CLEAR (drive 0) this gate once policy
  // has qualified, otherwise every legal in-aperture access returns SLVERR and
  // the whole memory fabric is dead-locked after boot.
  // It tracks EXACTLY the same reset/priority qualification as aperture_r
  // (deny asserted iff aperture_r would be 6'b0 for a policy reason), just with
  // inverted polarity — registered on clk_sys/rst_sys_n for glitch-free, CDC-20
  // clean behaviour:
  //   * reset / before lifecycle_valid -> 1'b1 (POR default-deny, fail-closed)
  //   * LOCKED                          -> 1'b1 (highest priority deny)
  //   * compat_pass                     -> 1'b0 (master gate released; apertures govern)
  //   * else                            -> 1'b1 (default-deny until compat)
  // Never opens earlier than aperture_r; both qualify on compat_pass.
  // -----------------------------------------------------------------------
  wire compat_pass_w = manifest_version_match & manifest_build_match;

  reg fw_default_deny_r;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) fw_default_deny_r <= 1'b1;                    // POR default-deny (highest)
    else if (!lifecycle_valid)     fw_default_deny_r <= 1'b1;     // before latch: fail-closed
    else if (lifecycle_r == 2'b10) fw_default_deny_r <= 1'b1;     // LOCKED forces deny (highest)
    else if (compat_pass_w)        fw_default_deny_r <= 1'b0;     // master gate RELEASED after compat
    else                           fw_default_deny_r <= 1'b1;     // default-deny until compat
  end
  assign firewall_default_deny = fw_default_deny_r;

  // Firewall aperture: lifecycle-deny is HIGHEST priority (RTLDEF-M04-002).
  //   * POR / before lifecycle_valid  -> apertures CLOSED (RTLDEF-M04-006)
  //   * LOCKED                         -> apertures CLOSED, regardless of compat
  //   * else, opened only after manifest compat pass (both match)
  // The LOCKED/POR close MUST dominate the compat-open branch, otherwise the
  // compat-open makes the LOCKED close unreachable (the RTLDEF-M04-002 defect).
  reg [5:0] aperture_r;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) aperture_r <= 6'b0;
    else if (!lifecycle_valid)      aperture_r <= 6'b0;      // POR default-deny (highest)
    else if (lifecycle_r == 2'b10)  aperture_r <= 6'b0;      // LOCKED forces close (highest)
    else if (compat_pass_w)         aperture_r <= 6'b111111; // opened only after compat pass
    else                            aperture_r <= 6'b0;      // default-deny until compat
  end
  assign firewall_aperture_enable = aperture_r;

  // -----------------------------------------------------------------------
  // DFT enable (TEST only; POR fail-closed until lifecycle_valid)  RTLDEF-M04-006
  // -----------------------------------------------------------------------
  assign dft_enable = (lifecycle_valid && (lifecycle_r == 2'b00)) ? 1'b1 : 1'b0;

  // -----------------------------------------------------------------------
  // Alert escalation (modeled: fires when LOCKED + auth attempted)
  // -----------------------------------------------------------------------
  reg alert_r;
  reg alert_r_prev;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      alert_r      <= 1'b0;
      alert_r_prev <= 1'b0;
    end else begin
      alert_r      <= (lifecycle_r == 2'b10) && auth_result_inject;
      alert_r_prev <= alert_r;
    end
  end
  assign alert_escalation = alert_r;

  // -----------------------------------------------------------------------
  // Audit log outputs
  // -----------------------------------------------------------------------
  assign audit_log_valid = audit_valid_r;
  assign audit_log_data  = audit_data_r;

  // -----------------------------------------------------------------------
  // First-fault event payload (168-bit to M01) — enriched in RTL-C-0023
  //   * Closes RTL-C-0022 REV-002: m04_first_fault_valid_o + ack_i
  //   * Closes RTL-C-0022 REV-004: dynamic event_epoch_i from M02 tap
  //   * RTLDEF-M04-004: hold-until-ACK ONLY — the prior 4-cycle bounded-ack
  //     auto-clear timer is REMOVED. Valid is held until m04_first_fault_ack_i.
  // Code/reqid values are unchanged from RTL-C-0022 canonical (0x41 / 0xF2).
  // -----------------------------------------------------------------------
  // Canonical field values
  localparam [31:0] FF_SEQ    = 32'hDEAD0004;
  localparam [7:0]  FF_CODE   = 8'h41;   // LIFECYCLE_ILLEGAL_TRANSITION (was 8'hAA)
  localparam [7:0]  FF_REQID  = 8'hF2;   // lifecycle_violation non-txn reqid (was 0x04)
  localparam [63:0] FF_ADDR   = 64'd0;
  // LEG_SEC sole member → leg_id = 3'b001.
  // syndrome[39:8] = {4'h0, 1'b0, 3'b001, 8'h0, 8'h0, 8'h0} = 32'h0800_0000
  // (4 reserved zeros + 1'b0 + 3'b001 leg_id + 24'b0)
  localparam [31:0] FF_SYNDR  = 32'h0800_0000;
  localparam [7:0]  FF_RCAUSE = 8'h00;

  // Hold-until-ACK only (RTLDEF-M04-004: no auto-clear timer)
  reg        ff_valid_r;
  reg [15:0] ff_epoch_r;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      ff_valid_r     <= 1'b0;
      ff_epoch_r     <= 16'd0;
    end else begin
      if (!ff_valid_r) begin
        // Arm on rising-edge of alert_escalation
        if (alert_r && !alert_r_prev) begin
          ff_valid_r     <= 1'b1;
          ff_epoch_r     <= event_epoch_i;
        end
      end else begin
        // Held indefinitely until acknowledged (no bounded-ack timeout).
        if (m04_first_fault_ack_i) begin
          ff_valid_r     <= 1'b0;
        end
      end
    end
  end

  // 168-bit canonical envelope (event_epoch is dynamic, stamped at trigger)
  assign first_fault_evt_payload_o = {
    ff_epoch_r,  // [167:152] — dynamic, M02-sourced
    FF_SEQ,      // [151:120]
    FF_CODE,     // [119:112]
    FF_REQID,    // [111:104]
    FF_ADDR,     // [103:40]
    FF_SYNDR,    // [39:8]   — leg_id=3'b001 encoded
    FF_RCAUSE    // [7:0]
  };

  assign m04_first_fault_valid_o        = ff_valid_r;
  assign m04_first_fault_event_epoch_o  = ff_epoch_r;

  // -----------------------------------------------------------------------
  // Assertions (simulation/formal only; not synthesized)  RTLDEF-M04-002/006
  // -----------------------------------------------------------------------
`ifndef SYNTHESIS
  // LOCKED => all apertures closed, unconditionally.
`ifndef VB3_VERILATOR_NO_SVA
  a_locked_aperture_closed: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (lifecycle_r == 2'b10) |-> (firewall_aperture_enable == 6'b0)
  );
`endif // VB3_VERILATOR_NO_SVA
  // POR / before lifecycle_valid => no debug/DFT/aperture grant (fail-closed),
  // and the firewall master gate is asserted (deny).
`ifndef VB3_VERILATOR_NO_SVA
  a_por_default_deny: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (!lifecycle_valid) |-> (!jtag_bus_grant && !sysdbg_access_grant &&
                            !dft_enable && (firewall_aperture_enable == 6'b0) &&
                            firewall_default_deny)
  );
`endif // VB3_VERILATOR_NO_SVA
  // LOCKED => firewall master gate asserted (deny), same priority as apertures.
`ifndef VB3_VERILATOR_NO_SVA
  a_locked_default_deny: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    (lifecycle_r == 2'b10) |-> firewall_default_deny
  );
`endif // VB3_VERILATOR_NO_SVA
  // Master-gate-release polarity (RTL-C-0029-REV-001): firewall_default_deny is
  // the inverse of the aperture qualification. M10 gates fw_allow on
  // (!firewall_default_deny); it is released (0) exactly when apertures open,
  // and asserted (1) whenever apertures are closed for a policy reason. Keep the
  // two consistent so a legal in-aperture access is never spuriously denied and
  // a denied-policy state never opens the fabric.
`ifndef VB3_VERILATOR_NO_SVA
  a_default_deny_tracks_aperture: assert property (
    @(posedge clk_sys) disable iff (!rst_sys_n)
    firewall_default_deny == (firewall_aperture_enable == 6'b0)
  );
`endif // VB3_VERILATOR_NO_SVA
`endif

endmodule
`default_nettype wire
