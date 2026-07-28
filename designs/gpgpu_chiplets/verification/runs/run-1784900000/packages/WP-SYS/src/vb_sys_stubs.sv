// ==============================================================================
// STUB: gpgpu_subsystem_wrapper  (31 outputs tied to 0)
// ==============================================================================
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
  // ===========================================================================
  // VB-SYS STUB (WP-SYS package-only, NOT promoted to RTL)
  // Replaces the heavy subtree so the Verilator compile footprint drops
  // from ~1728 .cpp TUs to a bounded set. The real module body lives at
  // the original RTL path and is byte-identical; this stub wins because it
  // appears FIRST in tb_file_list_minimal.f. Outputs tied to 0 (safe:
  // control-plane tests do not exercise these subtrees).
  // ===========================================================================
  assign s_axil_awready = 0;
  assign s_axil_wready = 0;
  assign s_axil_bresp = 0;
  assign s_axil_bvalid = 0;
  assign s_axil_arready = 0;
  assign s_axil_rdata = 0;
  assign s_axil_rresp = 0;
  assign s_axil_rvalid = 0;
  assign m_axi_awid = 0;
  assign m_axi_awaddr = 0;
  assign m_axi_awlen = 0;
  assign m_axi_awsize = 0;
  assign m_axi_awburst = 0;
  assign m_axi_awvalid = 0;
  assign m_axi_wdata = 0;
  assign m_axi_wstrb = 0;
  assign m_axi_wlast = 0;
  assign m_axi_wvalid = 0;
  assign m_axi_bready = 0;
  assign m_axi_arid = 0;
  assign m_axi_araddr = 0;
  assign m_axi_arlen = 0;
  assign m_axi_arsize = 0;
  assign m_axi_arburst = 0;
  assign m_axi_arvalid = 0;
  assign m_axi_rready = 0;
  assign first_fault_evt_valid = 0;
  assign first_fault_evt_payload = 0;
  assign m08_first_fault_evt_valid_o_extras = 0;
  assign gpu_inst_cnt = 0;
  assign gpu_busy = 0;
endmodule


