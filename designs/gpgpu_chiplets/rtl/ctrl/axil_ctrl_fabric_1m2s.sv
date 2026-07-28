// axil_ctrl_fabric_1m2s.sv  --  M07
// 1-master x 2-slave AXI4-Lite fabric.  Full 64-bit decode.
// Slave 0 (M05 system_csr): pages 0,2,3,4 (0x4000_0000..0x4000_0FFF, 0x4000_2000..0x4000_4FFF)
// Slave 1 (M08 gpgpu_cmd_csr_adapter): page 1 (0x4000_1000..0x4000_1FFF)
// Default-deny: DECERR for all other addresses.
// No combinational input-output path (registered decode).
// Authority: architecture/contracts/modules/mgmt/m07_axil_ctrl_fabric_1m2s.json
`default_nettype none
`timescale 1ns/1ps

module axil_ctrl_fabric_1m2s (
  input  wire        clk_sys,
  input  wire        rst_sys_n,
  // Upstream slave port (from M06)
  input  wire [63:0] s_axil_awaddr,
  input  wire        s_axil_awvalid,
  output wire        s_axil_awready,
  input  wire [31:0] s_axil_wdata,
  input  wire [3:0]  s_axil_wstrb,
  input  wire        s_axil_wvalid,
  output wire        s_axil_wready,
  output wire [1:0]  s_axil_bresp,
  output wire        s_axil_bvalid,
  input  wire        s_axil_bready,
  input  wire [63:0] s_axil_araddr,
  input  wire        s_axil_arvalid,
  output wire        s_axil_arready,
  output wire [31:0] s_axil_rdata,
  output wire [1:0]  s_axil_rresp,
  output wire        s_axil_rvalid,
  input  wire        s_axil_rready,
  // Slave 0 master port (to M05)
  output wire [63:0] m0_axil_awaddr,
  output wire        m0_axil_awvalid,
  input  wire        m0_axil_awready,
  output wire [31:0] m0_axil_wdata,
  output wire [3:0]  m0_axil_wstrb,
  output wire        m0_axil_wvalid,
  input  wire        m0_axil_wready,
  input  wire [1:0]  m0_axil_bresp,
  input  wire        m0_axil_bvalid,
  output wire        m0_axil_bready,
  output wire [63:0] m0_axil_araddr,
  output wire        m0_axil_arvalid,
  input  wire        m0_axil_arready,
  input  wire [31:0] m0_axil_rdata,
  input  wire [1:0]  m0_axil_rresp,
  input  wire        m0_axil_rvalid,
  output wire        m0_axil_rready,
  // Slave 1 master port (to M08 gpgpu_cmd_csr_adapter)
  output wire [63:0] m1_axil_awaddr,
  output wire        m1_axil_awvalid,
  input  wire        m1_axil_awready,
  output wire [31:0] m1_axil_wdata,
  output wire [3:0]  m1_axil_wstrb,
  output wire        m1_axil_wvalid,
  input  wire        m1_axil_wready,
  input  wire [1:0]  m1_axil_bresp,
  input  wire        m1_axil_bvalid,
  output wire        m1_axil_bready,
  output wire [63:0] m1_axil_araddr,
  output wire        m1_axil_arvalid,
  input  wire        m1_axil_arready,
  input  wire [31:0] m1_axil_rdata,
  input  wire [1:0]  m1_axil_rresp,
  input  wire        m1_axil_rvalid,
  output wire        m1_axil_rready,
  // -- First-fault producer leg (LEG_CTRL, clk_sys same-domain) -> M01 aggregator
  //    Authority: mas/interfaces/first_fault_event.yaml producer_legs (M07)
  //    Owns fault code: 0x67 CTRL_FABRIC_WATCHDOG
  //    leg_id = 3'b010 inside LEG_CTRL (member order M06 > M07 > M16 > M13)
  input  wire [15:0] event_epoch_i,   // M02 epoch_broadcast (system current_epoch)
  output wire        m07_first_fault_valid_o,
  output wire [7:0]  m07_first_fault_code_o,
  output wire [7:0]  m07_first_fault_reqid_o,
  output wire [63:0] m07_first_fault_addr_o,
  output wire [31:0] m07_first_fault_syndrome_o,
  output wire [15:0] m07_first_fault_event_epoch_o,
  input  wire        m07_first_fault_ack_i
);

  // -----------------------------------------------------------------------
  // Address decode (full 64-bit — no truncation to 32)
  // -----------------------------------------------------------------------
  // Slave 0 ranges: 0x4000_0000..0x4000_0FFF, 0x4000_2000..0x4000_4FFF
  // Slave 1 range:  0x4000_1000..0x4000_1FFF
  localparam [63:0] S0_R0_BASE = 64'h0000_0000_4000_0000;
  localparam [63:0] S0_R0_TOP  = 64'h0000_0000_4000_0FFF;
  localparam [63:0] S0_R1_BASE = 64'h0000_0000_4000_2000;
  localparam [63:0] S0_R1_TOP  = 64'h0000_0000_4000_4FFF;
  localparam [63:0] S1_R0_BASE = 64'h0000_0000_4000_1000;
  localparam [63:0] S1_R0_TOP  = 64'h0000_0000_4000_1FFF;

  function automatic [1:0] decode_addr;
    input [63:0] addr;
    // Returns: 2'b00 = slave 0, 2'b01 = slave 1, 2'b11 = default deny
    if ((addr >= S0_R0_BASE && addr <= S0_R0_TOP) ||
        (addr >= S0_R1_BASE && addr <= S0_R1_TOP))
      decode_addr = 2'b00;
    else if (addr >= S1_R0_BASE && addr <= S1_R0_TOP)
      decode_addr = 2'b01;
    else
      decode_addr = 2'b11;
  endfunction

  // -----------------------------------------------------------------------
  // Write path state machine
  // -----------------------------------------------------------------------
  typedef enum logic [1:0] {
    WS_IDLE   = 2'b00,
    WS_ACTIVE = 2'b01,
    WS_ERR    = 2'b10
  } wstate_t;

  wstate_t wstate;

  reg [63:0] aw_addr_r;
  reg [1:0]  aw_sel_r;   // decoded slave select
  reg        aw_pend;
  reg        w_pend;
  reg [31:0] w_data_r;
  reg [3:0]  w_strb_r;
  reg        b_valid_r;
  reg [1:0]  b_resp_r;

  // AW acceptance (accept when idle)
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      aw_pend   <= 1'b0;
      aw_addr_r <= 64'd0;
      aw_sel_r  <= 2'b11;
    end else begin
      if (s_axil_awvalid && !aw_pend) begin
        aw_pend   <= 1'b1;
        aw_addr_r <= s_axil_awaddr;
        aw_sel_r  <= decode_addr(s_axil_awaddr);
      end else if (aw_pend && w_pend && b_valid_r && s_axil_bready) begin
        aw_pend <= 1'b0;
      end
    end
  end
  assign s_axil_awready = !aw_pend;

  // W acceptance
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      w_pend  <= 1'b0;
      w_data_r<= 32'd0;
      w_strb_r<= 4'd0;
    end else begin
      if (s_axil_wvalid && !w_pend) begin
        w_pend   <= 1'b1;
        w_data_r <= s_axil_wdata;
        w_strb_r <= s_axil_wstrb;
      end else if (aw_pend && w_pend && b_valid_r && s_axil_bready) begin
        w_pend <= 1'b0;
      end
    end
  end
  assign s_axil_wready = !w_pend;

  // B generation
  wire do_write = aw_pend && w_pend && !b_valid_r;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      b_valid_r <= 1'b0;
      b_resp_r  <= 2'b00;
    end else begin
      if (b_valid_r && s_axil_bready)
        b_valid_r <= 1'b0;
      if (do_write) begin
        b_valid_r <= 1'b1;
        case (aw_sel_r)
          2'b00: b_resp_r <= m0_axil_bvalid ? m0_axil_bresp : 2'b00;
          2'b01: b_resp_r <= m1_axil_bvalid ? m1_axil_bresp : 2'b00;
          default: b_resp_r <= 2'b11; // DECERR
        endcase
      end
    end
  end

  assign s_axil_bvalid = b_valid_r;
  assign s_axil_bresp  = b_resp_r;

  // Route write to appropriate slave
  assign m0_axil_awaddr  = aw_addr_r;
  assign m0_axil_awvalid = (aw_sel_r == 2'b00) && aw_pend && w_pend && !b_valid_r;
  assign m0_axil_wdata   = w_data_r;
  assign m0_axil_wstrb   = w_strb_r;
  assign m0_axil_wvalid  = (aw_sel_r == 2'b00) && aw_pend && w_pend && !b_valid_r;
  assign m0_axil_bready  = (aw_sel_r == 2'b00) && b_valid_r;

  assign m1_axil_awaddr  = aw_addr_r;
  assign m1_axil_awvalid = (aw_sel_r == 2'b01) && aw_pend && w_pend && !b_valid_r;
  assign m1_axil_wdata   = w_data_r;
  assign m1_axil_wstrb   = w_strb_r;
  assign m1_axil_wvalid  = (aw_sel_r == 2'b01) && aw_pend && w_pend && !b_valid_r;
  assign m1_axil_bready  = (aw_sel_r == 2'b01) && b_valid_r;

  // -----------------------------------------------------------------------
  // Read path
  // -----------------------------------------------------------------------
  reg [63:0] ar_addr_r;
  reg [1:0]  ar_sel_r;
  reg        ar_pend;
  reg        r_valid_r;
  reg [31:0] r_data_r;
  reg [1:0]  r_resp_r;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      ar_pend   <= 1'b0;
      ar_addr_r <= 64'd0;
      ar_sel_r  <= 2'b11;
    end else begin
      if (s_axil_arvalid && !ar_pend) begin
        ar_pend   <= 1'b1;
        ar_addr_r <= s_axil_araddr;
        ar_sel_r  <= decode_addr(s_axil_araddr);
      end else if (r_valid_r && s_axil_rready) begin
        ar_pend <= 1'b0;
      end
    end
  end
  assign s_axil_arready = !ar_pend;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      r_valid_r <= 1'b0;
      r_data_r  <= 32'd0;
      r_resp_r  <= 2'b00;
    end else begin
      if (r_valid_r && s_axil_rready)
        r_valid_r <= 1'b0;
      if (ar_pend && !r_valid_r) begin
        case (ar_sel_r)
          2'b00: begin
            r_valid_r <= m0_axil_rvalid;
            r_data_r  <= m0_axil_rdata;
            r_resp_r  <= m0_axil_rresp;
          end
          2'b01: begin
            r_valid_r <= m1_axil_rvalid;
            r_data_r  <= m1_axil_rdata;
            r_resp_r  <= m1_axil_rresp;
          end
          default: begin
            r_valid_r <= 1'b1;
            r_data_r  <= 32'd0;
            r_resp_r  <= 2'b11; // DECERR
          end
        endcase
      end
    end
  end

  assign s_axil_rvalid = r_valid_r;
  assign s_axil_rdata  = r_data_r;
  assign s_axil_rresp  = r_resp_r;

  assign m0_axil_araddr  = ar_addr_r;
  assign m0_axil_arvalid = (ar_sel_r == 2'b00) && ar_pend && !r_valid_r;
  assign m0_axil_rready  = (ar_sel_r == 2'b00) && !r_valid_r;

  assign m1_axil_araddr  = ar_addr_r;
  assign m1_axil_arvalid = (ar_sel_r == 2'b01) && ar_pend && !r_valid_r;
  assign m1_axil_rready  = (ar_sel_r == 2'b01) && !r_valid_r;

  // -----------------------------------------------------------------------
  // First-fault producer (LEG_CTRL, clk_sys same-domain)
  //   0x67 CTRL_FABRIC_WATCHDOG -- per-slave service timeout terminal
  //   Per-slave outstanding counters (m0/m1) over write & read channels;
  //   when any slave's service timer >= CTRL_FABRIC_TIMEOUT (default 256),
  //   fire first-fault with offending slave_id, txn_kind, cycle_count.
  //   Hold-until-ack FSM (canonical 168-bit envelope, field-split outputs).
  //   launch_sequence + reset_cause left 0 (M01/M02 fill at aggregation).
  //   leg_id = 3'b010 inside LEG_CTRL.
  // -----------------------------------------------------------------------
  localparam [7:0]  FF_CODE_FAB_WD   = 8'h67;
  localparam [7:0]  FF_REQID_CTRL    = 8'hF7;  // ctrl_drain non-txn (per-slave watchdog)
  localparam [15:0] FABRIC_TIMEOUT   = 16'd256; // TunableParameter default
  // txn_kind encoding for syndrome[23:16]:
  //   0x01 = write (AW+W+B), 0x02 = read (AR+R)
  localparam [7:0]  TXN_KIND_WRITE   = 8'h01;
  localparam [7:0]  TXN_KIND_READ    = 8'h02;

  // Per-slave service timers: write (B outstanding), read (R outstanding)
  reg [15:0] srv_to_m0_w;
  reg [15:0] srv_to_m0_r;
  reg [15:0] srv_to_m1_w;
  reg [15:0] srv_to_m1_r;

  // m0 write outstanding while aw_pend && aw_sel_r==2'b00 (until b_valid_r handshake completes)
  wire m0_w_outstanding = aw_pend && (aw_sel_r == 2'b00);
  wire m1_w_outstanding = aw_pend && (aw_sel_r == 2'b01);
  wire m0_r_outstanding = ar_pend && (ar_sel_r == 2'b00) && !r_valid_r;
  wire m1_r_outstanding = ar_pend && (ar_sel_r == 2'b01) && !r_valid_r;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      srv_to_m0_w <= 16'd0;
      srv_to_m0_r <= 16'd0;
      srv_to_m1_w <= 16'd0;
      srv_to_m1_r <= 16'd0;
    end else begin
      // m0 write
      if (!m0_w_outstanding)                          srv_to_m0_w <= 16'd0;
      else if (m0_axil_bvalid && m0_axil_bready)      srv_to_m0_w <= 16'd0;
      else if (srv_to_m0_w < FABRIC_TIMEOUT)          srv_to_m0_w <= srv_to_m0_w + 16'd1;
      // m0 read
      if (!m0_r_outstanding)                          srv_to_m0_r <= 16'd0;
      else if (m0_axil_rvalid && m0_axil_rready)      srv_to_m0_r <= 16'd0;
      else if (srv_to_m0_r < FABRIC_TIMEOUT)          srv_to_m0_r <= srv_to_m0_r + 16'd1;
      // m1 write
      if (!m1_w_outstanding)                          srv_to_m1_w <= 16'd0;
      else if (m1_axil_bvalid && m1_axil_bready)      srv_to_m1_w <= 16'd0;
      else if (srv_to_m1_w < FABRIC_TIMEOUT)          srv_to_m1_w <= srv_to_m1_w + 16'd1;
      // m1 read
      if (!m1_r_outstanding)                          srv_to_m1_r <= 16'd0;
      else if (m1_axil_rvalid && m1_axil_rready)      srv_to_m1_r <= 16'd0;
      else if (srv_to_m1_r < FABRIC_TIMEOUT)          srv_to_m1_r <= srv_to_m1_r + 16'd1;
    end
  end

  // Per-slave/phase terminal conditions
  wire m0_w_term = (srv_to_m0_w >= FABRIC_TIMEOUT);
  wire m0_r_term = (srv_to_m0_r >= FABRIC_TIMEOUT);
  wire m1_w_term = (srv_to_m1_w >= FABRIC_TIMEOUT);
  wire m1_r_term = (srv_to_m1_r >= FABRIC_TIMEOUT);

  // Priority within M07 (intra-module): m0 > m1, write > read.
  // (LEG_CTRL intra-leg order M06 > M07 > M16 > M13 handles cross-module.)
  reg         ff_trigger;
  reg  [7:0]  ff_code_sel;
  reg  [7:0]  ff_reqid_sel;
  reg  [63:0] ff_addr_sel;
  reg  [31:0] ff_syndrome_sel;
  // Capture the offending slave addr at trigger
  wire [63:0] m0_w_offend_addr = aw_addr_r;
  wire [63:0] m0_r_offend_addr = ar_addr_r;
  wire [63:0] m1_w_offend_addr = aw_addr_r;
  wire [63:0] m1_r_offend_addr = ar_addr_r;

  always_comb begin
    ff_trigger      = 1'b0;
    ff_code_sel     = 8'h00;
    ff_reqid_sel    = 8'h00;
    ff_addr_sel     = 64'd0;
    ff_syndrome_sel = 32'h0;
    // Syndrome layout (per contract): {slave_id[7:0], txn_kind[7:0], cycle_count[15:0]}
    if (m0_w_term) begin
      ff_trigger      = 1'b1;
      ff_code_sel     = FF_CODE_FAB_WD;
      ff_reqid_sel    = FF_REQID_CTRL;
      ff_addr_sel     = m0_w_offend_addr;
      ff_syndrome_sel = {8'h00, TXN_KIND_WRITE, srv_to_m0_w};
    end else if (m0_r_term) begin
      ff_trigger      = 1'b1;
      ff_code_sel     = FF_CODE_FAB_WD;
      ff_reqid_sel    = FF_REQID_CTRL;
      ff_addr_sel     = m0_r_offend_addr;
      ff_syndrome_sel = {8'h00, TXN_KIND_READ, srv_to_m0_r};
    end else if (m1_w_term) begin
      ff_trigger      = 1'b1;
      ff_code_sel     = FF_CODE_FAB_WD;
      ff_reqid_sel    = FF_REQID_CTRL;
      ff_addr_sel     = m1_w_offend_addr;
      ff_syndrome_sel = {8'h01, TXN_KIND_WRITE, srv_to_m1_w};
    end else if (m1_r_term) begin
      ff_trigger      = 1'b1;
      ff_code_sel     = FF_CODE_FAB_WD;
      ff_reqid_sel    = FF_REQID_CTRL;
      ff_addr_sel     = m1_r_offend_addr;
      ff_syndrome_sel = {8'h01, TXN_KIND_READ, srv_to_m1_r};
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
        32'h0000_0000,       // [151:120] launch_sequence (NOT M07-owned; M01/M08 fill)
        ff_code_sel,         // [119:112] fault_code (0x67)
        ff_reqid_sel,        // [111:104] requester_id (0xF7 ctrl_drain non-txn)
        ff_addr_sel,         // [103:40]  offending slave pending addr
        ff_syndrome_sel,     // [39:8]    {slave_id, txn_kind, cycle_count}
        8'h00                // [7:0]     reset_cause (NOT M07-owned; M01/M02 fill)
      };
    end else if (ff_pending_q && m07_first_fault_ack_i) begin
      ff_pending_q <= 1'b0;
    end
  end

  assign m07_first_fault_valid_o       = ff_pending_q;
  assign m07_first_fault_code_o        = ff_payload_q[119:112];
  assign m07_first_fault_reqid_o       = ff_payload_q[111:104];
  assign m07_first_fault_addr_o        = ff_payload_q[103:40];
  assign m07_first_fault_syndrome_o    = ff_payload_q[39:8];
  assign m07_first_fault_event_epoch_o = ff_payload_q[167:152];

endmodule
`default_nettype wire
