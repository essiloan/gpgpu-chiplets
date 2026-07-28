// system_csr.sv  --  M05
// 4x4KiB register pages (identity/completion-fault/system-ctrl/RAS-audit).
// Page 0: 0x4000_0000, Page 2: 0x4000_2000, Page 3: 0x4000_3000, Page 4: 0x4000_4000.
// Page 1 (0x4000_1000) is owned by M08 gpgpu_cmd_csr_adapter — NOT decoded here.
// AXI4-Lite slave: 64-bit address, 32-bit data.
// Authority: architecture/contracts/modules/mgmt/m05_system_csr.json
`default_nettype none
`timescale 1ns/1ps

module system_csr (
  input  wire        clk_sys,
  input  wire        rst_sys_n,
  // AXI4-Lite slave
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
  // Interrupt output
  output wire        irq,
  // Status inputs
  input  wire        completion_pending,
  input  wire        first_fault_valid,
  input  wire [167:0] first_fault_snapshot,
  input  wire        ras_alert_pending,
  input  wire [2:0]  activity_state,
  input  wire [1:0]  lifecycle_state,
  input  wire [7:0]  boot_status,
  input  wire [63:0] counter_snapshot_data,
  input  wire        counter_snapshot_valid,
  // Config outputs
  output wire [2:0]  irq_mask,
  output wire        snapshot_request,
  output wire [31:0] snapshot_sequence
);

  // -----------------------------------------------------------------------
  // AXI4-Lite response encodings
  // -----------------------------------------------------------------------
  localparam AXI_OKAY   = 2'b00;
  localparam AXI_SLVERR = 2'b10;
  localparam AXI_DECERR = 2'b11;

  // -----------------------------------------------------------------------
  // Page base addresses
  // -----------------------------------------------------------------------
  localparam [63:0] PAGE0_BASE = 64'h0000_0000_4000_0000;
  localparam [63:0] PAGE2_BASE = 64'h0000_0000_4000_2000;
  localparam [63:0] PAGE3_BASE = 64'h0000_0000_4000_3000;
  localparam [63:0] PAGE4_BASE = 64'h0000_0000_4000_4000;
  localparam [63:0] PAGE_MASK  = 64'h0000_0000_0000_0FFF;

  // -----------------------------------------------------------------------
  // Write path registers
  // -----------------------------------------------------------------------
  reg [2:0]  irq_mask_r;
  reg        snap_req_r;
  reg [31:0] snap_seq_r;
  // Snapshot data (captured from external source when counter_snapshot_valid)
  reg [63:0] snap_data_r;

  // -----------------------------------------------------------------------
  // AXI4-Lite write state machine
  // AW and W accepted independently; response issued when both consumed.
  // -----------------------------------------------------------------------
  reg        aw_pending;
  reg [63:0] aw_addr_r;
  reg        w_pending;
  reg [31:0] w_data_r;
  reg [3:0]  w_strb_r;
  reg        b_valid_r;
  reg [1:0]  b_resp_r;

  // AW acceptance
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      aw_pending <= 1'b0;
      aw_addr_r  <= 64'd0;
    end else begin
      if (s_axil_awvalid && !aw_pending) begin
        aw_pending <= 1'b1;
        aw_addr_r  <= s_axil_awaddr;
      end else if (aw_pending && w_pending && !b_valid_r) begin
        aw_pending <= 1'b0;
      end
    end
  end
  assign s_axil_awready = !aw_pending;

  // W acceptance
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      w_pending <= 1'b0;
      w_data_r  <= 32'd0;
      w_strb_r  <= 4'd0;
    end else begin
      if (s_axil_wvalid && !w_pending) begin
        w_pending <= 1'b1;
        w_data_r  <= s_axil_wdata;
        w_strb_r  <= s_axil_wstrb;
      end else if (aw_pending && w_pending && !b_valid_r) begin
        w_pending <= 1'b0;
      end
    end
  end
  assign s_axil_wready = !w_pending;

  // Execute write and produce B response
  wire do_write = aw_pending && w_pending && !b_valid_r;

  function automatic [63:0] page_offset;
    input [63:0] addr;
    page_offset = addr & PAGE_MASK;
  endfunction

  function automatic [1:0] decode_page;
    input [63:0] addr;
    // Returns 0-3 for page 0,2,3,4; 4 for unmapped
    logic [63:0] base;
    base = addr & ~PAGE_MASK;
    if      (base == PAGE0_BASE) decode_page = 2'd0;
    else if (base == PAGE2_BASE) decode_page = 2'd1; // page2 -> idx1
    else if (base == PAGE3_BASE) decode_page = 2'd2;
    else if (base == PAGE4_BASE) decode_page = 2'd3;
    else                         decode_page = 2'd0; // will use unmapped flag
  endfunction

  wire [63:0] aw_base  = aw_addr_r & ~PAGE_MASK;
  wire        aw_mapped = (aw_base == PAGE0_BASE) || (aw_base == PAGE2_BASE) ||
                          (aw_base == PAGE3_BASE) || (aw_base == PAGE4_BASE);

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      b_valid_r    <= 1'b0;
      b_resp_r     <= AXI_OKAY;
      irq_mask_r   <= 3'd0;
      snap_req_r   <= 1'b0;
      snap_seq_r   <= 32'd0;
    end else begin
      snap_req_r <= 1'b0; // single-cycle pulse

      if (b_valid_r && s_axil_bready)
        b_valid_r <= 1'b0;

      if (do_write) begin
        b_valid_r <= 1'b1;
        if (!aw_mapped) begin
          b_resp_r <= AXI_DECERR;
        end else begin
          b_resp_r <= AXI_OKAY;
          // Page 3: system ctrl — only irq_mask is RW
          if ((aw_addr_r & ~PAGE_MASK) == PAGE3_BASE) begin
            case (page_offset(aw_addr_r))
              12'h000: begin
                // IRQ_MASK register: RW
                if (w_strb_r[0]) irq_mask_r[2:0] <= w_data_r[2:0];
              end
              default: b_resp_r <= AXI_SLVERR; // read-only or reserved
            endcase
          // Page 4: snapshot request
          end else if ((aw_addr_r & ~PAGE_MASK) == PAGE4_BASE) begin
            case (page_offset(aw_addr_r))
              12'h000: begin
                // SNAPSHOT_REQUEST: WO write-pulse
                snap_req_r <= 1'b1;
                snap_seq_r <= w_data_r;
              end
              default: b_resp_r <= AXI_SLVERR;
            endcase
          // Pages 0, 2: read-only
          end else begin
            b_resp_r <= AXI_SLVERR;
          end
        end
      end
    end
  end

  assign s_axil_bvalid = b_valid_r;
  assign s_axil_bresp  = b_resp_r;

  // Snapshot data capture
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) snap_data_r <= 64'd0;
    else if (counter_snapshot_valid) snap_data_r <= counter_snapshot_data;
  end

  // -----------------------------------------------------------------------
  // AXI4-Lite read path
  // -----------------------------------------------------------------------
  reg        ar_pending;
  reg [63:0] ar_addr_r;
  reg        r_valid_r;
  reg [31:0] r_data_r;
  reg [1:0]  r_resp_r;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      ar_pending <= 1'b0;
      ar_addr_r  <= 64'd0;
    end else begin
      if (s_axil_arvalid && !ar_pending) begin
        ar_pending <= 1'b1;
        ar_addr_r  <= s_axil_araddr;
      end else if (r_valid_r && s_axil_rready) begin
        ar_pending <= 1'b0;
      end
    end
  end
  assign s_axil_arready = !ar_pending;

  wire [63:0] ar_base   = ar_addr_r & ~PAGE_MASK;
  wire        ar_mapped = (ar_base == PAGE0_BASE) || (ar_base == PAGE2_BASE) ||
                          (ar_base == PAGE3_BASE) || (ar_base == PAGE4_BASE);

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      r_valid_r <= 1'b0;
      r_data_r  <= 32'd0;
      r_resp_r  <= AXI_OKAY;
    end else begin
      if (r_valid_r && s_axil_rready)
        r_valid_r <= 1'b0;

      if (ar_pending && !r_valid_r) begin
        r_valid_r <= 1'b1;
        r_data_r  <= 32'd0;
        if (!ar_mapped) begin
          r_resp_r <= AXI_DECERR;
        end else begin
          r_resp_r <= AXI_OKAY;
          if (ar_base == PAGE0_BASE) begin
            case (page_offset(ar_addr_r))
              12'h000: r_data_r <= 32'hBABE_0001; // vendor/device
              12'h004: r_data_r <= 32'h0000_0001; // revision
              default: r_data_r <= 32'd0;
            endcase
          end else if (ar_base == PAGE2_BASE) begin
            case (page_offset(ar_addr_r))
              12'h000: r_data_r <= {31'd0, completion_pending};
              12'h004: r_data_r <= {31'd0, first_fault_valid};
              // First-fault snapshot: 168 bits exposed as 6 x 32-bit words
              12'h008: r_data_r <= first_fault_snapshot[31:0];
              12'h00C: r_data_r <= first_fault_snapshot[63:32];
              12'h010: r_data_r <= first_fault_snapshot[95:64];
              12'h014: r_data_r <= first_fault_snapshot[127:96];
              12'h018: r_data_r <= first_fault_snapshot[159:128];
              12'h01C: r_data_r <= {16'd0, first_fault_snapshot[167:152]};
              default: r_data_r <= 32'd0;
            endcase
          end else if (ar_base == PAGE3_BASE) begin
            case (page_offset(ar_addr_r))
              12'h000: r_data_r <= {29'd0, activity_state};
              12'h004: r_data_r <= {30'd0, lifecycle_state};
              12'h008: r_data_r <= {24'd0, boot_status};
              12'h00C: r_data_r <= {31'd0, ras_alert_pending};
              12'h010: r_data_r <= {29'd0, irq_mask_r};
              // IRQ_STATUS live derived view
              12'h014: r_data_r <= {29'd0,
                                    ras_alert_pending   & irq_mask_r[2],
                                    first_fault_valid   & irq_mask_r[1],
                                    completion_pending  & irq_mask_r[0]};
              default: r_data_r <= 32'd0;
            endcase
          end else begin // PAGE4_BASE
            case (page_offset(ar_addr_r))
              12'h000: r_data_r <= snap_seq_r;
              12'h004: r_data_r <= snap_data_r[31:0];
              12'h008: r_data_r <= snap_data_r[63:32];
              default: r_data_r <= 32'd0;
            endcase
          end
        end
      end
    end
  end

  assign s_axil_rvalid = r_valid_r;
  assign s_axil_rdata  = r_data_r;
  assign s_axil_rresp  = r_resp_r;

  // -----------------------------------------------------------------------
  // IRQ: level output; equation per contract
  // irq = |( irq_mask & {ras_alert_pending, first_fault_valid, completion_pending} )
  // -----------------------------------------------------------------------
  assign irq = |(irq_mask_r & {ras_alert_pending, first_fault_valid, completion_pending});

  // -----------------------------------------------------------------------
  // Config outputs
  // -----------------------------------------------------------------------
  assign irq_mask        = irq_mask_r;
  assign snapshot_request = snap_req_r;
  assign snapshot_sequence = snap_seq_r;

endmodule
`default_nettype wire