// ==============================================================================
// STUB: dram_stack_controller  (32 outputs tied to 0)
// ==============================================================================
module dram_stack_controller #(
    parameter int unsigned STACK_COUNT             = 1,
    parameter int unsigned DATA_DIE_COUNT          = 4,
    parameter int unsigned BANKS_PER_DIE           = 16,
    parameter int unsigned TOTAL_BANKS             = 64,
    parameter int unsigned ROWS_PER_BANK           = 1024,
    parameter int unsigned COLUMNS_PER_ROW         = 1024,
    parameter int unsigned USER_PAYLOAD_BITS       = 1024,
    parameter int unsigned ECC_CHECK_BITS          = 72,
    parameter int unsigned AXI_TXN_SLOTS           = 24,
    parameter int unsigned DPA_WIDTH_BITS          = 30,
    // DRAM_MODEL_V0_COMPAT timing (cycles at clk_mem = 500 MHz)
    parameter int unsigned READ_ROW_HIT_LAT        = 24,
    parameter int unsigned READ_ROW_MISS_LAT       = 48,
    parameter int unsigned WRITE_COMMIT_LAT        = 20,
    parameter int unsigned DIR_TURNAROUND          = 4,
    parameter int unsigned REFRESH_DEADLINE_CYC    = 3900,
    parameter int unsigned REFRESH_BLOCK_CYC       = 32,
    parameter int unsigned SCRUB_ISSUE_INTERVAL    = 4096,
    // Counter thresholds — width > log2(threshold) per contract
    parameter int unsigned REFRESH_DEBT_THRESH     = 32,  // width=6, >= compare
    parameter int unsigned QUEUE_AGE_THRESH        = 200  // width=8 saturates at 255
) (
    // -------------------------------------------------------------------------
    // Clock / reset (async active-low)
    // -------------------------------------------------------------------------
    input  logic        clk_mem,
    input  logic        rst_mem_n,

    // -------------------------------------------------------------------------
    // AXI4 slave — write address channel (11 signals)
    // -------------------------------------------------------------------------
    input  logic        axi_awvalid,
    output logic        axi_awready,
    input  logic [63:0] axi_awaddr,
    input  logic [7:0]  axi_awid,
    input  logic [3:0]  axi_awlen,
    input  logic [2:0]  axi_awsize,
    input  logic [1:0]  axi_awburst,
    input  logic [3:0]  axi_awcache,
    input  logic [2:0]  axi_awprot,

    // AXI4 slave — write data channel (5 signals)
    input  logic          axi_wvalid,
    output logic          axi_wready,
    input  logic [1023:0] axi_wdata,
    input  logic [127:0]  axi_wstrb,
    input  logic          axi_wlast,

    // AXI4 slave — write response channel (4 signals)
    output logic       axi_bvalid,
    input  logic       axi_bready,
    output logic [7:0] axi_bid,
    output logic [1:0] axi_bresp,

    // AXI4 slave — read address channel (11 signals)
    input  logic        axi_arvalid,
    output logic        axi_arready,
    input  logic [63:0] axi_araddr,
    input  logic [7:0]  axi_arid,
    input  logic [3:0]  axi_arlen,
    input  logic [2:0]  axi_arsize,
    input  logic [1:0]  axi_arburst,
    input  logic [3:0]  axi_arcache,
    input  logic [2:0]  axi_arprot,

    // AXI4 slave — read data channel (6 signals)
    output logic          axi_rvalid,
    input  logic          axi_rready,
    output logic [7:0]   axi_rid,
    output logic [1023:0] axi_rdata,
    output logic [1:0]   axi_rresp,
    output logic          axi_rlast,

    // -------------------------------------------------------------------------
    // TSV command to M15 (15 signals)
    // -------------------------------------------------------------------------
    output logic        tsv_cmd_valid,
    input  logic        tsv_cmd_ready,
    output logic [3:0]  tsv_cmd_op,
    output logic [1:0]  tsv_cmd_layer,
    output logic        tsv_cmd_group,
    output logic [9:0]  tsv_cmd_row,
    output logic [9:0]  tsv_cmd_column,
    output logic [7:0]  tsv_cmd_bank_en,
    output logic [7:0]  tsv_cmd_tag,
    output logic [3:0]  tsv_cmd_epoch,
    output logic [1023:0] tsv_wdata,
    output logic [127:0]  tsv_wmask,
    output logic [71:0]   tsv_wcheck,

    // TSV response from M15 (6 signals)
    input  logic [1023:0] tsv_rdata,
    input  logic [71:0]   tsv_rcheck,
    input  logic          tsv_rvalid,
    input  logic [7:0]    tsv_rtag,
    input  logic          tsv_status_valid,
    input  logic [7:0]    tsv_status,

    // -------------------------------------------------------------------------
    // Miscellaneous (5 signals)
    // -------------------------------------------------------------------------
    input  logic          temp_warn,
    input  logic          temp_crit,
    output logic          init_done,
    output logic          fault_irq,
    output logic [127:0]  first_fault_snapshot,

    // -------------------------------------------------------------------------
    // RTL-C-0023 First-fault producer bundle (LEG_MEM, clk_mem-domain).
    //
    // Authority: mas/interfaces/first_fault_event.yaml (M14 producer).
    // Owns codes: 0x10 ECC_SINGLE_BIT_CORRECTED, 0x20 ECC_DOUBLE_BIT_POISON,
    //             0x37 DRAM_ADDR_CANONICALITY,
    //             0x50 THERMAL_WARN_THROTTLE, 0x51 THERMAL_CRITICAL_DRAIN,
    //             0x52 POWER_EMERGENCY_SHUTDOWN, 0x63 CONTROLLER_HANG.
    // Transport envelope = 168 bits = {event_epoch[16], launch_seq[32] (0),
    //   code[8], reqid[8], addr[64], syndrome[32], reset_cause[8] (0)}.
    //
    // The legacy fault_irq + first_fault_snapshot[127:0] outputs are RETAINED
    // for integrator-side backwards compatibility; they will be DEPRECATED
    // once gpgpu_chiplet_top.sv's M01 synthetic stub is removed by the
    // WP-FF-M01-TOP-INTEGRATION worker. DO NOT rely on them for new wiring.
    // -------------------------------------------------------------------------
    input  logic          first_fault_ack_i,         // hold-until-ack clear
    input  logic [15:0]   event_epoch_i,             // current_epoch_clk_mem (live)
    input  logic          thermal_warn_i,            // 0x50 trigger (fail-closed stub OK)
    input  logic          thermal_critical_i,        // 0x51 trigger (fail-closed stub OK)
    input  logic          power_emergency_i,         // 0x52 trigger (fail-closed stub OK)
    output logic          first_fault_valid_o,
    output logic [7:0]    first_fault_code_o,
    output logic [7:0]    first_fault_reqid_o,
    output logic [63:0]   first_fault_addr_o,
    output logic [31:0]   first_fault_syndrome_o,
    output logic [15:0]   first_fault_event_epoch_o
);
  // ===========================================================================
  // VB-SYS STUB (WP-SYS package-only, NOT promoted to RTL)
  // Replaces the heavy subtree so the Verilator compile footprint drops
  // from ~1728 .cpp TUs to a bounded set. The real module body lives at
  // the original RTL path and is byte-identical; this stub wins because it
  // appears FIRST in tb_file_list_minimal.f. Outputs tied to 0 (safe:
  // control-plane tests do not exercise these subtrees).
  // ===========================================================================
  assign axi_awready = 0;
  assign axi_wready = 0;
  assign axi_bvalid = 0;
  assign axi_bid = 0;
  assign axi_bresp = 0;
  assign axi_arready = 0;
  assign axi_rvalid = 0;
  assign axi_rid = 0;
  assign axi_rdata = 0;
  assign axi_rresp = 0;
  assign axi_rlast = 0;
  assign tsv_cmd_valid = 0;
  assign tsv_cmd_op = 0;
  assign tsv_cmd_layer = 0;
  assign tsv_cmd_group = 0;
  assign tsv_cmd_row = 0;
  assign tsv_cmd_column = 0;
  assign tsv_cmd_bank_en = 0;
  assign tsv_cmd_tag = 0;
  assign tsv_cmd_epoch = 0;
  assign tsv_wdata = 0;
  assign tsv_wmask = 0;
  assign tsv_wcheck = 0;
  assign init_done = 0;
  assign fault_irq = 0;
  assign first_fault_snapshot = 0;
  assign first_fault_valid_o = 0;
  assign first_fault_code_o = 0;
  assign first_fault_reqid_o = 0;
  assign first_fault_addr_o = 0;
  assign first_fault_syndrome_o = 0;
  assign first_fault_event_epoch_o = 0;
