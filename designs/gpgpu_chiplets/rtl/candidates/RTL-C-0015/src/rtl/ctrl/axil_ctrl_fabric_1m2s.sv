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
  output wire        m1_axil_rready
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

endmodule
`default_nettype wire
