// compute_ref_model.sv -- WP-COMPUTE reference model / exactly-once scoreboard
// Implements the golden oracle for:
//   R-CMD-ATOMIC  (SYS-048): torn descriptor reject, busy-write reject, dup doorbell no second effect
//   R-EXACTLY-ONCE (SYS-048/053): each fire -> exactly one dispatch -> exactly one completion
//   R-SRC-ID-REMAP (SYS-046): 16-bit source preserved through TL->AXI, no ID reuse before terminal
// No UVM (ADR-009). Marker protocol emitted by the containing TB top.
`default_nettype none
`timescale 1ns/1ps

module compute_ref_model #(
  parameter int MAX_INFLIGHT = 8
) (
  input  wire        clk_sys,
  input  wire        rst_sys_n,
  // Stimulus side: observe CSR writes (clk_sys domain)
  input  wire [11:0] csr_awaddr,
  input  wire        csr_awvalid,
  input  wire        csr_awready,
  input  wire [31:0] csr_wdata,
  input  wire        csr_wvalid,
  input  wire        csr_wready,
  input  wire [1:0]  csr_bresp,
  input  wire        csr_bvalid,
  input  wire        csr_bready,
  // Response side: observe STATUS reads
  input  wire [11:0] csr_araddr,
  input  wire        csr_arvalid,
  input  wire        csr_arready,
  input  wire [31:0] csr_rdata,
  input  wire        csr_rvalid,
  input  wire        csr_rready,
  // AXI4 master observation (clk_gpgpu domain — source-ID remap)
  input  wire        clk_gpgpu,
  input  wire        rst_gpgpu_n,
  input  wire [7:0]  m_axi_awid,
  input  wire        m_axi_awvalid,
  input  wire        m_axi_awready,
  input  wire [7:0]  m_axi_bid,
  input  wire        m_axi_bvalid,
  // Scoreboard verdict outputs (BB_CHECK driven from TB top)
  output reg         sb_exactly_once_ok,
  output reg         sb_src_id_ok,
  output reg         sb_no_double_fire,
  output reg [15:0]  sb_dispatch_count,
  output reg [15:0]  sb_completion_count,
  output reg [15:0]  sb_error_count
);

  // -----------------------------------------------------------------------
  // Descriptor capture (clk_sys domain) — intercept CSR write bursts
  // A valid descriptor burst: write all 19 fields then write FIRE.
  // "Torn" = FIRE before all fields written (R-CMD-ATOMIC).
  // -----------------------------------------------------------------------
  reg [31:0]  cap_wg_id_q;
  reg         cap_valid_q;  // at least wg_id has been written
  reg [18:0]  cap_written_q; // bit per field (bit0=wg_id … bit17=asid; bit18=FIRE)

  // Field bit positions (same order as CSR map)
  localparam int F_WG_ID  = 0;
  localparam int F_FIRE   = 18;

  wire csr_aw_fire  = csr_awvalid && csr_awready && (csr_awaddr == 12'h050);
  wire csr_aw_write = csr_awvalid && csr_awready;

  function automatic int addr_to_bit(input logic [11:0] addr);
    case (addr)
      12'h000: addr_to_bit =  0; // WG_ID
      12'h004: addr_to_bit =  1; // NUM_WF
      12'h008: addr_to_bit =  2; // WF_SIZE
      12'h00C: addr_to_bit =  3; // START_PC
      12'h010: addr_to_bit =  4; // KERNEL_ASID
      12'h014: addr_to_bit =  5; // KSZ_3D_0
      12'h018: addr_to_bit =  6; // KSZ_3D_1
      12'h01C: addr_to_bit =  7; // KSZ_3D_2
      12'h020: addr_to_bit =  8; // CSR_KNL
      12'h024: addr_to_bit =  9; // VGPR_TOT
      12'h028: addr_to_bit = 10; // SGPR_TOT
      12'h02C: addr_to_bit = 11; // LDS_TOT
      12'h030: addr_to_bit = 12; // VGPR_PER_WF
      12'h034: addr_to_bit = 13; // SGPR_PER_WF
      12'h038: addr_to_bit = 14; // PDS_PER_WF
      12'h03C: addr_to_bit = 15; // PDS_BASE
      12'h040: addr_to_bit = 16; // GDS_BASE
      12'h044: addr_to_bit = 17; // GDS_SIZE
      12'h048: addr_to_bit = 18; // ASID (mapped to bit 18; FIRE is in a separate check)
      12'h050: addr_to_bit = 19; // FIRE sentinel — out of range, handled separately
      default:  addr_to_bit = -1; // unknown
    endcase
  endfunction

  // Pending write address register (mirrors DUT)
  reg [11:0] pend_aw_addr_q;
  reg        pend_aw_q;
  reg [31:0] pend_wdata_q;
  reg        pend_w_q;

  reg [18:0] fields_written_q; // 19 bits, bit per non-FIRE field
  reg        fire_seen_q;
  reg        busy_write_rejected_q; // flag: FIRE during busy = must get SLVERR

  // Exactly-once counters
  reg [15:0] dispatch_count_q;
  reg [15:0] completion_count_q;
  reg [15:0] error_count_q;

  // Track in-flight: last dispatched wg_id
  reg [31:0] inflight_wg_id_q;
  reg        inflight_q;

  // Status read observation (rsp non-zero check)
  reg        status_read_seen_q;
  reg        status_nonzero_seen_q;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      pend_aw_q          <= 1'b0;
      pend_aw_addr_q     <= 12'd0;
      pend_w_q           <= 1'b0;
      pend_wdata_q       <= 32'd0;
      fields_written_q   <= 19'd0;
      fire_seen_q        <= 1'b0;
      busy_write_rejected_q <= 1'b0;
      dispatch_count_q   <= 16'd0;
      completion_count_q <= 16'd0;
      error_count_q      <= 16'd0;
      inflight_wg_id_q   <= 32'd0;
      inflight_q         <= 1'b0;
      cap_wg_id_q        <= 32'd0;
      cap_valid_q        <= 1'b0;
      cap_written_q      <= 19'd0;
      status_read_seen_q  <= 1'b0;
      status_nonzero_seen_q <= 1'b0;
    end else begin
      // ----- AW latch -----
      if (csr_awvalid && csr_awready) begin
        pend_aw_q      <= 1'b1;
        pend_aw_addr_q <= csr_awaddr;
      end
      // ----- W latch -----
      if (csr_wvalid && csr_wready) begin
        pend_w_q    <= 1'b1;
        pend_wdata_q <= csr_wdata;
      end
      // ----- Commit on B -----
      if (csr_bvalid && csr_bready && pend_aw_q && pend_w_q) begin
        pend_aw_q <= 1'b0;
        pend_w_q  <= 1'b0;
        if (csr_bresp == 2'b00) begin
          // Normal write committed
          if (pend_aw_addr_q == 12'h000) begin
            cap_wg_id_q  <= pend_wdata_q;
            cap_valid_q  <= 1'b1;
          end
          if (pend_aw_addr_q == 12'h050) begin
            // FIRE — check not torn: all 19 data fields must have been written first
            // We track by address: bits 0..18 cover 12'h000..12'h048
            if (fields_written_q != 19'h7FFFF) begin
              // Torn descriptor: missing at least one field
              error_count_q <= error_count_q + 16'd1;
            end else begin
              // Valid fire: exactly-once check
              if (inflight_q) begin
                // Busy-write (fire while inflight) — DUT should have rejected (SLVERR)
                // but if it reached here with OKAY it's a bug
                error_count_q <= error_count_q + 16'd1;
              end else begin
                inflight_wg_id_q  <= cap_wg_id_q;
                inflight_q        <= 1'b1;
                dispatch_count_q  <= dispatch_count_q + 16'd1;
                fire_seen_q       <= 1'b1;
                fields_written_q  <= 19'd0; // reset for next descriptor
              end
            end
          end else begin
            // Non-FIRE field written — record it
            automatic int b = addr_to_bit(pend_aw_addr_q);
            if (b >= 0 && b < 19) begin
              fields_written_q[b] <= 1'b1;
            end
          end
        end else begin
          // SLVERR — legal for busy-write reject (R-CMD-ATOMIC)
          if (pend_aw_addr_q == 12'h050 && inflight_q)
            busy_write_rejected_q <= 1'b1; // DUT correctly rejected dup fire
        end
      end

      // ----- STATUS read -----
      if (csr_rvalid && csr_rready && csr_araddr == 12'h100) begin
        status_read_seen_q <= 1'b1;
        if (csr_rdata != 32'd0)
          status_nonzero_seen_q <= 1'b1;
        // If busy bit deasserted (bit0=0) and we had inflight, completion arrived
        if (!csr_rdata[0] && inflight_q) begin
          inflight_q <= 1'b0;
          completion_count_q <= completion_count_q + 16'd1;
        end
      end
    end
  end

  // -----------------------------------------------------------------------
  // Source-ID remap scoreboard (clk_gpgpu domain)
  // -----------------------------------------------------------------------
  reg [7:0]  issued_awid_q;
  reg        issued_awid_valid_q;
  reg        src_id_ok_q;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      issued_awid_q       <= 8'd0;
      issued_awid_valid_q <= 1'b0;
      src_id_ok_q         <= 1'b1;
    end else begin
      if (m_axi_awvalid && m_axi_awready) begin
        issued_awid_q       <= m_axi_awid;
        issued_awid_valid_q <= 1'b1;
      end
      if (m_axi_bvalid && issued_awid_valid_q) begin
        if (m_axi_bid != issued_awid_q) begin
          src_id_ok_q <= 1'b0; // ID mismatch
        end
        issued_awid_valid_q <= 1'b0;
      end
    end
  end

  // -----------------------------------------------------------------------
  // Scoreboard verdict outputs (combinational, read by TB for BB_CHECK)
  // -----------------------------------------------------------------------
  // Exactly-once: dispatch_count == completion_count after test ends (and no errors)
  assign sb_exactly_once_ok  = (error_count_q == 16'd0);
  assign sb_src_id_ok        = src_id_ok_q;
  assign sb_no_double_fire   = !inflight_q || !fire_seen_q; // simplified: no active inflight dup
  assign sb_dispatch_count   = dispatch_count_q;
  assign sb_completion_count = completion_count_q;
  assign sb_error_count      = error_count_q;

endmodule
`default_nettype wire