endmodule


// ==============================================================================
// STUB: dram_stack_blackbox  (9 outputs tied to 0)
// ==============================================================================
module dram_stack_blackbox #(
    parameter int unsigned DATA_DIE_COUNT     = 4,
    parameter int unsigned BANK_GROUPS_PER_DIE= 2,
    parameter int unsigned BANKS_PER_GROUP    = 8,
    parameter int unsigned TOTAL_BANKS        = 64,
    parameter int unsigned ROWS_PER_BANK      = 1024,
    parameter int unsigned COLUMNS_PER_ROW    = 1024,
    parameter int unsigned USER_PAYLOAD_BITS  = 1024,
    parameter int unsigned BYTE_MASK_BITS     = 128,
    parameter int unsigned ECC_CHECK_BITS     = 72,
    // DRAM_MODEL_V0_COMPAT latency parameters
    parameter int unsigned READ_ROW_HIT_LAT   = 24,
    parameter int unsigned READ_ROW_MISS_LAT  = 48,
    parameter int unsigned WRITE_COMMIT_LAT   = 20,
    parameter int unsigned DIR_TURNAROUND_LAT = 4,
    parameter int unsigned REFRESH_BLOCK_CYC  = 32,
    parameter int unsigned REFRESH_DEADLINE   = 3900,
    // Storage model: sparse array depth (max simultaneous lines addressable)
    parameter int unsigned SPARSE_DEPTH       = 256
) (
    // -------------------------------------------------------------------------
    // Clock / reset
    // -------------------------------------------------------------------------
    input  logic        clk_mem,
    input  logic        rst_mem_n,   // async active-low

    // -------------------------------------------------------------------------
    // TSV command interface from M14 (cmd_valid/cmd_ready handshake)
    // -------------------------------------------------------------------------
    input  logic        cmd_valid,
    output logic        cmd_ready,
    input  logic [3:0]  cmd_op,
    input  logic [1:0]  cmd_layer,
    input  logic        cmd_group,
    input  logic [9:0]  cmd_row,
    input  logic [9:0]  cmd_column,
    input  logic [7:0]  cmd_bank_en,
    input  logic [7:0]  cmd_tag,
    input  logic [3:0]  cmd_epoch,

    // Write data from M14
    input  logic [1023:0] wdata,
    input  logic [127:0]  wmask,
    input  logic [71:0]   wcheck,

    // Read data to M14
    output logic [1023:0] rdata,
    output logic [71:0]   rcheck,
    output logic          rvalid,
    output logic [7:0]    rtag,

    // Status / alert to M14
    output logic          status_valid,
    output logic [7:0]    status,

    // Thermal fault injection outputs
    output logic          temp_warn,
    output logic          temp_crit
);
  // ===========================================================================
  // VB-SYS STUB (WP-SYS package-only, NOT promoted to RTL)
  // Replaces the heavy subtree so the Verilator compile footprint drops
  // from ~1728 .cpp TUs to a bounded set. The real module body lives at
  // the original RTL path and is byte-identical; this stub wins because it
  // appears FIRST in tb_file_list_minimal.f. Outputs tied to 0 (safe:
  // control-plane tests do not exercise these subtrees).
  // ===========================================================================
  assign cmd_ready = 0;
  assign rdata = 0;
  assign rcheck = 0;
  assign rvalid = 0;
  assign rtag = 0;
  assign status_valid = 0;
  assign status = 0;
  assign temp_warn = 0;
  assign temp_crit = 0;
endmodule


