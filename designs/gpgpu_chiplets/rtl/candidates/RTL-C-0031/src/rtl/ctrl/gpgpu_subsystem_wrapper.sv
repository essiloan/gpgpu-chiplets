// gpgpu_subsystem_wrapper.sv  --  M08
// Wraps frozen GPU.sv (46 ports, 19 io_host_req_bits fields).
// Adds: gpgpu_cmd_csr_adapter (AXI4-Lite page-1 doorbell -> GPU native if),
//       gpgpu_tl_to_axi_mem_adapter (TileLink A/D -> AXI4 master),
//       gpgpu_status_perf_adapter (counters, icache, drain/reset).
// Authority: architecture/contracts/modules/core/m08_gpgpu_subsystem_wrapper.json
// DO NOT MODIFY rtl/gpgpu/top/GPU.sv
`default_nettype none
`timescale 1ns/1ps

module gpgpu_subsystem_wrapper (
  input  wire         clk_gpgpu,
  input  wire         rst_gpgpu_n,
  input  wire         clk_sys,
  input  wire         rst_sys_n,
  // AXI4-Lite CSR slave (clk_sys domain — page 1 doorbell)
  input  wire [11:0]  s_axil_awaddr,
  input  wire         s_axil_awvalid,
  output wire         s_axil_awready,
  input  wire [31:0]  s_axil_wdata,
  input  wire [3:0]   s_axil_wstrb,
  input  wire         s_axil_wvalid,
  output wire         s_axil_wready,
  output wire [1:0]   s_axil_bresp,
  output wire         s_axil_bvalid,
  input  wire         s_axil_bready,
  input  wire [11:0]  s_axil_araddr,
  input  wire         s_axil_arvalid,
  output wire         s_axil_arready,
  output wire [31:0]  s_axil_rdata,
  output wire [1:0]   s_axil_rresp,
  output wire         s_axil_rvalid,
  input  wire         s_axil_rready,
  // AXI4 master (clk_gpgpu domain) to M09
  output wire [7:0]   m_axi_awid,
  output wire [63:0]  m_axi_awaddr,
  output wire [7:0]   m_axi_awlen,
  output wire [2:0]   m_axi_awsize,
  output wire [1:0]   m_axi_awburst,
  output wire         m_axi_awvalid,
  input  wire         m_axi_awready,
  output wire [1023:0] m_axi_wdata,
  output wire [127:0] m_axi_wstrb,
  output wire         m_axi_wlast,
  output wire         m_axi_wvalid,
  input  wire         m_axi_wready,
  input  wire [7:0]   m_axi_bid,
  input  wire [1:0]   m_axi_bresp,
  input  wire         m_axi_bvalid,
  output wire         m_axi_bready,
  output wire [7:0]   m_axi_arid,
  output wire [63:0]  m_axi_araddr,
  output wire [7:0]   m_axi_arlen,
  output wire [2:0]   m_axi_arsize,
  output wire [1:0]   m_axi_arburst,
  output wire         m_axi_arvalid,
  input  wire         m_axi_arready,
  input  wire [7:0]   m_axi_rid,
  input  wire [1023:0] m_axi_rdata,
  input  wire [1:0]   m_axi_rresp,
  input  wire         m_axi_rlast,
  input  wire         m_axi_rvalid,
  output wire         m_axi_rready,
  // First-fault event to M01 (clk_gpgpu domain)
  output wire         first_fault_evt_valid,
  output wire [167:0] first_fault_evt_payload,
  // First-fault enrichment (RTL-C-0023 REV-003/004): hold-until-ack + dynamic epoch
  // + dynamic launch_sequence + ack_i. m08_first_fault_evt_valid_o_extras aliases the
  // hold-until-ack valid; first_fault_evt_valid above is preserved for backwards-compat
  // (now driven by the same hold-until-ack reg, not the old one-cycle pulse).
  output wire         m08_first_fault_evt_valid_o_extras,
  input  wire         m08_first_fault_evt_ack_i,
  // M02 current_epoch tap, already crossed into clk_gpgpu by the integrator.
  input  wire [15:0]  event_epoch_i,
  // M08 self-tap: launch_sequence snapshot (M01 also taps this at fill_ownership time).
  input  wire [31:0]  launch_sequence_snapshot_i,
  // Perf / status
  output wire [63:0]  gpu_inst_cnt,
  output wire         gpu_busy,
  // Control
  input  wire         icache_invalidate,
  // Launch gate qualifier from M03 (clk_sys) — CONN-019 / RTLDEF-M08-002.
  // GPU launch (doorbell FIRE) admitted only when asserted; fail-closed:
  // deasserted blocks the launch and returns an explicit error completion.
  input  wire         launch_gate
);

  // -----------------------------------------------------------------------
  // Internal GPU native interface wires
  // -----------------------------------------------------------------------
  // GPU clock/reset
  wire gpu_clock = clk_gpgpu;
  wire gpu_reset;  // active-high synchronous (inverted rst_gpgpu_n)

  // Synchronous rising-edge reset for GPU (async assert, sync release)
  reg [1:0] gpu_reset_sync;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) gpu_reset_sync <= 2'b11;
    else              gpu_reset_sync <= {gpu_reset_sync[0], 1'b0};
  end
  assign gpu_reset = gpu_reset_sync[1];

  // -----------------------------------------------------------------------
  // gpgpu_cmd_csr_adapter: AXI4-Lite (clk_sys) -> GPU host_req (clk_gpgpu)
  // Uses a req/ack mailbox crossing (CDC-01).
  // -----------------------------------------------------------------------
  // CSR page-1 register map (12-bit addr, 32-bit data):
  //   0x000 : DOORBELL_WG_ID [31:0]
  //   0x004 : DOORBELL_NUM_WF [3:0]
  //   0x008 : DOORBELL_WF_SIZE [5:0]
  //   0x00C : DOORBELL_START_PC [31:0]
  //   0x010 : DOORBELL_KERNEL_ASID [15:0]
  //   0x014 : DOORBELL_KSZ_3D_0 [10:0]
  //   0x018 : DOORBELL_KSZ_3D_1 [10:0]
  //   0x01C : DOORBELL_KSZ_3D_2 [10:0]
  //   0x020 : DOORBELL_CSR_KNL [31:0]
  //   0x024 : DOORBELL_VGPR_TOT [10:0]
  //   0x028 : DOORBELL_SGPR_TOT [11:0]
  //   0x02C : DOORBELL_LDS_TOT [17:0]
  //   0x030 : DOORBELL_VGPR_PER_WF [10:0]
  //   0x034 : DOORBELL_SGPR_PER_WF [11:0]
  //   0x038 : DOORBELL_PDS_PER_WF [17:0]
  //   0x03C : DOORBELL_PDS_BASE [31:0]
  //   0x040 : DOORBELL_GDS_BASE [31:0]
  //   0x044 : DOORBELL_GDS_SIZE [31:0]
  //   0x048 : DOORBELL_ASID [15:0]
  //   0x050 : DOORBELL_FIRE (WO write-pulse — launches)
  //   0x100 : STATUS (RO): bit0=busy, bit1=fault, bit2=done
  //   0x104 : RSP_WG_ID (RO): last completed wg_id
  // -----------------------------------------------------------------------

  // CSR write registers (clk_sys domain)
  reg [31:0] db_wg_id;
  reg [3:0]  db_num_wf;
  reg [5:0]  db_wf_size;
  reg [31:0] db_start_pc;
  reg [15:0] db_kernel_asid;
  reg [10:0] db_ksz_3d_0, db_ksz_3d_1, db_ksz_3d_2;
  reg [31:0] db_csr_knl;
  reg [10:0] db_vgpr_tot;
  reg [11:0] db_sgpr_tot;
  reg [17:0] db_lds_tot;
  reg [10:0] db_vgpr_per_wf;
  reg [11:0] db_sgpr_per_wf;
  reg [17:0] db_pds_per_wf;
  reg [31:0] db_pds_base;
  reg [31:0] db_gds_base;
  reg [31:0] db_gds_size;
  reg [15:0] db_asid;
  reg        db_fire_sys;  // write-pulse in clk_sys

  // AXI4-Lite write path (clk_sys)
  reg        aw_pend_csr;
  reg [11:0] aw_addr_csr;
  reg        w_pend_csr;
  reg [31:0] w_data_csr;
  reg [3:0]  w_strb_csr;
  reg        b_valid_csr;
  reg [1:0]  b_resp_csr;
  reg [1:0]  gpu_busy_sync;        // 2-FF CDC sync (clk_gpgpu -> clk_sys)
  reg        db_req_vld;           // dispatch-request in-flight flag (clk_sys)

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      aw_pend_csr <= 1'b0; aw_addr_csr <= 12'd0;
    end else begin
      if (s_axil_awvalid && !aw_pend_csr) begin
        aw_pend_csr <= 1'b1; aw_addr_csr <= s_axil_awaddr;
      end else if (aw_pend_csr && w_pend_csr && b_valid_csr && s_axil_bready)
        aw_pend_csr <= 1'b0;
    end
  end
  assign s_axil_awready = !aw_pend_csr;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      w_pend_csr <= 1'b0; w_data_csr <= 32'd0; w_strb_csr <= 4'd0;
    end else begin
      if (s_axil_wvalid && !w_pend_csr) begin
        w_pend_csr <= 1'b1; w_data_csr <= s_axil_wdata; w_strb_csr <= s_axil_wstrb;
      end else if (aw_pend_csr && w_pend_csr && b_valid_csr && s_axil_bready)
        w_pend_csr <= 1'b0;
    end
  end
  assign s_axil_wready = !w_pend_csr;

  wire do_csr_write = aw_pend_csr && w_pend_csr && !b_valid_csr;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin
      b_valid_csr <= 1'b0; b_resp_csr <= 2'b00;
      db_wg_id <= 32'd0; db_num_wf <= 4'd0; db_wf_size <= 6'd0;
      db_start_pc <= 32'd0; db_kernel_asid <= 16'd0;
      db_ksz_3d_0 <= 11'd0; db_ksz_3d_1 <= 11'd0; db_ksz_3d_2 <= 11'd0;
      db_csr_knl <= 32'd0; db_vgpr_tot <= 11'd0; db_sgpr_tot <= 12'd0;
      db_lds_tot <= 18'd0; db_vgpr_per_wf <= 11'd0; db_sgpr_per_wf <= 12'd0;
      db_pds_per_wf <= 18'd0; db_pds_base <= 32'd0;
      db_gds_base <= 32'd0; db_gds_size <= 32'd0; db_asid <= 16'd0;
      db_fire_sys <= 1'b0;
    end else begin
      db_fire_sys <= 1'b0;
      if (b_valid_csr && s_axil_bready) b_valid_csr <= 1'b0;
      if (do_csr_write) begin
        b_valid_csr <= 1'b1; b_resp_csr <= 2'b00;
        case (aw_addr_csr)
          12'h000: db_wg_id       <= w_data_csr;
          12'h004: db_num_wf      <= w_data_csr[3:0];
          12'h008: db_wf_size     <= w_data_csr[5:0];
          12'h00C: db_start_pc    <= w_data_csr;
          12'h010: db_kernel_asid <= w_data_csr[15:0];
          12'h014: db_ksz_3d_0    <= w_data_csr[10:0];
          12'h018: db_ksz_3d_1    <= w_data_csr[10:0];
          12'h01C: db_ksz_3d_2    <= w_data_csr[10:0];
          12'h020: db_csr_knl     <= w_data_csr;
          12'h024: db_vgpr_tot    <= w_data_csr[10:0];
          12'h028: db_sgpr_tot    <= w_data_csr[11:0];
          12'h02C: db_lds_tot     <= w_data_csr[17:0];
          12'h030: db_vgpr_per_wf <= w_data_csr[10:0];
          12'h034: db_sgpr_per_wf <= w_data_csr[11:0];
          12'h038: db_pds_per_wf  <= w_data_csr[17:0];
          12'h03C: db_pds_base    <= w_data_csr;
          12'h040: db_gds_base    <= w_data_csr;
          12'h044: db_gds_size    <= w_data_csr;
          12'h048: db_asid        <= w_data_csr[15:0];
          12'h050: begin
            // RTLDEF-M08-002: launch admitted only when launch_gate asserted
            // (M03 OPERATIONAL). Fail-closed: gate low -> reject with SLVERR.
            // R-EXACTLY-ONCE / R-CMD-ATOMIC: reject duplicate fire if GPU already
            // busy (gpu_busy_sync[1]) or a launch is already in-flight (db_req_vld).
            if (launch_gate && !gpu_busy_sync[1] && !db_req_vld) begin
              db_fire_sys <= 1'b1;
              // b_resp_csr already defaulted to 2'b00 (OKAY) above
            end else begin
              // Gate closed OR duplicate fire: no side-effect on any CSR
              // snapshot, return SLVERR (explicit error completion).
              b_resp_csr <= 2'b10;
            end
          end
          default: b_resp_csr     <= 2'b10; // SLVERR
        endcase
      end
    end
  end

  assign s_axil_bvalid = b_valid_csr;
  assign s_axil_bresp  = b_resp_csr;

  // AXI4-Lite read path (clk_sys)
  reg        ar_pend_csr;
  reg [11:0] ar_addr_csr;
  reg        r_valid_csr;
  reg [31:0] r_data_csr;
  reg [1:0]  r_resp_csr;

  // Response read-back signals (clk_gpgpu -> clk_sys 2-FF sync)
  wire        gpu_rsp_valid_gpgpu;
  wire [31:0] gpu_rsp_wg_id_gpgpu;
  wire        gpu_busy_gpgpu;
  reg [1:0]   rsp_valid_sync;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin rsp_valid_sync <= 2'd0; gpu_busy_sync <= 2'd0; end
    else begin
      rsp_valid_sync <= {rsp_valid_sync[0], gpu_rsp_valid_gpgpu};
      gpu_busy_sync  <= {gpu_busy_sync[0],  gpu_busy_gpgpu};
    end
  end

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin ar_pend_csr <= 1'b0; ar_addr_csr <= 12'd0; end
    else begin
      if (s_axil_arvalid && !ar_pend_csr) begin
        ar_pend_csr <= 1'b1; ar_addr_csr <= s_axil_araddr;
      end else if (r_valid_csr && s_axil_rready) ar_pend_csr <= 1'b0;
    end
  end
  assign s_axil_arready = !ar_pend_csr;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin r_valid_csr <= 1'b0; r_data_csr <= 32'd0; r_resp_csr <= 2'b00; end
    else begin
      if (r_valid_csr && s_axil_rready) r_valid_csr <= 1'b0;
      if (ar_pend_csr && !r_valid_csr) begin
        r_valid_csr <= 1'b1; r_resp_csr <= 2'b00;
        case (ar_addr_csr)
          12'h100: r_data_csr <= {30'd0, rsp_valid_sync[1], gpu_busy_sync[1]};
          12'h104: r_data_csr <= 32'd0; // rsp_wg_id not registered here
          default: r_data_csr <= 32'd0;
        endcase
      end
    end
  end
  assign s_axil_rvalid = r_valid_csr;
  assign s_axil_rdata  = r_data_csr;
  assign s_axil_rresp  = r_resp_csr;

  // -----------------------------------------------------------------------
  // CDC-01: clk_sys -> clk_gpgpu (req/ack mailbox, single outstanding)
  // Carries the 19-field launch descriptor across domains.
  // -----------------------------------------------------------------------
  // Packing: we bundle all 19 req fields into a combined bus.
  // Widths: 32+4+6+32+16+11+11+11+32+11+12+18+11+12+18+32+32+32+16 = 349 bits
  localparam DB_WIDTH = 349;

  // RTL-C-0031-FIX-M08-DBID-PACKING: concatenation order reversed to match the
  // LSB-oriented unpacker below (lines 371-389 UNCHANGED). In SystemVerilog the
  // first list element in `{...}` occupies the MSB end; the last occupies [0].
  // Field bit-ranges in the comments are the INTENDED layout (which the unpacker
  // reads). Listing each field LAST-to-FIRST below realises exactly that layout.
  wire [DB_WIDTH-1:0] db_bundle_sys = {
    db_asid,        // 15:0   = [348:333]
    db_gds_size,    // 31:0   = [332:301]
    db_gds_base,    // 31:0   = [300:269]
    db_pds_base,    // 31:0   = [268:237]
    db_pds_per_wf,  // 17:0   = [236:219]
    db_sgpr_per_wf, // 11:0   = [218:207]
    db_vgpr_per_wf, // 10:0   = [206:196]
    db_lds_tot,     // 17:0   = [195:178]
    db_sgpr_tot,    // 11:0   = [177:166]
    db_vgpr_tot,    // 10:0   = [165:155]
    db_csr_knl,     // 31:0   = [154:123]
    db_ksz_3d_2,    // 10:0   = [122:112]
    db_ksz_3d_1,    // 10:0   = [111:101]
    db_ksz_3d_0,    // 10:0   = [100:90]
    db_kernel_asid, // 15:0   = [89:74]
    db_start_pc,    // 31:0   = [73:42]
    db_wf_size,     // 5:0    = [41:36]
    db_num_wf,      // 3:0    = [35:32]
    db_wg_id        // 31:0   = [31:0]
  };

  // Req/ack synchroniser (behavioral model; replaced by cbb_req_ack_sync in integration)
  reg [DB_WIDTH-1:0] db_req_r;    // clk_sys domain
  reg [1:0]          req_sync_gpgpu; // sync to clk_gpgpu
  reg [DB_WIDTH-1:0] db_req_gpgpu;
  reg                db_req_gpgpu_r;
  reg                ack_gpgpu;
  reg [1:0]          ack_sync_sys;

  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) begin db_req_r <= {DB_WIDTH{1'b0}}; db_req_vld <= 1'b0; end
    else begin
      if (db_fire_sys && !db_req_vld && !ack_sync_sys[1]) begin
        db_req_r   <= db_bundle_sys;
        db_req_vld <= 1'b1;
      end else if (ack_sync_sys[1]) begin
        db_req_vld <= 1'b0;
      end
    end
  end

  // Sync req valid into clk_gpgpu (2-FF)
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin req_sync_gpgpu <= 2'b0; db_req_gpgpu <= {DB_WIDTH{1'b0}}; db_req_gpgpu_r <= 1'b0; end
    else begin
      req_sync_gpgpu <= {req_sync_gpgpu[0], db_req_vld};
      if (req_sync_gpgpu[0] && !req_sync_gpgpu[1]) begin
        db_req_gpgpu   <= db_req_r;
        db_req_gpgpu_r <= 1'b1;
      end else db_req_gpgpu_r <= 1'b0;
    end
  end

  // Sync ack back to clk_sys
  always_ff @(posedge clk_sys or negedge rst_sys_n) begin
    if (!rst_sys_n) ack_sync_sys <= 2'b0;
    else ack_sync_sys <= {ack_sync_sys[0], ack_gpgpu};
  end

  // -----------------------------------------------------------------------
  // GPU host_req driver (clk_gpgpu domain)
  // -----------------------------------------------------------------------
  wire [DB_WIDTH-1:0] db = db_req_gpgpu;

  // Unpack (must match packing above exactly)
  wire [31:0] gpu_wg_id       = db[31:0];
  wire [3:0]  gpu_num_wf      = db[35:32];
  wire [5:0]  gpu_wf_size     = db[41:36];
  wire [31:0] gpu_start_pc    = db[73:42];
  wire [15:0] gpu_kernel_asid = db[89:74];
  wire [10:0] gpu_ksz_3d_0    = db[100:90];
  wire [10:0] gpu_ksz_3d_1    = db[111:101];
  wire [10:0] gpu_ksz_3d_2    = db[122:112];
  wire [31:0] gpu_csr_knl     = db[154:123];
  wire [10:0] gpu_vgpr_tot    = db[165:155];
  wire [11:0] gpu_sgpr_tot    = db[177:166];
  wire [17:0] gpu_lds_tot     = db[195:178];
  wire [10:0] gpu_vgpr_per_wf = db[206:196];
  wire [11:0] gpu_sgpr_per_wf = db[218:207];
  wire [17:0] gpu_pds_per_wf  = db[236:219];
  wire [31:0] gpu_pds_base    = db[268:237];
  wire [31:0] gpu_gds_base    = db[300:269];
  wire [31:0] gpu_gds_size    = db[332:301];
  wire [15:0] gpu_asid        = db[348:333];

  // Launch FSM (clk_gpgpu): IDLE -> LAUNCH_PENDING -> ACTIVE -> ...
  typedef enum logic [2:0] {
    L_IDLE            = 3'b000,
    L_LAUNCH_PENDING  = 3'b001,
    L_ACTIVE          = 3'b010,
    L_DRAIN           = 3'b011,
    L_FAULT           = 3'b100,
    L_RESET_RECOVERY  = 3'b101
  } launch_fsm_t;

  launch_fsm_t lfsm;

  reg        gpu_host_req_valid_r;
  reg        gpu_host_rsp_ready_r;
  wire       gpu_host_req_ready_w;
  wire       gpu_host_rsp_valid_w;
  wire [31:0] gpu_rsp_wg_id_w;

  // drain_timeout_count: width 6 > log2(32)=5; compare with >= per counter-bug rule
  reg [5:0]  drain_timeout_count;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      lfsm                  <= L_IDLE;
      gpu_host_req_valid_r  <= 1'b0;
      gpu_host_rsp_ready_r  <= 1'b1;
      ack_gpgpu             <= 1'b0;
      drain_timeout_count   <= 6'd0;
    end else begin
      ack_gpgpu <= 1'b0;
      case (lfsm)
        L_IDLE: begin
          gpu_host_req_valid_r <= 1'b0;
          if (db_req_gpgpu_r) begin
            gpu_host_req_valid_r <= 1'b1;
            lfsm <= L_LAUNCH_PENDING;
          end
        end
        L_LAUNCH_PENDING: begin
          if (gpu_host_req_valid_r && gpu_host_req_ready_w) begin
            gpu_host_req_valid_r <= 1'b0;
            ack_gpgpu            <= 1'b1; // ack back to sys domain
            lfsm                 <= L_ACTIVE;
          end
        end
        L_ACTIVE: begin
          if (gpu_host_rsp_valid_w && gpu_host_rsp_ready_r) begin
            lfsm <= L_IDLE;
          end
        end
        L_DRAIN: begin
          // Wait for scoreboard drain (simplified: use drain_timeout_count)
          drain_timeout_count <= drain_timeout_count + 6'd1;
          // Counter-bug rule: >= comparison, width 6 (threshold 32 < 2^6=64)
          if (drain_timeout_count >= 6'd32) begin
            drain_timeout_count <= 6'd0;
            lfsm <= L_RESET_RECOVERY;
          end
        end
        L_FAULT: begin
          lfsm <= L_RESET_RECOVERY;
        end
        L_RESET_RECOVERY: begin
          drain_timeout_count <= 6'd0;
          lfsm <= L_IDLE;
        end
        default: lfsm <= L_IDLE;
      endcase
    end
  end

  assign gpu_busy_gpgpu       = (lfsm != L_IDLE);
  assign gpu_rsp_valid_gpgpu  = gpu_host_rsp_valid_w;
  assign gpu_rsp_wg_id_gpgpu  = gpu_rsp_wg_id_w;

  // -----------------------------------------------------------------------
  // TileLink A/D to AXI4 adapter (behavioral; source_id_scoreboard)
  // -----------------------------------------------------------------------
  wire         tl_a_valid, tl_a_ready;
  wire [2:0]   tl_a_opcode, tl_a_param;
  wire [6:0]   tl_a_size;
  wire [15:0]  tl_a_source;
  wire [31:0]  tl_a_address;
  wire [127:0] tl_a_mask;
  wire [1023:0] tl_a_data;
  wire         tl_d_valid, tl_d_ready;
  wire [2:0]   tl_d_opcode, tl_d_param;
  wire [6:0]   tl_d_size;
  wire [15:0]  tl_d_source;
  wire [1023:0] tl_d_data;

  // Cycle counter (20-bit input to GPU from wrapper's perf adapter)
  reg [19:0] cycle_cnt_20;
  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) cycle_cnt_20 <= 20'd0;
    else              cycle_cnt_20 <= cycle_cnt_20 + 20'd1;
  end

  // 64-bit inst counter accumulated from 2x32-bit GPU outputs
  wire [31:0] gpu_inst_cnt_0, gpu_inst_cnt_1;
  assign gpu_inst_cnt = {gpu_inst_cnt_1, gpu_inst_cnt_0};

  // -----------------------------------------------------------------------
  // TL->AXI adapter (RTLDEF-M08-004): 16-outstanding source_id_scoreboard;
  // TL size honored -> AXI awsize/awlen + arsize/arlen; W-data serialized one
  // burst at a time (AXI write-ordering), up to 16 outstanding B; reads up to
  // 16 outstanding. Full 16-bit TL source preserved per-slot (no truncation):
  // the 8-bit AXI id carries the scoreboard SLOT index; the slot stores source.
  //   TL opcode: 0=PutFullData 1=PutPartialData (write), 4=Get (read)
  //   beats = (size<=7) ? 1 : 2^(size-7); AXI size = min(size,7) (128B lane).
  // ASSUMPTION (contract transaction_shape): TL bursts are same-source
  // consecutive A beats; size<=15 (=<32KiB); no ID reuse before terminal resp.
  // -----------------------------------------------------------------------
  localparam [2:0] TL_PUTFULL = 3'b000;
  localparam [2:0] TL_PUTPART = 3'b001;
  localparam [2:0] TL_GET     = 3'b100;

  // size (log2 bytes, 7-bit) -> AXI size[2:0] and beat count (len = beats-1)
  function automatic [2:0] ax_size_of;
    input [6:0] s;
    ax_size_of = (s >= 7'd7) ? 3'b111 : s[2:0];
  endfunction
  function automatic [7:0] ax_len_of;   // awlen = beats-1
    input [6:0] s;
    ax_len_of = (s <= 7'd7) ? 8'd0 : (8'((16'd1 << (s - 7'd7)) - 16'd1));
  endfunction
  // lowest free slot (priority encoder over a 16-bit occupancy vector)
  function automatic [3:0] first_free;
    input [15:0] occ;
    integer k;
    begin
      first_free = 4'd0;
      for (k = 15; k >= 0; k = k - 1) if (!occ[k]) first_free = k[3:0];
    end
  endfunction

  integer i;

  // AXI4 master output registers
  reg [3:0]    axi_awid_r;     // slot index (0..15)
  reg [63:0]   axi_awaddr_r;
  reg [7:0]    axi_awlen_r;
  reg [2:0]    axi_awsize_r;
  reg          axi_awvalid_r;
  reg [1023:0] axi_wdata_r;
  reg [127:0]  axi_wstrb_r;
  reg          axi_wlast_r;
  reg          axi_wvalid_r;
  reg [3:0]    axi_arid_r;     // slot index (0..15)
  reg [63:0]   axi_araddr_r;
  reg [7:0]    axi_arlen_r;
  reg [2:0]    axi_arsize_r;
  reg          axi_arvalid_r;

  // Write scoreboard: 16 slots, each stores the 16-bit TL source.
  reg [15:0]   wr_slot_valid;              // occupancy (allocated -> B pending)
  reg [15:0]   wr_slot_src [0:15];
  // Read scoreboard: 16 slots.
  reg [15:0]   rd_slot_valid;
  reg [15:0]   rd_slot_src [0:15];

  // Write-data streaming state (one active burst at a time)
  reg          wr_active;                  // W beats still streaming
  reg [7:0]    wr_beats_left;              // remaining beats after current

  // B-response holding register (AccessAck to TL D), drained by D-mux
  reg          bresp_pend;
  reg [15:0]   bresp_src;

  wire [3:0]   wr_free_slot = first_free(wr_slot_valid);
  wire         wr_slot_avail = ~(&wr_slot_valid);
  wire [3:0]   rd_free_slot = first_free(rd_slot_valid);
  wire         rd_slot_avail = ~(&rd_slot_valid);

  wire         a_is_put = (tl_a_opcode == TL_PUTFULL) || (tl_a_opcode == TL_PUTPART);
  wire         a_is_get = (tl_a_opcode == TL_GET);

  // Can we start a NEW put head? no active burst, a slot free, and the W
  // register is free (so we do not clobber an unaccepted beat).
  wire         put_start = tl_a_valid && a_is_put && !wr_active &&
                           wr_slot_avail && (!axi_wvalid_r || m_axi_wready);
  // Can we accept a continuation W beat of the active burst?
  wire         put_cont  = tl_a_valid && wr_active &&
                           (!axi_wvalid_r || m_axi_wready);
  // Can we start a read? slot free and AR register free (no pending AR).
  wire         get_start = tl_a_valid && a_is_get && rd_slot_avail &&
                           (!axi_arvalid_r || m_axi_arready);

  // TL A ready: put head, put continuation, or get start.
  assign tl_a_ready = put_start || put_cont || get_start;

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      axi_awid_r <= 4'd0; axi_awaddr_r <= 64'd0; axi_awlen_r <= 8'd0;
      axi_awsize_r <= 3'b111; axi_awvalid_r <= 1'b0;
      axi_wdata_r <= 1024'd0; axi_wstrb_r <= 128'd0;
      axi_wlast_r <= 1'b0; axi_wvalid_r <= 1'b0;
      axi_arid_r <= 4'd0; axi_araddr_r <= 64'd0; axi_arlen_r <= 8'd0;
      axi_arsize_r <= 3'b111; axi_arvalid_r <= 1'b0;
      wr_slot_valid <= 16'd0; rd_slot_valid <= 16'd0;
      wr_active <= 1'b0; wr_beats_left <= 8'd0;
      bresp_pend <= 1'b0; bresp_src <= 16'd0;
      for (i = 0; i < 16; i = i + 1) begin
        wr_slot_src[i] <= 16'd0; rd_slot_src[i] <= 16'd0;
      end
    end else begin
      // Clear AW/AR valid once accepted
      if (axi_awvalid_r && m_axi_awready) axi_awvalid_r <= 1'b0;
      if (axi_arvalid_r && m_axi_arready) axi_arvalid_r <= 1'b0;
      // Default: clear W valid once accepted (may be re-loaded below)
      if (axi_wvalid_r && m_axi_wready) begin
        axi_wvalid_r <= 1'b0; axi_wlast_r <= 1'b0;
      end

      // --- Write head: allocate slot, issue AW, load first W beat ----------
      if (put_start) begin
        axi_awid_r    <= wr_free_slot;
        axi_awaddr_r  <= {32'd0, tl_a_address};
        axi_awsize_r  <= ax_size_of(tl_a_size);
        axi_awlen_r   <= ax_len_of(tl_a_size);
        axi_awvalid_r <= 1'b1;
        axi_wdata_r   <= tl_a_data;
        axi_wstrb_r   <= tl_a_mask;
        axi_wvalid_r  <= 1'b1;
        wr_slot_valid[wr_free_slot] <= 1'b1;
        wr_slot_src[wr_free_slot]   <= tl_a_source;
        if (ax_len_of(tl_a_size) == 8'd0) begin
          // single beat
          axi_wlast_r  <= 1'b1;
          wr_active    <= 1'b0;
        end else begin
          axi_wlast_r   <= 1'b0;
          wr_active     <= 1'b1;
          wr_beats_left <= ax_len_of(tl_a_size); // beats after this one
        end
      end
      // --- Write continuation beats ---------------------------------------
      else if (put_cont) begin
        axi_wdata_r  <= tl_a_data;
        axi_wstrb_r  <= tl_a_mask;
        axi_wvalid_r <= 1'b1;
        if (wr_beats_left == 8'd1) begin
          axi_wlast_r   <= 1'b1;
          wr_active     <= 1'b0;
          wr_beats_left <= 8'd0;
        end else begin
          axi_wlast_r   <= 1'b0;
          wr_beats_left <= wr_beats_left - 8'd1;
        end
      end

      // --- Read start: allocate slot, issue AR ----------------------------
      if (get_start) begin
        axi_arid_r    <= rd_free_slot;
        axi_araddr_r  <= {32'd0, tl_a_address};
        axi_arsize_r  <= ax_size_of(tl_a_size);
        axi_arlen_r   <= ax_len_of(tl_a_size);
        axi_arvalid_r <= 1'b1;
        rd_slot_valid[rd_free_slot] <= 1'b1;
        rd_slot_src[rd_free_slot]   <= tl_a_source;
      end

      // --- B response: capture into holding reg, free write slot -----------
      if (m_axi_bvalid && m_axi_bready) begin
        bresp_pend <= 1'b1;
        bresp_src  <= wr_slot_src[m_axi_bid[3:0]];
        wr_slot_valid[m_axi_bid[3:0]] <= 1'b0;
      end else if (bresp_pend && tl_d_valid && tl_d_ready && !m_axi_rvalid) begin
        // AccessAck consumed on TL D (only when read did not win the D mux)
        bresp_pend <= 1'b0;
      end

      // --- R response: free read slot on last beat ------------------------
      if (m_axi_rvalid && m_axi_rready && m_axi_rlast) begin
        rd_slot_valid[m_axi_rid[3:0]] <= 1'b0;
      end
    end
  end

  // AXI4 outputs (id carries the scoreboard slot; source recovered on response)
  assign m_axi_awid    = {4'd0, axi_awid_r};
  assign m_axi_awaddr  = axi_awaddr_r;
  assign m_axi_awlen   = axi_awlen_r;
  assign m_axi_awsize  = axi_awsize_r;
  assign m_axi_awburst = 2'b01;       // INCR only (transaction_shape)
  assign m_axi_awvalid = axi_awvalid_r;
  assign m_axi_wdata   = axi_wdata_r;
  assign m_axi_wstrb   = axi_wstrb_r;
  assign m_axi_wlast   = axi_wlast_r;
  assign m_axi_wvalid  = axi_wvalid_r;
  assign m_axi_bready  = !bresp_pend;  // accept one B at a time into holding reg
  assign m_axi_arid    = {4'd0, axi_arid_r};
  assign m_axi_araddr  = axi_araddr_r;
  assign m_axi_arlen   = axi_arlen_r;
  assign m_axi_arsize  = axi_arsize_r;
  assign m_axi_arburst = 2'b01;       // INCR only
  assign m_axi_arvalid = axi_arvalid_r;
  // R accepted whenever the TL D read path can move (GPU always D-ready)
  assign m_axi_rready  = tl_d_ready;

  // TL D response mux: read data (AccessAckData) has priority over B (AccessAck)
  wire        d_read_win = m_axi_rvalid;
  assign tl_d_valid  = m_axi_rvalid || bresp_pend;
  assign tl_d_opcode = d_read_win ? 3'b001 : 3'b000; // AccessAckData / AccessAck
  assign tl_d_param  = 3'b000;
  assign tl_d_size   = 7'd7;   // 128-byte lane
  assign tl_d_source = d_read_win ? rd_slot_src[m_axi_rid[3:0]] : bresp_src;
  assign tl_d_data   = m_axi_rdata;

  // -----------------------------------------------------------------------
  // First-fault event (CDC-07): clk_gpgpu -> clk_sys via hold-until-ack
  //   * Closes RTL-C-0022 REV-003: hold-until-ack with ack_i (no one-cycle pulse)
  //   * Closes RTL-C-0022 REV-004: dynamic event_epoch_i + launch_sequence_snapshot_i
  // Triggered when lfsm enters FAULT state. Code/reqid values unchanged from
  // RTL-C-0022 canonical (0x62 / 0xF3).
  // -----------------------------------------------------------------------
  wire fault_trigger = (lfsm == L_FAULT);

  reg         ff_valid_r;
  reg  [15:0] ff_epoch_r;          // dynamic event_epoch_i snapshot
  reg  [31:0] ff_launch_seq_r;     // dynamic launch_sequence_snapshot_i snapshot
  reg  [2:0]  ff_ack_timer_r;      // 3 bits > log2(4) = 2

  // Canonical field values (epoch + seq are now dynamic via registers)
  localparam [7:0]  FF_CODE_M08   = 8'h62;   // WATCHDOG_TIMEOUT (was 0xFE)
  localparam [7:0]  FF_REQID_M08  = 8'hF3;   // watchdog non-txn reqid (was 0x08)
  localparam [63:0] FF_ADDR_M08   = 64'd0;
  // LEG_GPGPU sole member per current wiring → leg_id = 3'b001.
  // syndrome[39:8] = {4'h0, 1'b0, 3'b001, 8'h0, 8'h0, 8'h0} = 32'h0800_0000
  localparam [31:0] FF_SYNDR_M08  = 32'h0800_0000;
  localparam [7:0]  FF_RCAUSE_M08 = 8'h00;

  wire [167:0] ff_payload_w = {
    ff_epoch_r,              // [167:152] dynamic, M02-sourced
    ff_launch_seq_r,         // [151:120] dynamic, M08 launch_sequence_snapshot_i
    FF_CODE_M08,             // [119:112]
    FF_REQID_M08,            // [111:104]
    FF_ADDR_M08,             // [103:40]
    FF_SYNDR_M08,            // [39:8]    leg_id=3'b001 encoded
    FF_RCAUSE_M08            // [7:0]
  };

  always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
    if (!rst_gpgpu_n) begin
      ff_valid_r      <= 1'b0;
      ff_epoch_r      <= 16'd0;
      ff_launch_seq_r <= 32'd0;
      ff_ack_timer_r  <= 3'd0;
    end else begin
      if (!ff_valid_r) begin
        // Arm on fault_trigger rising-edge (lfsm just entered L_FAULT)
        if (fault_trigger) begin
          ff_valid_r      <= 1'b1;
          ff_epoch_r      <= event_epoch_i;
          ff_launch_seq_r <= launch_sequence_snapshot_i;
          ff_ack_timer_r  <= 3'd0;
        end
      end else begin
        // Held: wait for ack_i OR bounded-ack timeout (ack_bound_cycles == 4)
        if (ff_ack_timer_r < 3'd4)
          ff_ack_timer_r <= ff_ack_timer_r + 3'd1;
        if (m08_first_fault_evt_ack_i || (ff_ack_timer_r >= 3'd4)) begin
          ff_valid_r     <= 1'b0;
          ff_ack_timer_r <= 3'd0;
        end
      end
    end
  end

  assign first_fault_evt_valid               = ff_valid_r;
  assign first_fault_evt_payload             = ff_payload_w;
  assign m08_first_fault_evt_valid_o_extras  = ff_valid_r;

  // -----------------------------------------------------------------------
  // Frozen GPU.sv instantiation
  // -----------------------------------------------------------------------
  GPU u_gpu (
    .clock                                          (gpu_clock),
    .reset                                          (gpu_reset),
    // Host request channel (19 fields)
    .io_host_req_valid                              (gpu_host_req_valid_r),
    .io_host_req_ready                              (gpu_host_req_ready_w),
    .io_host_req_bits_host_wg_id                    (gpu_wg_id),
    .io_host_req_bits_host_num_wf                   (gpu_num_wf),
    .io_host_req_bits_host_wf_size                  (gpu_wf_size),
    .io_host_req_bits_host_start_pc                 (gpu_start_pc),
    .io_host_req_bits_host_kernel_asid              (gpu_kernel_asid),
    .io_host_req_bits_host_kernel_size_3d_0         (gpu_ksz_3d_0),
    .io_host_req_bits_host_kernel_size_3d_1         (gpu_ksz_3d_1),
    .io_host_req_bits_host_kernel_size_3d_2         (gpu_ksz_3d_2),
    .io_host_req_bits_host_csr_knl                  (gpu_csr_knl),
    .io_host_req_bits_host_vgpr_size_total          (gpu_vgpr_tot),
    .io_host_req_bits_host_sgpr_size_total          (gpu_sgpr_tot),
    .io_host_req_bits_host_lds_size_total           (gpu_lds_tot),
    .io_host_req_bits_host_vgpr_size_per_wf         (gpu_vgpr_per_wf),
    .io_host_req_bits_host_sgpr_size_per_wf         (gpu_sgpr_per_wf),
    .io_host_req_bits_host_pds_size_per_wf          (gpu_pds_per_wf),
    .io_host_req_bits_host_pds_baseaddr             (gpu_pds_base),
    .io_host_req_bits_host_gds_baseaddr             (gpu_gds_base),
    .io_host_req_bits_host_gds_size_total           (gpu_gds_size),
    .io_host_req_bits_host_asid                     (gpu_asid),
    // Host response channel
    .io_host_rsp_ready                              (gpu_host_rsp_ready_r),
    .io_host_rsp_valid                              (gpu_host_rsp_valid_w),
    .io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id (gpu_rsp_wg_id_w),
    // TileLink A channel
    .io_out_a_0_ready                               (tl_a_ready),
    .io_out_a_0_valid                               (tl_a_valid),
    .io_out_a_0_bits_opcode                         (tl_a_opcode),
    .io_out_a_0_bits_size                           (tl_a_size),
    .io_out_a_0_bits_source                         (tl_a_source),
    .io_out_a_0_bits_address                        (tl_a_address),
    .io_out_a_0_bits_mask                           (tl_a_mask),
    .io_out_a_0_bits_data                           (tl_a_data),
    .io_out_a_0_bits_param                          (tl_a_param),
    // TileLink D channel
    .io_out_d_0_ready                               (tl_d_ready),
    .io_out_d_0_valid                               (tl_d_valid),
    .io_out_d_0_bits_opcode                         (tl_d_opcode),
    .io_out_d_0_bits_size                           (tl_d_size),
    .io_out_d_0_bits_source                         (tl_d_source),
    .io_out_d_0_bits_data                           (tl_d_data),
    .io_out_d_0_bits_param                          (tl_d_param),
    // Misc
    .io_inst_cnt_0                                  (gpu_inst_cnt_0),
    .io_inst_cnt_1                                  (gpu_inst_cnt_1),
    .io_cycle_cnt                                   (cycle_cnt_20),
    .io_icache_invalidate                           (icache_invalidate)
  );

  // gpu_busy: 2-FF synchronised to clk_sys; use the CDC-safe version (R-CDC-SYNC)
  assign gpu_busy = gpu_busy_sync[1];

  // tl_d_ready driven by GPU
  assign tl_d_ready = 1'b1; // GPU always ready to accept D response in behavioral model

endmodule
`default_nettype wire
