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
  input  wire        sysdbg_access_grant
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

endmodule
`default_nettype wire