// ==============================================================================
// STUB: hipi_endpoint  (25 outputs tied to 0)
// ==============================================================================
module hipi_endpoint #(
    parameter logic        DUT_PARTIAL_IMPLEMENTATION = 1'b1,
    parameter logic [9:0]  CRC9_POLY             = 10'h133,
    parameter logic [8:0]  CRC9_SEED             = 9'h1FF,
    parameter logic [9:0]  ARQ_REPLAY_THRESHOLD  = 10'd512,
    parameter logic [7:0]  ARQ_TIMEOUT_THRESHOLD = 8'd128,
    parameter logic [13:0] CRC_ERR_THRESHOLD     = 14'd8192,
    parameter logic [5:0]  RETRAIN_THRESHOLD     = 6'd32
) (
    input  logic            clk_hipi,
    input  logic            rst_hipi_n,
    // PAIF 768-bit (field layout STUB; fail-closed)
    output logic [767:0]    paif_tx_data,
    output logic            paif_tx_valid,
    input  logic            paif_tx_ready,
    input  logic [767:0]    paif_rx_data,
    input  logic            paif_rx_valid,
    output logic            paif_rx_ready,
    // Sideband (STUB per OI-HIPI-004)
    output logic            sideband_tx,
    input  logic            sideband_rx,
    // AXI4 mem to M12 — widths per contract
    output logic [125:0]    m_axi_mem_aw,
    output logic            m_axi_mem_aw_valid,
    input  logic            m_axi_mem_aw_ready,
    output logic [1177:0]   m_axi_mem_w,
    output logic            m_axi_mem_w_valid,
    input  logic            m_axi_mem_w_ready,
    input  logic [34:0]     m_axi_mem_b,
    input  logic            m_axi_mem_b_valid,
    output logic            m_axi_mem_b_ready,
    output logic [125:0]    m_axi_mem_ar,
    output logic            m_axi_mem_ar_valid,
    input  logic            m_axi_mem_ar_ready,
    input  logic [1059:0]   m_axi_mem_r,
    input  logic            m_axi_mem_r_valid,
    output logic            m_axi_mem_r_ready,
    // AXI4-Lite ctrl to M13
    output logic [66:0]     m_axil_ctrl_aw,
    output logic            m_axil_ctrl_aw_valid,
    input  logic            m_axil_ctrl_aw_ready,
    output logic [35:0]     m_axil_ctrl_w,
    output logic            m_axil_ctrl_w_valid,
    input  logic            m_axil_ctrl_w_ready,
    input  logic [1:0]      m_axil_ctrl_b,
    input  logic            m_axil_ctrl_b_valid,
    output logic            m_axil_ctrl_b_ready,
    output logic [66:0]     m_axil_ctrl_ar,
    output logic            m_axil_ctrl_ar_valid,
    input  logic            m_axil_ctrl_ar_ready,
    input  logic [33:0]     m_axil_ctrl_r,
    input  logic            m_axil_ctrl_r_valid,
    output logic            m_axil_ctrl_r_ready,
    // First-fault 168-bit (CDC-09 -> M01 u_ff_cdc_hipi)
    output logic [167:0]    first_fault_evt_payload_o,
    output logic            first_fault_evt_valid_o,
    input  logic            first_fault_evt_ack_i,
    // Epoch broadcast from M02 (sync to clk_hipi)
    input  logic [15:0]     event_epoch_i,
    // Status
    output logic [3:0]      link_state_o,
    output logic [63:0]     link_status_snapshot_o,
    // Fail-closed indicator
    output logic            fail_closed_paif_field_layout
);
  // ===========================================================================
  // VB-SYS STUB (WP-SYS package-only, NOT promoted to RTL)
  // Replaces the heavy subtree so the Verilator compile footprint drops
  // from ~1728 .cpp TUs to a bounded set. The real module body lives at
  // the original RTL path and is byte-identical; this stub wins because it
  // appears FIRST in tb_file_list_minimal.f. Outputs tied to 0 (safe:
  // control-plane tests do not exercise these subtrees).
  // ===========================================================================
  assign paif_tx_data = 0;
  assign paif_tx_valid = 0;
  assign paif_rx_ready = 0;
  assign sideband_tx = 0;
  assign m_axi_mem_aw = 0;
  assign m_axi_mem_aw_valid = 0;
  assign m_axi_mem_w = 0;
  assign m_axi_mem_w_valid = 0;
  assign m_axi_mem_b_ready = 0;
  assign m_axi_mem_ar = 0;
  assign m_axi_mem_ar_valid = 0;
  assign m_axi_mem_r_ready = 0;
  assign m_axil_ctrl_aw = 0;
  assign m_axil_ctrl_aw_valid = 0;
  assign m_axil_ctrl_w = 0;
  assign m_axil_ctrl_w_valid = 0;
  assign m_axil_ctrl_b_ready = 0;
  assign m_axil_ctrl_ar = 0;
  assign m_axil_ctrl_ar_valid = 0;
  assign m_axil_ctrl_r_ready = 0;
  assign first_fault_evt_payload_o = 0;
  assign first_fault_evt_valid_o = 0;
  assign link_state_o = 0;
  assign link_status_snapshot_o = 0;
  assign fail_closed_paif_field_layout = 0;
endmodule


