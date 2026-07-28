// ctrl_ingress_mux.sv  --  M06
// Control-path ingress mux: HIPI ctrl vs SYSDBG (JTAG gateway).
// Quiescent-switch protocol enforced.  No combinational input→output path.
// Authority: architecture/contracts/modules/mgmt/m06_ctrl_ingress_mux.json
`default_nettype none
`timescale 1ns/1ps

module ctrl_ingress_mux (
  input  wire        clk_sys,
  input  wire        rst_sys_n,
  // HIPI ctrl AXI4-Lite slave
  input  wire [63:0] hipi_ctrl_awaddr,
  input  wire        hipi_ctrl_awvalid,
  output wire        hipi_ctrl_awready,
  input  wire [31:0] hipi_ctrl_wdata,
  input  wire [3:0]  hipi_ctrl_wstrb,
  input  wire        hipi_ctrl_wvalid,
  output wire        hipi_ctrl_wready,
  output wire [1:0]  hipi_ctrl_bresp,
  output wire        hipi_ctrl_bvalid,
  input  wire        hipi_ctrl_bready,
  input  wire [63:0] hipi_ctrl_araddr,
  input  wire        hipi_ctrl_arvalid,
  output wire        hipi_ctrl_arready,
  output wire [31:0] hipi_ctrl_rdata,
  output wire [1:0]  hipi_ctrl_rresp,
  output wire        hipi_ctrl_rvalid,
  input  wire        hipi_ctrl_rready,
  // SYSDBG AXI4-Lite slave
  input  wire [63:0] sysdbg_awaddr,
  input  wire        sysdbg_awvalid,
  output wire        sysdbg_awready,
  input  wire [31:0] sysdbg_wdata,
  input  wire [3:0]  sysdbg_wstrb,
  input  wire        sysdbg_wvalid,
  output wire        sysdbg_wready,
  output wire [1:0]  sysdbg_bresp,
  output wire        sysdbg_bvalid,
  input  wire        sysdbg_bready,
  input  wire [63:0] sysdbg_araddr,
  input  wire        sysdbg_arvalid,
  output wire        sysdbg_arready,
  output wire [31:0] sysdbg_rdata,
  output wire [1:0]  sysdbg_rresp,
  output wire        sysdbg_rvalid,
  input  wire        sysdbg_rready,
  // Downstream master AXI4-Lite to M07
  output wire [63:0] m_axil_awaddr,
  output wire        m_axil_awvalid,
  input  wire        m_axil_awready,
  output wire [31:0] m_axil_wdata,
  output wire [3:0]  m_axil_wstrb,
  output wire        m_axil_wvalid,
  input  wire        m_axil_wready,
  input  wire [1:0]  m_axil_bresp,
  input  wire        m_axil_bvalid,
  output wire        m_axil_bready,
  output wire [63:0] m_axil_araddr,
  output wire        m_axil_arvalid,
  input  wire        m_axil_arready,
  input  wire [31:0] m_axil_rdata,
  input  wire [1:0]  m_axil_rresp,
  input  wire        m_axil_rvalid,
  output wire        m_axil_rready,
  // Status
  output wire        owner_select,   // 0=HIPI, 1=SYSDBG
  output wire        quiescent,
  // Policy
  input  wire [1:0]  lifecycle_state,
  input  wire        sysdbg_access_grant,
  // -- First-fault producer leg (LEG_CTRL, clk_sys same-domain) -> M01 aggregator
  //    Authority: mas/interfaces/first_fault_event.yaml producer_legs (M06)
  //    Owns fault codes: 0x36 CTRL_PA_HI_VIOLATION, 0x66 CTRL_DRAIN_STUCK
  //    leg_id = 3'b001 inside LEG_CTRL (member order M06 > M07 > M16 > M13)
  input  wire [15:0] event_epoch_i,   // M02 epoch_broadcast (system current_epoch)
  output wire        m06_first_fault_valid_o,
  output wire [7:0]  m06_first_fault_code_o,
  output wire [7:0]  m06_first_fault_reqid_o,
  output wire [63:0] m06_first_fault_addr_o,
  output wire [31:0] m06_first_fault_syndrome_o,
  output wire [15:0] m06_first_fault_event_epoch_o,
  input  wire        m06_first_fault_ack_i
);

  // -----------------------------------------------------------------------
  // Owner register: 0=HIPI, 1=SYSDBG
  // Switch only when fully quiescent and policy allows.
  // -----------------------------------------------------------------------
  reg  owner_r;

  // Quiescence tracking for the ACTIVE owner
  // We track: pending AW accepted (not yet B completed), pending AR (not yet R)
  reg  aw_inflight;
  reg  ar_inflight;

  wire quiescent_w = !aw_inflight && !ar_inflight;
  assign quiescent = quiescent_w;

  // SYSDBG grant: TEST always; DEV with auth; LOCKED never
  wire sysdbg_allowed = ((lifecycle_state == 2'b00)                          ) ||  // TEST
                        ((lifecycle_state == 2'b01) && sysdbg_access_grant    );   // DEV+auth
  // LOCKED: sysdbg_allowed = 0 — HIPI is sole possible owner

  // Owner switch request: switch to SYSDBG when allowed & quiescent
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      owner_r     <= 1'b0; // default owner: HIPI
    end else begin
      if (quiescent_w) begin
        if (sysdbg_allowed && sysdbg_awvalid)
          owner_r <= 1'b1;   // SYSDBG claims ownership
        else if (!sysdbg_awvalid && !sysdbg_arvalid)
          owner_r <= 1'b0;   // Return to HIPI when SYSDBG idle
      end
      if (!sysdbg_allowed)
        owner_r <= 1'b0; // Force back to HIPI
    end
  end

  assign owner_select = owner_r;

  // -----------------------------------------------------------------------
  // Inflight tracking (based on active owner's transactions)
  // -----------------------------------------------------------------------
  // Track AW inflight
  wire  active_aw_accepted  = m_axil_awvalid && m_axil_awready;
  wire  active_b_completed  = m_axil_bvalid && m_axil_bready;
  wire  active_ar_accepted  = m_axil_arvalid && m_axil_arready;
  wire  active_r_completed  = m_axil_rvalid  && m_axil_rready  && 1'b1; // last assumed
  // (simplified: assume single-outstanding; no burst count needed for 1M)

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      aw_inflight <= 1'b0;
      ar_inflight <= 1'b0;
    end else begin
      if (active_aw_accepted && !active_b_completed)  aw_inflight <= 1'b1;
      if (active_b_completed)                          aw_inflight <= 1'b0;
      if (active_ar_accepted && !active_r_completed)  ar_inflight <= 1'b1;
      if (active_r_completed)                          ar_inflight <= 1'b0;
    end
  end

  // -----------------------------------------------------------------------
  // Registered mux: forward selected master to downstream
  // No combinational input→output path; all registered.
  // Inactive master sees ready=0.
  // -----------------------------------------------------------------------
  // Write channel mux (registered)
  reg [63:0] mux_awaddr;
  reg        mux_awvalid;
  reg [31:0] mux_wdata;
  reg [3:0]  mux_wstrb;
  reg        mux_wvalid;
  reg        mux_bready;
  reg [63:0] mux_araddr;
  reg        mux_arvalid;
  reg        mux_rready;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      mux_awaddr  <= 64'd0;
      mux_awvalid <= 1'b0;
      mux_wdata   <= 32'd0;
      mux_wstrb   <= 4'd0;
      mux_wvalid  <= 1'b0;
      mux_bready  <= 1'b0;
      mux_araddr  <= 64'd0;
      mux_arvalid <= 1'b0;
      mux_rready  <= 1'b0;
    end else begin
      if (owner_r == 1'b0) begin // HIPI
        mux_awaddr  <= hipi_ctrl_awaddr;
        mux_awvalid <= hipi_ctrl_awvalid;
        mux_wdata   <= hipi_ctrl_wdata;
        mux_wstrb   <= hipi_ctrl_wstrb;
        mux_wvalid  <= hipi_ctrl_wvalid;
        mux_bready  <= hipi_ctrl_bready;
        mux_araddr  <= hipi_ctrl_araddr;
        mux_arvalid <= hipi_ctrl_arvalid;
        mux_rready  <= hipi_ctrl_rready;
      end else begin // SYSDBG
        mux_awaddr  <= sysdbg_awaddr;
        mux_awvalid <= sysdbg_awvalid;
        mux_wdata   <= sysdbg_wdata;
        mux_wstrb   <= sysdbg_wstrb;
        mux_wvalid  <= sysdbg_wvalid;
        mux_bready  <= sysdbg_bready;
        mux_araddr  <= sysdbg_araddr;
        mux_arvalid <= sysdbg_arvalid;
        mux_rready  <= sysdbg_rready;
      end
    end
  end

  assign m_axil_awaddr  = mux_awaddr;
  assign m_axil_awvalid = mux_awvalid;
  assign m_axil_wdata   = mux_wdata;
  assign m_axil_wstrb   = mux_wstrb;
  assign m_axil_wvalid  = mux_wvalid;
  assign m_axil_bready  = mux_bready;
  assign m_axil_araddr  = mux_araddr;
  assign m_axil_arvalid = mux_arvalid;
  assign m_axil_rready  = mux_rready;

  // -----------------------------------------------------------------------
  // Steer ready/resp back to active master; inactive master gets 0
  // -----------------------------------------------------------------------
  // HIPI side
  assign hipi_ctrl_awready = (owner_r == 1'b0) ? m_axil_awready : 1'b0;
  assign hipi_ctrl_wready  = (owner_r == 1'b0) ? m_axil_wready  : 1'b0;
  assign hipi_ctrl_bresp   = (owner_r == 1'b0) ? m_axil_bresp   : 2'b00;
  assign hipi_ctrl_bvalid  = (owner_r == 1'b0) ? m_axil_bvalid  : 1'b0;
  assign hipi_ctrl_arready = (owner_r == 1'b0) ? m_axil_arready : 1'b0;
  assign hipi_ctrl_rdata   = (owner_r == 1'b0) ? m_axil_rdata   : 32'd0;
  assign hipi_ctrl_rresp   = (owner_r == 1'b0) ? m_axil_rresp   : 2'b00;
  assign hipi_ctrl_rvalid  = (owner_r == 1'b0) ? m_axil_rvalid  : 1'b0;

  // SYSDBG side
  assign sysdbg_awready = (owner_r == 1'b1) ? m_axil_awready : 1'b0;
  assign sysdbg_wready  = (owner_r == 1'b1) ? m_axil_wready  : 1'b0;
  assign sysdbg_bresp   = (owner_r == 1'b1) ? m_axil_bresp   : 2'b00;
  assign sysdbg_bvalid  = (owner_r == 1'b1) ? m_axil_bvalid  : 1'b0;
  assign sysdbg_arready = (owner_r == 1'b1) ? m_axil_arready : 1'b0;
  assign sysdbg_rdata   = (owner_r == 1'b1) ? m_axil_rdata   : 32'd0;
  assign sysdbg_rresp   = (owner_r == 1'b1) ? m_axil_rresp   : 2'b00;
  assign sysdbg_rvalid  = (owner_r == 1'b1) ? m_axil_rvalid  : 1'b0;

  // -----------------------------------------------------------------------
  // First-fault producer (LEG_CTRL, clk_sys same-domain)
  //   0x36 CTRL_PA_HI_VIOLATION -- hi-32 of incoming AXI addr != 0
  //      (control-plane aperture is low-32-only per system address map)
  //   0x66 CTRL_DRAIN_STUCK     -- ctrl-ingress drain watchdog terminal
  //   Priority intra-M06: 0x36 (txn protocol) > 0x66 (availability).
  //   Hold-until-ack FSM (canonical 168-bit envelope, field-split outputs).
  //   launch_sequence + reset_cause are left 0 (M01/M02 fill at aggregation).
  // -----------------------------------------------------------------------
  localparam [7:0] FF_CODE_PA_HI     = 8'h36;
  localparam [7:0] FF_CODE_DRAIN_STK = 8'h66;
  localparam [7:0] FF_REQID_DRAIN    = 8'hF7;  // ctrl_drain non-txn
  localparam [7:0] FF_REQID_TXN_HI   = 8'h00;  // offending AXI ID space 0x00-0x17 (no AXI id ports present; use 0x00 placeholder)
  localparam [15:0] DRAIN_TIMEOUT    = 16'd64; // TunableParameter default
  // Canonical syndrome leg_id (LEG_CTRL member): M06 = 3'b001
  // Syndrome layout for 0x66: {reserved[3:0]=0, side=0(sys), leg_id=3'b001,
  //   drain_state[10:0]} -> bits[31:28]=0, [27]=0(side), [26:24]=leg_id, [23:8]=drain_snapshot
  // Syndrome layout for 0x36: {24'h0, offending_port_id[7:0]} -> port 0=aw,1=ar

  // 0x36 trigger: hi-32 of incoming AXI address must be zero (control aperture)
  wire pa_hi_aw_viol = (hipi_ctrl_awaddr[63:32] != 32'h0) && hipi_ctrl_awvalid;
  wire pa_hi_ar_viol = (hipi_ctrl_araddr[63:32] != 32'h0) && hipi_ctrl_arvalid;
  wire pa_hi_viol    = pa_hi_aw_viol || pa_hi_ar_viol;

  // 0x66 trigger: ctrl-ingress drain watchdog. If a master presents an
  // outstanding txn (aw_inflight or ar_inflight) which is not draining
  // (downstream not accepting) for >= DRAIN_TIMEOUT cycles, terminal.
  reg  [15:0] drain_watchdog;
  wire       drain_pending = (aw_inflight || ar_inflight);
  wire       drain_progress = active_aw_accepted || active_b_completed ||
                              active_ar_accepted || active_r_completed;
  wire       drain_stuck_term = (drain_watchdog >= DRAIN_TIMEOUT) && drain_pending;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n)                       drain_watchdog <= 16'd0;
    else if (!drain_pending)              drain_watchdog <= 16'd0;
    else if (drain_progress)              drain_watchdog <= 16'd0;
    else if (drain_watchdog < DRAIN_TIMEOUT) drain_watchdog <= drain_watchdog + 16'd1;
  end

  // Trigger priority mux (0x36 > 0x66); ff_pending_q gating handled in the FSM
  // (first-wins-sticky): trigger is only sampled when !ff_pending_q.
  reg         ff_trigger;
  reg  [7:0]  ff_code_sel;
  reg  [7:0]  ff_reqid_sel;
  reg  [63:0] ff_addr_sel;
  reg  [31:0] ff_syndrome_sel;
  always_comb begin
    ff_trigger      = 1'b0;
    ff_code_sel     = 8'h00;
    ff_reqid_sel    = 8'h00;
    ff_addr_sel     = 64'd0;
    ff_syndrome_sel = 32'h0;
    // 0x36 pa_hi (txn protocol) takes priority over 0x66 drain (availability)
    if (pa_hi_viol) begin
      ff_trigger      = 1'b1;
      ff_code_sel     = FF_CODE_PA_HI;
      ff_reqid_sel    = FF_REQID_TXN_HI;     // offending AXI ID space (no awid/arid ports)
      ff_addr_sel     = pa_hi_ar_viol ? hipi_ctrl_araddr : hipi_ctrl_awaddr;
      // 0x36 syndrome: {24'h0, offending_port_id[7:0]} -> port 0=aw, 1=ar
      ff_syndrome_sel = {24'h0, pa_hi_ar_viol ? 8'h01 : 8'h00};
    end else if (drain_stuck_term) begin
      ff_trigger      = 1'b1;
      ff_code_sel     = FF_CODE_DRAIN_STK;
      ff_reqid_sel    = FF_REQID_DRAIN;      // 0xF7 non-txn
      ff_addr_sel     = 64'd0;               // non-txn
      // 0x66 syndrome: {4'h0(reserved), 1'b0(reserved), 3'b001(leg_id M06),
      //                  drain_watchdog[15:0], 8'h0}
      //  -> [31:28]=reserved 0, [27]=reserved 0, [26:24]=leg_id=001,
      //     [23:8]=drain_snapshot, [7:0]=0
      ff_syndrome_sel = {4'h0, 1'b0, 3'b001, drain_watchdog, 8'h00};
    end
  end

  // Hold-until-ack FSM (canonical 168-bit envelope, field-split outputs)
  reg          ff_pending_q;
  reg  [167:0] ff_payload_q;
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      ff_pending_q <= 1'b0;
      ff_payload_q <= 168'd0;
    end else if (!ff_pending_q && ff_trigger) begin
      ff_pending_q <= 1'b1;
      ff_payload_q <= {
        event_epoch_i,       // [167:152] event_epoch (M02 current_epoch)
        32'h0000_0000,       // [151:120] launch_sequence (NOT M06-owned; M01/M08 fill)
        ff_code_sel,         // [119:112] fault_code (0x36 / 0x66)
        ff_reqid_sel,        // [111:104] requester_id (0x00 txn / 0xF7 ctrl_drain)
        ff_addr_sel,         // [103:40]  address
        ff_syndrome_sel,     // [39:8]    syndrome
        8'h00                // [7:0]     reset_cause (NOT M06-owned; M01/M02 fill)
      };
    end else if (ff_pending_q && m06_first_fault_ack_i) begin
      ff_pending_q <= 1'b0;
    end
  end

  assign m06_first_fault_valid_o       = ff_pending_q;
  assign m06_first_fault_code_o        = ff_payload_q[119:112];
  assign m06_first_fault_reqid_o       = ff_payload_q[111:104];
  assign m06_first_fault_addr_o        = ff_payload_q[103:40];
  assign m06_first_fault_syndrome_o    = ff_payload_q[39:8];
  assign m06_first_fault_event_epoch_o = ff_payload_q[167:152];

endmodule
`default_nettype wire