// ==============================================================================
// STUB: hipi_mem_cdc_bridge  (17 outputs tied to 0)
// ==============================================================================
module hipi_mem_cdc_bridge (
    input  logic          clk_hipi,
    input  logic          rst_hipi_n,
    input  logic          clk_mem,
    input  logic          rst_mem_n,
    // Slave AXI4 (from M11, clk_hipi domain)
    input  logic [125:0]  s_axi_aw,
    input  logic          s_axi_aw_valid,
    output logic          s_axi_aw_ready,
    input  logic [1177:0] s_axi_w,
    input  logic          s_axi_w_valid,
    output logic          s_axi_w_ready,
    output logic [34:0]   s_axi_b,
    output logic          s_axi_b_valid,
    input  logic          s_axi_b_ready,
    input  logic [125:0]  s_axi_ar,
    input  logic          s_axi_ar_valid,
    output logic          s_axi_ar_ready,
    output logic [1059:0] s_axi_r,
    output logic          s_axi_r_valid,
    input  logic          s_axi_r_ready,
    // Master AXI4 (to M10, clk_mem domain)
    output logic [125:0]  m_axi_aw,
    output logic          m_axi_aw_valid,
    input  logic          m_axi_aw_ready,
    output logic [1177:0] m_axi_w,
    output logic          m_axi_w_valid,
    input  logic          m_axi_w_ready,
    input  logic [34:0]   m_axi_b,
    input  logic          m_axi_b_valid,
    output logic          m_axi_b_ready,
    output logic [125:0]  m_axi_ar,
    output logic          m_axi_ar_valid,
    input  logic          m_axi_ar_ready,
    input  logic [1059:0] m_axi_r,
    input  logic          m_axi_r_valid,
    output logic          m_axi_r_ready,
    // First-fault (CDC-09, clk_hipi -> M01)
    output logic [167:0]  first_fault_evt_payload_o,
    output logic          first_fault_evt_valid_o,
    input  logic          first_fault_evt_ack_i,
    input  logic [15:0]   event_epoch_i,
    input  logic          drain_request_i
);
  // ===========================================================================
  // VB-SYS STUB (WP-SYS package-only, NOT promoted to RTL)
  // Replaces the heavy subtree so the Verilator compile footprint drops
  // from ~1728 .cpp TUs to a bounded set. The real module body lives at
  // the original RTL path and is byte-identical; this stub wins because it
  // appears FIRST in tb_file_list_minimal.f. Outputs tied to 0 (safe:
  // control-plane tests do not exercise these subtrees).
  // ===========================================================================
  assign s_axi_aw_ready = 0;
  assign s_axi_w_ready = 0;
  assign s_axi_b = 0;
  assign s_axi_b_valid = 0;
  assign s_axi_ar_ready = 0;
  assign s_axi_r = 0;
  assign s_axi_r_valid = 0;
  assign m_axi_aw = 0;
  assign m_axi_aw_valid = 0;
  assign m_axi_w = 0;
  assign m_axi_w_valid = 0;
  assign m_axi_b_ready = 0;
  assign m_axi_ar = 0;
  assign m_axi_ar_valid = 0;
  assign m_axi_r_ready = 0;
  assign first_fault_evt_payload_o = 0;
  assign first_fault_evt_valid_o = 0;
endmodule


// ==============================================================================
// STUB: gpgpu_mem_cdc_bridge  (42 outputs tied to 0)
// ==============================================================================
module gpgpu_mem_cdc_bridge (
  input  wire          clk_gpgpu,
  input  wire          rst_gpgpu_n,
  input  wire          clk_mem,
  input  wire          rst_mem_n,
  // AXI4 slave (clk_gpgpu) — from M08
  input  wire [7:0]    s_axi_awid,
  input  wire [63:0]   s_axi_awaddr,
  input  wire [7:0]    s_axi_awlen,
  input  wire [2:0]    s_axi_awsize,
  input  wire [1:0]    s_axi_awburst,
  input  wire          s_axi_awvalid,
  output wire          s_axi_awready,
  input  wire [1023:0] s_axi_wdata,
  input  wire [127:0]  s_axi_wstrb,
  input  wire          s_axi_wlast,
  input  wire          s_axi_wvalid,
  output wire          s_axi_wready,
  output wire [7:0]    s_axi_bid,
  output wire [1:0]    s_axi_bresp,
  output wire          s_axi_bvalid,
  input  wire          s_axi_bready,
  input  wire [7:0]    s_axi_arid,
  input  wire [63:0]   s_axi_araddr,
  input  wire [7:0]    s_axi_arlen,
  input  wire [2:0]    s_axi_arsize,
  input  wire [1:0]    s_axi_arburst,
  input  wire          s_axi_arvalid,
  output wire          s_axi_arready,
  output wire [7:0]    s_axi_rid,
  output wire [1023:0] s_axi_rdata,
  output wire [1:0]    s_axi_rresp,
  output wire          s_axi_rlast,
  output wire          s_axi_rvalid,
  input  wire          s_axi_rready,
  // AXI4 master (clk_mem) — to M10
  output wire [7:0]    m_axi_awid,
  output wire [63:0]   m_axi_awaddr,
  output wire [7:0]    m_axi_awlen,
  output wire [2:0]    m_axi_awsize,
  output wire [1:0]    m_axi_awburst,
  output wire          m_axi_awvalid,
  input  wire          m_axi_awready,
  output wire [1023:0] m_axi_wdata,
  output wire [127:0]  m_axi_wstrb,
  output wire          m_axi_wlast,
  output wire          m_axi_wvalid,
  input  wire          m_axi_wready,
  input  wire [7:0]    m_axi_bid,
  input  wire [1:0]    m_axi_bresp,
  input  wire          m_axi_bvalid,
  output wire          m_axi_bready,
  output wire [7:0]    m_axi_arid,
  output wire [63:0]   m_axi_araddr,
  output wire [7:0]    m_axi_arlen,
  output wire [2:0]    m_axi_arsize,
  output wire [1:0]    m_axi_arburst,
  output wire          m_axi_arvalid,
  input  wire          m_axi_arready,
  input  wire [7:0]    m_axi_rid,
  input  wire [1023:0] m_axi_rdata,
  input  wire [1:0]    m_axi_rresp,
  input  wire          m_axi_rlast,
  input  wire          m_axi_rvalid,
  output wire          m_axi_rready,
  // First-fault event (clk_gpgpu domain, from M08 pass-through)
  input  wire          first_fault_evt_valid_i,
  input  wire [167:0]  first_fault_evt_payload_i,
  // Epoch control (clk_gpgpu)
  input  wire          epoch_reset,
  // Epoch output (clk_mem)
  output wire [7:0]    epoch_id,

  // -------------------------------------------------------------------------
  // First-fault producer — DUAL-DOMAIN (authority: first_fault_event.yaml
  //   producer_legs[M09], dual_domain_split=true)
  //   LEG_GPGPU leg:  M09_gpgpu (clk_gpgpu, via M01 u_ff_cdc_gpgpu)
  //   LEG_MEM   leg:  M09_mem   (clk_mem,   via M01 u_ff_cdc_mem, CDC-05)
  // Owns fault code 0x35 (EPOCH_HANDOFF_STALE); reqid 0xF5.
  // 14 ports (7 per side) — independent valid/ack hold-until-ack FSMs.
  // event_epoch inputs: live current_epoch in each respective domain.
  // -------------------------------------------------------------------------
  input  wire [15:0]  event_epoch_gpgpu_i,  // clk_gpgpu-domain current_epoch
  input  wire [15:0]  event_epoch_mem_i,    // clk_mem-domain   current_epoch
  // gpgpu-side first-fault bundle
  output wire         m09_first_fault_valid_gpgpu_o,
  output wire [7:0]   m09_first_fault_code_gpgpu_o,
  output wire [7:0]   m09_first_fault_reqid_gpgpu_o,
  output wire [63:0]  m09_first_fault_addr_gpgpu_o,
  output wire [31:0]  m09_first_fault_syndrome_gpgpu_o,
  output wire [15:0]  m09_first_fault_event_epoch_gpgpu_o,
  input  wire         m09_first_fault_ack_gpgpu_i,
  // mem-side first-fault bundle
  output wire         m09_first_fault_valid_mem_o,
  output wire [7:0]   m09_first_fault_code_mem_o,
  output wire [7:0]   m09_first_fault_reqid_mem_o,
  output wire [63:0]  m09_first_fault_addr_mem_o,
  output wire [31:0]  m09_first_fault_syndrome_mem_o,
  output wire [15:0]  m09_first_fault_event_epoch_mem_o,
  input  wire         m09_first_fault_ack_mem_i
);
  // ===========================================================================
  // VB-SYS STUB (WP-SYS package-only, NOT promoted to RTL)
  // Replaces the heavy subtree so the Verilator compile footprint drops
  // from ~1728 .cpp TUs to a bounded set. The real module body lives at
  // the original RTL path and is byte-identical; this stub wins because it
  // appears FIRST in tb_file_list_minimal.f. Outputs tied to 0 (safe:
  // control-plane tests do not exercise these subtrees).
  // ===========================================================================
  assign s_axi_awready = 0;
  assign s_axi_wready = 0;
  assign s_axi_bid = 0;
  assign s_axi_bresp = 0;
  assign s_axi_bvalid = 0;
  assign s_axi_arready = 0;
  assign s_axi_rid = 0;
  assign s_axi_rdata = 0;
  assign s_axi_rresp = 0;
  assign s_axi_rlast = 0;
  assign s_axi_rvalid = 0;
  assign m_axi_awid = 0;
  assign m_axi_awaddr = 0;
  assign m_axi_awlen = 0;
  assign m_axi_awsize = 0;
  assign m_axi_awburst = 0;
  assign m_axi_awvalid = 0;
  assign m_axi_wdata = 0;
  assign m_axi_wstrb = 0;
  assign m_axi_wlast = 0;
  assign m_axi_wvalid = 0;
  assign m_axi_bready = 0;
  assign m_axi_arid = 0;
  assign m_axi_araddr = 0;
  assign m_axi_arlen = 0;
  assign m_axi_arsize = 0;
  assign m_axi_arburst = 0;
  assign m_axi_arvalid = 0;
  assign m_axi_rready = 0;
  assign epoch_id = 0;
  assign m09_first_fault_valid_gpgpu_o = 0;
  assign m09_first_fault_code_gpgpu_o = 0;
  assign m09_first_fault_reqid_gpgpu_o = 0;
  assign m09_first_fault_addr_gpgpu_o = 0;
  assign m09_first_fault_syndrome_gpgpu_o = 0;
  assign m09_first_fault_event_epoch_gpgpu_o = 0;
  assign m09_first_fault_valid_mem_o = 0;
  assign m09_first_fault_code_mem_o = 0;
  assign m09_first_fault_reqid_mem_o = 0;
  assign m09_first_fault_addr_mem_o = 0;
  assign m09_first_fault_syndrome_mem_o = 0;
  assign m09_first_fault_event_epoch_mem_o = 0;
endmodule


// ==============================================================================
// STUB: axi_mem_fabric_2m1s  (51 outputs tied to 0)
// ==============================================================================
module axi_mem_fabric_2m1s #(
    parameter int unsigned DATA_WIDTH       = 1024,
    parameter int unsigned ADDR_WIDTH       = 64,
    parameter int unsigned ID_WIDTH         = 8,
    parameter int unsigned WSTRB_WIDTH      = 128,
    parameter int unsigned MASTER_COUNT     = 2,
    parameter int unsigned TOTAL_ID_SLOTS   = 24,
    // M0: GPGPU IDs 0x00..0x0F
    parameter int unsigned M0_ID_LO         = 8'h00,
    parameter int unsigned M0_ID_HI         = 8'h0F,
    parameter int unsigned M0_MAX_OUTSTANDING = 16,
    // M1: HIPI IDs 0x10..0x17
    parameter int unsigned M1_ID_LO         = 8'h10,
    parameter int unsigned M1_ID_HI         = 8'h17,
    parameter int unsigned M1_MAX_OUTSTANDING = 8,
    // Slave aperture
    parameter logic [63:0] S0_APERTURE_BASE = 64'h0000_0000_0000_0000,
    parameter logic [63:0] S0_APERTURE_END  = 64'h0000_0000_4000_0000  // exclusive
) (
    // ------------------------------------------------------------------
    // Clock / Reset
    // ------------------------------------------------------------------
    input  logic                    clk_mem,
    input  logic                    rst_mem_n,

    // ------------------------------------------------------------------
    // Master 0 (GPGPU via M09) — slave port facing fabric
    // ------------------------------------------------------------------
    input  logic                    m0_awvalid,
    output logic                    m0_awready,
    input  logic [63:0]             m0_awaddr,
    input  logic [7:0]              m0_awid,
    input  logic [3:0]              m0_awlen,
    input  logic [2:0]              m0_awsize,
    input  logic [1:0]              m0_awburst,
    input  logic [3:0]              m0_awcache,
    input  logic [2:0]              m0_awprot,
    input  logic                    m0_wvalid,
    output logic                    m0_wready,
    input  logic [1023:0]           m0_wdata,
    input  logic [127:0]            m0_wstrb,
    input  logic                    m0_wlast,
    output logic                    m0_bvalid,
    input  logic                    m0_bready,
    output logic [7:0]              m0_bid,
    output logic [1:0]              m0_bresp,
    input  logic                    m0_arvalid,
    output logic                    m0_arready,
    input  logic [63:0]             m0_araddr,
    input  logic [7:0]              m0_arid,
    input  logic [3:0]              m0_arlen,
    input  logic [2:0]              m0_arsize,
    input  logic [1:0]              m0_arburst,
    input  logic [3:0]              m0_arcache,
    input  logic [2:0]              m0_arprot,
    output logic                    m0_rvalid,
    input  logic                    m0_rready,
    output logic [7:0]              m0_rid,
    output logic [1023:0]           m0_rdata,
    output logic [1:0]              m0_rresp,
    output logic                    m0_rlast,

    // ------------------------------------------------------------------
    // Master 1 (HIPI via M12) — slave port facing fabric
    // ------------------------------------------------------------------
    input  logic                    m1_awvalid,
    output logic                    m1_awready,
    input  logic [63:0]             m1_awaddr,
    input  logic [7:0]              m1_awid,
    input  logic [3:0]              m1_awlen,
    input  logic [2:0]              m1_awsize,
    input  logic [1:0]              m1_awburst,
    input  logic [3:0]              m1_awcache,
    input  logic [2:0]              m1_awprot,
    input  logic                    m1_wvalid,
    output logic                    m1_wready,
    input  logic [1023:0]           m1_wdata,
    input  logic [127:0]            m1_wstrb,
    input  logic                    m1_wlast,
    output logic                    m1_bvalid,
    input  logic                    m1_bready,
    output logic [7:0]              m1_bid,
    output logic [1:0]              m1_bresp,
    input  logic                    m1_arvalid,
    output logic                    m1_arready,
    input  logic [63:0]             m1_araddr,
    input  logic [7:0]              m1_arid,
    input  logic [3:0]              m1_arlen,
    input  logic [2:0]              m1_arsize,
    input  logic [1:0]              m1_arburst,
    input  logic [3:0]              m1_arcache,
    input  logic [2:0]              m1_arprot,
    output logic                    m1_rvalid,
    input  logic                    m1_rready,
    output logic [7:0]              m1_rid,
    output logic [1023:0]           m1_rdata,
    output logic [1:0]              m1_rresp,
    output logic                    m1_rlast,

    // ------------------------------------------------------------------
    // Slave 0 (DRAM stack controller M14) — master port facing slave
    // ------------------------------------------------------------------
    output logic                    s0_awvalid,
    input  logic                    s0_awready,
    output logic [63:0]             s0_awaddr,
    output logic [7:0]              s0_awid,
    output logic [3:0]              s0_awlen,
    output logic [2:0]              s0_awsize,
    output logic [1:0]              s0_awburst,
    output logic [3:0]              s0_awcache,
    output logic [2:0]              s0_awprot,
    output logic                    s0_wvalid,
    input  logic                    s0_wready,
    output logic [1023:0]           s0_wdata,
    output logic [127:0]            s0_wstrb,
    output logic                    s0_wlast,
    input  logic                    s0_bvalid,
    output logic                    s0_bready,
    input  logic [7:0]              s0_bid,
    input  logic [1:0]              s0_bresp,
    output logic                    s0_arvalid,
    input  logic                    s0_arready,
    output logic [63:0]             s0_araddr,
    output logic [7:0]              s0_arid,
    output logic [3:0]              s0_arlen,
    output logic [2:0]              s0_arsize,
    output logic [1:0]              s0_arburst,
    output logic [3:0]              s0_arcache,
    output logic [2:0]              s0_arprot,
    input  logic                    s0_rvalid,
    output logic                    s0_rready,
    input  logic [7:0]              s0_rid,
    input  logic [1023:0]           s0_rdata,
    input  logic [1:0]              s0_rresp,
    input  logic                    s0_rlast,

    // ------------------------------------------------------------------
    // First-fault producer bundle (LEG_MEM, clk_mem-domain).
    // Authority: mas/interfaces/first_fault_event.yaml (M10 producer).
    // Owns fault codes: 0x32 (AXI_ORDERING_VIOLATION),
    //                   0x40 (FIREWALL_APERTURE_DENY — reserved-encoding,
    //                         disambiguated from M04 0x40 via reqid/leg),
    //                   0x6A (FABRIC_SERVICE_TIMEOUT).
    // Transport envelope = 168 bits = {event_epoch[16], launch_seq[32],
    //   code[8], reqid[8], addr[64], syndrome[32], reset_cause[8]}.
    // ------------------------------------------------------------------
    input  logic                    m10_first_fault_ack_i,         // hold-until-ack clear
    input  logic [15:0]             m10_event_epoch_i,             // current_epoch_clk_mem (live)
    output logic                    m10_first_fault_valid_o,
    output logic [7:0]              m10_first_fault_code_o,
    output logic [7:0]              m10_first_fault_reqid_o,
    output logic [63:0]             m10_first_fault_addr_o,
    output logic [31:0]             m10_first_fault_syndrome_o,
    output logic [15:0]             m10_first_fault_event_epoch_o,

    // ------------------------------------------------------------------
    // Static address firewall (ARCH-C-0009 C2/C10, SYS-008/SYS-009).
    // Authority: M04 security_policy_agent (policy) -> M10 (enforcement)
    //   at AW/AR channel acceptance. Inputs arrive already synchronized
    //   into clk_mem by top's CDC-20 (2ff level) — treated as synchronous
    //   here; NO synchronizer instantiated inside M10.
    //   firewall_aperture_enable[k] = per-aperture open (one bit per
    //     SYS-036 aperture; bit0=DRAM/S0, bits1..5=CSR pages 0..4).
    //     RESET=0 (deny-all); an aperture opens only after M04's SYS-036
    //     two-stage compat latch.
    //   firewall_default_deny = reset/POR default-deny (RESET=1; SW cannot
    //     clear). While 1, every host-visible AW/AR is denied unless an
    //     enabled aperture matches the address is ALSO ungated by this bit
    //     (see fw_allow: deny is the master gate M04 clears post-compat).
    //   firewall_decision = per-transaction accept(1)/deny(0) enforcement
    //     RESULT for the currently-arbitrated host transaction (internal
    //     result surfaced for observability; fail-closed default = deny).
    // ------------------------------------------------------------------
    input  logic [5:0]              firewall_aperture_enable,
    input  logic                    firewall_default_deny,
    output logic                    firewall_decision
);
  // ===========================================================================
  // VB-SYS STUB (WP-SYS package-only, NOT promoted to RTL)
  // Replaces the heavy subtree so the Verilator compile footprint drops
  // from ~1728 .cpp TUs to a bounded set. The real module body lives at
  // the original RTL path and is byte-identical; this stub wins because it
  // appears FIRST in tb_file_list_minimal.f. Outputs tied to 0 (safe:
  // control-plane tests do not exercise these subtrees).
  // ===========================================================================
  assign m0_awready = 0;
  assign m0_wready = 0;
  assign m0_bvalid = 0;
  assign m0_bid = 0;
  assign m0_bresp = 0;
  assign m0_arready = 0;
  assign m0_rvalid = 0;
  assign m0_rid = 0;
  assign m0_rdata = 0;
  assign m0_rresp = 0;
  assign m0_rlast = 0;
  assign m1_awready = 0;
  assign m1_wready = 0;
  assign m1_bvalid = 0;
  assign m1_bid = 0;
  assign m1_bresp = 0;
  assign m1_arready = 0;
  assign m1_rvalid = 0;
  assign m1_rid = 0;
  assign m1_rdata = 0;
  assign m1_rresp = 0;
  assign m1_rlast = 0;
  assign s0_awvalid = 0;
  assign s0_awaddr = 0;
  assign s0_awid = 0;
  assign s0_awlen = 0;
  assign s0_awsize = 0;
  assign s0_awburst = 0;
  assign s0_awcache = 0;
  assign s0_awprot = 0;
  assign s0_wvalid = 0;
  assign s0_wdata = 0;
  assign s0_wstrb = 0;
  assign s0_wlast = 0;
  assign s0_bready = 0;
  assign s0_arvalid = 0;
  assign s0_araddr = 0;
  assign s0_arid = 0;
  assign s0_arlen = 0;
  assign s0_arsize = 0;
  assign s0_arburst = 0;
  assign s0_arcache = 0;
  assign s0_arprot = 0;
  assign s0_rready = 0;
  assign m10_first_fault_valid_o = 0;
  assign m10_first_fault_code_o = 0;
  assign m10_first_fault_reqid_o = 0;
  assign m10_first_fault_addr_o = 0;
  assign m10_first_fault_syndrome_o = 0;
  assign m10_first_fault_event_epoch_o = 0;
  assign firewall_decision = 0;
endmodule

