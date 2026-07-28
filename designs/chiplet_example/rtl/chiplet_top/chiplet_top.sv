// SPDX-License-Identifier: Apache-2.0
//
// chiplet_top (M00) — compute chiplet system top. Integrates:
//   - M01 control_plane_master (boot FSM, CSR fabric, reset/clock, irq agg)
//   - M02 GPU (FROZEN black box, ports strictly per GPU.sv:82-131)
//   - M03 memory_d2d_bridge (TL<->AXI, source/ID remap, width adapt, errors)
//   - M04 hipi_endpoint_compute (PL/DL/logic-PHY + CSR)
//   - M05 hipi_elec_phy_model (instantiated inside M04)
//   - M06 debug_dfx_plane
//
// Per mas.md §2.1: chiplet_top is the primary system top.
// R-06 params kept top-level (PAIF_PIPE_STAGES, HIPI_LINK_FREQ_MHZ,
// HIPI_LANE_COUNT, CRC_PIPE_STAGES).

`default_nettype none

module chiplet_top #(
    parameter int PAIF_WIDTH           = 768,
    parameter int P_LEN                = 256,
    parameter int CN_WIDTH             = 5,
    parameter int NUM_HIP_LANES        = 72,
    parameter int ADDR_GLOBAL_WIDTH    = 48,
    parameter int SRC_ID_TABLE_DEPTH   = 32,
    parameter int OUTSTANDING_CAP      = 32,
    parameter int ARQ_DEPTH            = 32,
    parameter int TIMEOUT_CYCLES_DEFAULT = 4096,
    parameter int PAIF_PIPE_STAGES     = 4,
    parameter int CRC_PIPE_STAGES      = 2,
    parameter int HIPI_LINK_FREQ_MHZ   = 2000,
    parameter int HIPI_LANE_COUNT      = 72,
    parameter int CORE_FREQ_MHZ        = 1000
) (
    // Clocks & reset
    input  logic                          host_clk,
    input  logic                          core_clk_p,
    input  logic                          core_clk_n,
    input  logic                          hipi_clk_p,
    input  logic                          hipi_clk_n,
    input  logic                          por_n,

    // JTAG
    input  logic                          jtag_tck,
    input  logic                          jtag_tms,
    input  logic                          jtag_tdi,
    input  logic                          jtag_trst_n,
    output logic                          jtag_tdo,

    // Host req bundle (passthrough to GPU)
    input  logic                          io_host_req_valid,
    output logic                          io_host_req_ready,
    input  logic [31:0]                   io_host_req_bits_host_wg_id,
    input  logic [3:0]                    io_host_req_bits_host_num_wf,
    input  logic [5:0]                    io_host_req_bits_host_wf_size,
    input  logic [31:0]                   io_host_req_bits_host_start_pc,
    input  logic [15:0]                   io_host_req_bits_host_kernel_asid,
    input  logic [10:0]                   io_host_req_bits_host_kernel_size_3d_0,
    input  logic [10:0]                   io_host_req_bits_host_kernel_size_3d_1,
    input  logic [10:0]                   io_host_req_bits_host_kernel_size_3d_2,
    input  logic [31:0]                   io_host_req_bits_host_csr_knl,
    input  logic [10:0]                   io_host_req_bits_host_vgpr_size_total,
    input  logic [11:0]                   io_host_req_bits_host_sgpr_size_total,
    input  logic [17:0]                   io_host_req_bits_host_lds_size_total,
    input  logic [10:0]                   io_host_req_bits_host_vgpr_size_per_wf,
    input  logic [11:0]                   io_host_req_bits_host_sgpr_size_per_wf,
    input  logic [17:0]                   io_host_req_bits_host_pds_size_per_wf,
    input  logic [31:0]                   io_host_req_bits_host_pds_baseaddr,
    input  logic [31:0]                   io_host_req_bits_host_gds_baseaddr,
    input  logic [31:0]                   io_host_req_bits_host_gds_size_total,
    input  logic [15:0]                   io_host_req_bits_host_asid,
    input  logic                          io_host_rsp_ready,
    output logic                          io_host_rsp_valid,
    output logic [31:0]                   io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id,

    // Host CSR (AXI4-Lite)
    input  logic                          host_csr_req_valid,
    input  logic                          host_csr_req_wr,
    input  logic [31:0]                   host_csr_req_addr,
    input  logic [31:0]                   host_csr_req_wdata,
    output logic                          host_csr_req_ready,
    output logic [31:0]                   host_csr_req_rdata,

    // HIPI bumps
    output logic [NUM_HIP_LANES-1:0]      hipi_tx_p,
    output logic [NUM_HIP_LANES-1:0]      hipi_tx_n,
    input  logic [NUM_HIP_LANES-1:0]      hipi_rx_p,
    input  logic [NUM_HIP_LANES-1:0]      hipi_rx_n,

    // Sideband
    input  logic                          sideband_remote_presence,
    output logic                          sideband_remote_presence_out,
    input  logic                          sideband_cfg_req,
    output logic                          sideband_cfg_ack,

    // Status / IRQ
    output logic                          irq_link_fatal,
    output logic                          irq_link_degraded,
    output logic                          irq_bridge_error,
    output logic                          irq_mem_ecc,
    output logic                          irq_security_fault,
    output logic [2:0]                    io_status_link_state
);

    // ----------------------------------------------------------------------
    // Clock generation (Phase-1 behavioral: derive core_clk from core_clk_p)
    // ----------------------------------------------------------------------
    logic core_clk, hipi_logic_clk, hipi_sb_clk, mem_clk, csr_clk;

    assign core_clk       = core_clk_p;     // behavioral: assume single-ended is fine
    assign hipi_logic_clk = hipi_clk_p;
    assign hipi_sb_clk    = jtag_tck;        // jtag_tck reused as hipi_sb_clk (mas.md §2.1)
    assign mem_clk        = core_clk;
    assign csr_clk        = host_clk;

    // ----------------------------------------------------------------------
    // Per-domain resets (driven by control_plane_master)
    // ----------------------------------------------------------------------
    logic core_rst_n, hipi_rst_n, hipi_sb_rst_n, mem_rst_n, csr_rst_n, bridge_rst_n;
    logic gpu_reset_n;
    logic cgpu_clk_en, bridge_clk_en, hipi_clk_en, mem_clk_en;
    logic [3:0]  boot_fsm_state;
    logic [19:0] io_cycle_cnt;
    logic        io_icache_invalidate;

    // IRQ wires from bridge / endpoints
    logic b_irq_bridge_error, b_irq_link_fatal, b_irq_mem_ecc, b_irq_security_fault;
    logic ep_irq_link_fatal, ep_irq_link_degraded;
    logic ep_link_ready;
    logic remote_presence_loss_pulse_sync;

    // Bridge debug-spike trace wires (driven by u_bridge, sampled by u_dfx).
    // Declared here at the top so the u_bridge port-list (below) can reference
    // them before the u_dfx instantiation block.
    logic [63:0] b_dbg_spike_trace;
    logic        b_dbg_spike_trace_valid;

    // CSR downstream
    logic        hipi_csr_req_valid, hipi_csr_req_wr;
    logic [15:0] hipi_csr_req_addr;
    logic [31:0] hipi_csr_req_wdata, hipi_csr_req_rdata;
    logic        hipi_csr_req_ready;
    logic        bridge_csr_req_valid, bridge_csr_req_wr;
    logic [19:0] bridge_csr_req_addr;
    logic [31:0] bridge_csr_req_wdata, bridge_csr_req_rdata;
    logic        bridge_csr_req_ready;
    logic        proxy_csr_req_valid, proxy_csr_req_wr;
    logic [19:0] proxy_csr_req_addr;
    logic [31:0] proxy_csr_req_wdata, proxy_csr_req_rdata;
    logic        proxy_csr_req_ready;
    logic        dbg_csr_req_valid, dbg_csr_req_wr;
    logic [15:0] dbg_csr_req_addr;
    logic [31:0] dbg_csr_req_wdata, dbg_csr_req_rdata;
    logic        dbg_csr_req_ready;

    // ----------------------------------------------------------------------
    // M01 control_plane_master
    // ----------------------------------------------------------------------
    logic [2:0] link_state_from_endpoint;
    logic       training_done_to_cpm;

    control_plane_master #(
        .CYCLE_CNT_WIDTH (20)
    ) u_cpm (
        .host_clk                       (host_clk),
        .core_clk                       (core_clk),
        .csr_clk                        (csr_clk),
        .hipi_sb_clk                    (hipi_sb_clk),
        .mem_clk                        (mem_clk),
        .por_n                          (por_n),
        .core_pll_locked                (1'b1),
        .hipi_pll_locked                (1'b1),
        .sideband_remote_presence       (sideband_remote_presence),
        .training_done                  (training_done_to_cpm),
        .link_state_from_endpoint       (link_state_from_endpoint),
        .mem_init_done                  (1'b1),
        .host_csr_req_valid             (host_csr_req_valid),
        .host_csr_req_wr                (host_csr_req_wr),
        .host_csr_req_addr              (host_csr_req_addr),
        .host_csr_req_wdata             (host_csr_req_wdata),
        .host_csr_req_ready             (host_csr_req_ready),
        .host_csr_req_rdata             (host_csr_req_rdata),
        .hipi_csr_req_valid             (hipi_csr_req_valid),
        .hipi_csr_req_wr                (hipi_csr_req_wr),
        .hipi_csr_req_addr              (hipi_csr_req_addr),
        .hipi_csr_req_wdata             (hipi_csr_req_wdata),
        .hipi_csr_req_ready             (hipi_csr_req_ready),
        .hipi_csr_req_rdata             (hipi_csr_req_rdata),
        .bridge_csr_req_valid           (bridge_csr_req_valid),
        .bridge_csr_req_wr              (bridge_csr_req_wr),
        .bridge_csr_req_addr            (bridge_csr_req_addr),
        .bridge_csr_req_wdata           (bridge_csr_req_wdata),
        .bridge_csr_req_ready           (bridge_csr_req_ready),
        .bridge_csr_req_rdata           (bridge_csr_req_rdata),
        .proxy_csr_req_valid            (proxy_csr_req_valid),
        .proxy_csr_req_wr               (proxy_csr_req_wr),
        .proxy_csr_req_addr             (proxy_csr_req_addr),
        .proxy_csr_req_wdata            (proxy_csr_req_wdata),
        .proxy_csr_req_ready            (proxy_csr_req_ready),
        .proxy_csr_req_rdata            (proxy_csr_req_rdata),
        .dbg_csr_req_valid              (dbg_csr_req_valid),
        .dbg_csr_req_wr                 (dbg_csr_req_wr),
        .dbg_csr_req_addr               (dbg_csr_req_addr),
        .dbg_csr_req_wdata              (dbg_csr_req_wdata),
        .dbg_csr_req_ready              (dbg_csr_req_ready),
        .dbg_csr_req_rdata              (dbg_csr_req_rdata),
        .core_rst_n                     (core_rst_n),
        .hipi_rst_n                     (hipi_rst_n),
        .hipi_sb_rst_n                  (hipi_sb_rst_n),
        .mem_rst_n                      (mem_rst_n),
        .csr_rst_n                      (csr_rst_n),
        .bridge_rst_n                   (bridge_rst_n),
        .gpu_reset_n                    (gpu_reset_n),
        .cgpu_clk_en                    (cgpu_clk_en),
        .bridge_clk_en                  (bridge_clk_en),
        .hipi_clk_en                    (hipi_clk_en),
        .mem_clk_en                     (mem_clk_en),
        .io_cycle_cnt                   (io_cycle_cnt),
        .io_icache_invalidate           (io_icache_invalidate),
        .boot_fsm_state                 (boot_fsm_state),
        .i_link_fatal                   (ep_irq_link_fatal),
        .i_link_degraded                (ep_irq_link_degraded),
        .i_bridge_error                 (b_irq_bridge_error),
        .i_mem_ecc                      (b_irq_mem_ecc),
        .i_security_fault               (b_irq_security_fault),
        .irq_link_fatal                 (irq_link_fatal),
        .irq_link_degraded              (irq_link_degraded),
        .irq_bridge_error               (irq_bridge_error),
        .irq_mem_ecc                    (irq_mem_ecc),
        .irq_security_fault             (irq_security_fault)
    );

    // ----------------------------------------------------------------------
    // M02 GPU (FROZEN black box). Ports strictly per GPU.sv:82-131.
    // reset is active-high; control_plane_master drives gpu_reset_n (Chisel).
    // ----------------------------------------------------------------------
    // Bridge <-> GPU A/D channel wires
    logic        g_a_ready;
    logic        g_a_valid;
    logic [2:0]  g_a_opcode;
    logic [6:0]  g_a_size;
    logic [15:0] g_a_source;
    logic [31:0] g_a_address;
    logic [127:0] g_a_mask;
    logic [1023:0] g_a_data;
    logic [2:0]  g_a_param;
    logic [31:0] g_a_spike_info_pc;
    logic [31:0] g_a_spike_info_vaddr;
    logic        g_d_ready;
    logic        g_d_valid;
    logic [2:0]  g_d_opcode;
    logic [6:0]  g_d_size;
    logic [15:0] g_d_source;
    logic [1023:0] g_d_data;
    logic [2:0]  g_d_param;

    GPU u_gpu (
        .clock                                                       (core_clk),
        .reset                                                       (gpu_reset_n),
        .io_host_req_ready                                           (io_host_req_ready),
        .io_host_req_valid                                           (io_host_req_valid),
        .io_host_req_bits_host_wg_id                                 (io_host_req_bits_host_wg_id),
        .io_host_req_bits_host_num_wf                                (io_host_req_bits_host_num_wf),
        .io_host_req_bits_host_wf_size                               (io_host_req_bits_host_wf_size),
        .io_host_req_bits_host_start_pc                              (io_host_req_bits_host_start_pc),
        .io_host_req_bits_host_kernel_asid                           (io_host_req_bits_host_kernel_asid),
        .io_host_req_bits_host_kernel_size_3d_0                      (io_host_req_bits_host_kernel_size_3d_0),
        .io_host_req_bits_host_kernel_size_3d_1                      (io_host_req_bits_host_kernel_size_3d_1),
        .io_host_req_bits_host_kernel_size_3d_2                      (io_host_req_bits_host_kernel_size_3d_2),
        .io_host_req_bits_host_csr_knl                               (io_host_req_bits_host_csr_knl),
        .io_host_req_bits_host_vgpr_size_total                       (io_host_req_bits_host_vgpr_size_total),
        .io_host_req_bits_host_sgpr_size_total                       (io_host_req_bits_host_sgpr_size_total),
        .io_host_req_bits_host_lds_size_total                        (io_host_req_bits_host_lds_size_total),
        .io_host_req_bits_host_vgpr_size_per_wf                      (io_host_req_bits_host_vgpr_size_per_wf),
        .io_host_req_bits_host_sgpr_size_per_wf                      (io_host_req_bits_host_sgpr_size_per_wf),
        .io_host_req_bits_host_pds_size_per_wf                       (io_host_req_bits_host_pds_size_per_wf),
        .io_host_req_bits_host_pds_baseaddr                          (io_host_req_bits_host_pds_baseaddr),
        .io_host_req_bits_host_gds_baseaddr                          (io_host_req_bits_host_gds_baseaddr),
        .io_host_req_bits_host_gds_size_total                        (io_host_req_bits_host_gds_size_total),
        .io_host_req_bits_host_asid                                  (io_host_req_bits_host_asid),
        .io_host_rsp_ready                                           (io_host_rsp_ready),
        .io_host_rsp_valid                                           (io_host_rsp_valid),
        .io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id      (io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id),
        .io_out_a_0_ready                                            (g_a_ready),
        .io_out_a_0_valid                                            (g_a_valid),
        .io_out_a_0_bits_opcode                                      (g_a_opcode),
        .io_out_a_0_bits_size                                        (g_a_size),
        .io_out_a_0_bits_source                                      (g_a_source),
        .io_out_a_0_bits_address                                     (g_a_address),
        .io_out_a_0_bits_mask                                        (g_a_mask),
        .io_out_a_0_bits_data                                        (g_a_data),
        .io_out_a_0_bits_param                                       (g_a_param),
        .io_out_a_0_bits_spike_info_pc                               (g_a_spike_info_pc),
        .io_out_a_0_bits_spike_info_vaddr                            (g_a_spike_info_vaddr),
        .io_out_d_0_ready                                            (g_d_ready),
        .io_out_d_0_valid                                            (g_d_valid),
        .io_out_d_0_bits_opcode                                      (g_d_opcode),
        .io_out_d_0_bits_size                                        (g_d_size),
        .io_out_d_0_bits_source                                      (g_d_source),
        .io_out_d_0_bits_data                                        (g_d_data),
        .io_out_d_0_bits_param                                       (g_d_param),
        .io_inst_cnt_0                                               (),
        .io_inst_cnt_1                                               (),
        .io_cycle_cnt                                                (io_cycle_cnt),
        .io_icache_invalidate                                        (io_icache_invalidate)
    );

    // ----------------------------------------------------------------------
    // M03 memory_d2d_bridge
    // ----------------------------------------------------------------------
    // AXI5 master wires from bridge -> hipi_endpoint_compute
    logic        bm_aw_valid, bm_aw_ready;
    logic [47:0] bm_aw_addr;
    logic [7:0]  bm_aw_id;
    logic [7:0]  bm_aw_len;
    logic [2:0]  bm_aw_size;
    logic [1:0]  bm_aw_burst;
    logic        bm_w_valid, bm_w_ready;
    logic [127:0] bm_w_data;
    logic [15:0]  bm_w_strb;
    logic         bm_w_last;
    logic         bm_b_valid;
    logic [1:0]   bm_b_resp;
    logic [7:0]   bm_b_id;
    logic         bm_b_ready;
    logic         bm_ar_valid, bm_ar_ready;
    logic [47:0]  bm_ar_addr;
    logic [7:0]   bm_ar_id;
    logic [7:0]   bm_ar_len;
    logic [2:0]   bm_ar_size;
    logic [1:0]   bm_ar_burst;
    logic         bm_r_valid;
    logic [127:0] bm_r_data;
    logic [1:0]   bm_r_resp;
    logic         bm_r_last;
    logic [7:0]   bm_r_id;
    logic         bm_r_ready;

    // 2ff-sync for link_state_ready (hipi_sb_clk -> core_clk)
    logic        link_state_ready_sync_meta, link_state_ready_sync;
    logic [2:0]  link_state_sync_meta, link_state_sync_q;
    always_ff @(posedge core_clk or negedge core_rst_n) begin
        if (!core_rst_n) begin
            link_state_ready_sync_meta <= 1'b0;
            link_state_ready_sync      <= 1'b0;
            link_state_sync_meta       <= '0;
            link_state_sync_q          <= '0;
        end else begin
            link_state_ready_sync_meta <= ep_link_ready;
            link_state_ready_sync      <= link_state_ready_sync_meta;
            link_state_sync_meta       <= link_state_from_endpoint;
            link_state_sync_q          <= link_state_sync_meta;
        end
    end

    memory_d2d_bridge #(
        .SOURCE_WIDTH          (16),
        .AXI_ID_WIDTH          (8),
        .AXI_DATA_WIDTH        (128),
        .AXI_ADDR_WIDTH        (48),
        .BEAT_PER_LINE         (8),
        .SRC_ID_TABLE_DEPTH    (SRC_ID_TABLE_DEPTH),
        .OUTSTANDING_CAP       (OUTSTANDING_CAP),
        .ARQ_DEPTH             (ARQ_DEPTH),
        .TIMEOUT_CYCLES_DEFAULT (TIMEOUT_CYCLES_DEFAULT)
    ) u_bridge (
        .core_clk                  (core_clk),
        .reset_n                   (bridge_rst_n),
        .csr_req_valid             (bridge_csr_req_valid),
        .csr_req_wr                (bridge_csr_req_wr),
        .csr_req_addr              (bridge_csr_req_addr),
        .csr_req_wdata             (bridge_csr_req_wdata),
        .csr_req_ready             (bridge_csr_req_ready),
        .csr_req_rdata             (bridge_csr_req_rdata),
        .irq_bridge_error          (b_irq_bridge_error),
        .irq_link_fatal            (b_irq_link_fatal),
        .irq_mem_ecc               (b_irq_mem_ecc),
        .irq_security_fault        (b_irq_security_fault),
        .link_state_ready          (link_state_ready_sync),
        .remote_presence_loss      (remote_presence_loss_pulse_sync),
        .proxy_mem_ecc_fatal       (1'b0),
        .tl_a_ready                (g_a_ready),
        .tl_a_valid                (g_a_valid),
        .tl_a_opcode               (g_a_opcode),
        .tl_a_size                 (g_a_size),
        .tl_a_source               (g_a_source),
        .tl_a_address              (g_a_address),
        .tl_a_mask                 (g_a_mask),
        .tl_a_data                 (g_a_data),
        .tl_a_param               (g_a_param),
        .tl_a_spike_info_pc        (g_a_spike_info_pc),
        .tl_a_spike_info_vaddr     (g_a_spike_info_vaddr),
        .tl_d_ready                (g_d_ready),
        .tl_d_valid                (g_d_valid),
        .tl_d_opcode               (g_d_opcode),
        .tl_d_size                 (g_d_size),
        .tl_d_source               (g_d_source),
        .tl_d_data                 (g_d_data),
        .tl_d_param                (g_d_param),
        .axi_aw_valid              (bm_aw_valid),
        .axi_aw_addr               (bm_aw_addr),
        .axi_aw_id                 (bm_aw_id),
        .axi_aw_len                (bm_aw_len),
        .axi_aw_size               (bm_aw_size),
        .axi_aw_burst              (bm_aw_burst),
        .axi_aw_ready              (bm_aw_ready),
        .axi_w_valid               (bm_w_valid),
        .axi_w_data                (bm_w_data),
        .axi_w_strb                (bm_w_strb),
        .axi_w_last                (bm_w_last),
        .axi_w_ready               (bm_w_ready),
        .axi_b_valid               (bm_b_valid),
        .axi_b_resp                (bm_b_resp),
        .axi_b_id                  (bm_b_id),
        .axi_b_ready               (bm_b_ready),
        .axi_ar_valid              (bm_ar_valid),
        .axi_ar_addr               (bm_ar_addr),
        .axi_ar_id                 (bm_ar_id),
        .axi_ar_len                (bm_ar_len),
        .axi_ar_size               (bm_ar_size),
        .axi_ar_burst              (bm_ar_burst),
        .axi_ar_ready              (bm_ar_ready),
        .axi_r_valid               (bm_r_valid),
        .axi_r_data                (bm_r_data),
        .axi_r_resp                (bm_r_resp),
        .axi_r_last                (bm_r_last),
        .axi_r_id                  (bm_r_id),
        .axi_r_ready               (bm_r_ready),
        .debug_spike_trace         (b_dbg_spike_trace),
        .debug_spike_trace_valid   (b_dbg_spike_trace_valid),
        .debug_link_state_dbg      (),
        .debug_irq_link_fatal_dbg  ()
    );

    // ----------------------------------------------------------------------
    // M04 hipi_endpoint_compute
    // ----------------------------------------------------------------------
    logic [NUM_HIP_LANES-1:0] ep_tx_p, ep_tx_n;
    logic [NUM_HIP_LANES-1:0] ep_rx_p, ep_rx_n;

    hipi_endpoint_compute #(
        .PAIF_WIDTH          (PAIF_WIDTH),
        .P_LEN               (P_LEN),
        .CN_WIDTH            (CN_WIDTH),
        .NUM_LANES           (NUM_HIP_LANES),
        .ARQ_DEPTH           (ARQ_DEPTH),
        .AXI_ADDR_WIDTH      (48),
        .AXI_DATA_WIDTH      (128),
        .AXI_ID_WIDTH        (8),
        .PAIF_PIPE_STAGES    (PAIF_PIPE_STAGES),
        .CRC_PIPE_STAGES     (CRC_PIPE_STAGES),
        .HIPI_LINK_FREQ_MHZ  (HIPI_LINK_FREQ_MHZ),
        .HIPI_LANE_COUNT     (HIPI_LANE_COUNT)
    ) u_endpoint (
        .hipi_logic_clk               (hipi_logic_clk),
        .hipi_sb_clk                  (hipi_sb_clk),
        .rst_n                        (hipi_rst_n),
        .hipi_sb_rst_n                (hipi_sb_rst_n),
        .s_axi_aw_valid               (bm_aw_valid),
        .s_axi_aw_addr                (bm_aw_addr),
        .s_axi_aw_id                  (bm_aw_id),
        .s_axi_aw_len                 (bm_aw_len),
        .s_axi_aw_size                (bm_aw_size),
        .s_axi_aw_burst               (bm_aw_burst),
        .s_axi_aw_ready               (bm_aw_ready),
        .s_axi_w_valid                (bm_w_valid),
        .s_axi_w_data                 (bm_w_data),
        .s_axi_w_strb                 (bm_w_strb),
        .s_axi_w_last                 (bm_w_last),
        .s_axi_w_ready                (bm_w_ready),
        .s_axi_b_valid                (bm_b_valid),
        .s_axi_b_resp                 (bm_b_resp),
        .s_axi_b_id                   (bm_b_id),
        .s_axi_b_ready                (bm_b_ready),
        .s_axi_ar_valid               (bm_ar_valid),
        .s_axi_ar_addr                (bm_ar_addr),
        .s_axi_ar_id                  (bm_ar_id),
        .s_axi_ar_len                 (bm_ar_len),
        .s_axi_ar_size                (bm_ar_size),
        .s_axi_ar_burst               (bm_ar_burst),
        .s_axi_ar_ready               (bm_ar_ready),
        .s_axi_r_valid                (bm_r_valid),
        .s_axi_r_data                 (bm_r_data),
        .s_axi_r_resp                 (bm_r_resp),
        .s_axi_r_last                 (bm_r_last),
        .s_axi_r_id                   (bm_r_id),
        .s_axi_r_ready                (bm_r_ready),
        .csr_req_valid                (hipi_csr_req_valid),
        .csr_req_wr                   (hipi_csr_req_wr),
        .csr_req_addr                 (hipi_csr_req_addr),
        .csr_req_wdata                (hipi_csr_req_wdata),
        .csr_req_ready                (hipi_csr_req_ready),
        .csr_req_rdata                (hipi_csr_req_rdata),
        .hipi_tx_p                    (ep_tx_p),
        .hipi_tx_n                    (ep_tx_n),
        .hipi_rx_p                    (ep_rx_p),
        .hipi_rx_n                    (ep_rx_n),
        .sideband_remote_presence     (sideband_remote_presence),
        .sideband_remote_presence_out (sideband_remote_presence_out),
        .sideband_cfg_req             (sideband_cfg_req),
        .sideband_cfg_ack             (sideband_cfg_ack),
        .link_state_out               (link_state_from_endpoint),
        .link_ready                   (ep_link_ready),
        .irq_link_fatal               (ep_irq_link_fatal),
        .irq_link_degraded            (ep_irq_link_degraded)
    );

    assign hipi_tx_p = ep_tx_p;
    assign hipi_tx_n = ep_tx_n;
    assign ep_rx_p   = hipi_rx_p;
    assign ep_rx_n   = hipi_rx_n;

    // training_done for boot FSM (Phase-1: train_req sets boot_fsm to S4;
    // EP drives link_state_out; CPM observes link_state_from_endpoint)
    assign training_done_to_cpm        = ep_link_ready | ep_irq_link_degraded;
    assign remote_presence_loss_pulse_sync = 1'b0;

    assign io_status_link_state = link_state_from_endpoint;

    // ----------------------------------------------------------------------
    // M06 debug_dfx_plane
    // ----------------------------------------------------------------------
    // Bridge debug-spike trace (core_clk) -> cross into hipi_sb_clk domain
    // via 2ff synchronizers for valid, plus a 64b holding register sampled on
    // the core_clk side. trace_din format (128b):
    //   bits[63:0]   = spike_info_pc/vaddr from the bridge
    //   bits[66:64]  = link_state_from_endpoint (3b)
    //   bit  67      = irq_link_fatal (aggregated)
    //   bit  68      = irq_bridge_error
    //   bits[127:69] = reserved zero
    // (b_dbg_spike_trace / b_dbg_spike_trace_valid are declared at the top of
    // the architecture body so the u_bridge instantiation can reference them.)
    logic [63:0]  dbg_spike_sb_q;
    logic         dbg_spike_v_meta, dbg_spike_v_sync;
    logic         dbg_link_fatal_meta, dbg_link_fatal_sync;
    logic         dbg_bridge_err_meta, dbg_bridge_err_sync;

    always_ff @(posedge hipi_sb_clk or negedge hipi_sb_rst_n) begin
        if (!hipi_sb_rst_n) begin
            dbg_spike_sb_q        <= '0;
            dbg_spike_v_meta      <= 1'b0;
            dbg_spike_v_sync      <= 1'b0;
            dbg_link_fatal_meta   <= 1'b0;
            dbg_link_fatal_sync   <= 1'b0;
            dbg_bridge_err_meta   <= 1'b0;
            dbg_bridge_err_sync   <= 1'b0;
        end else begin
            // 2ff synchronizers (single-bit) + 1-deep sample of the 64b payload
            dbg_spike_v_meta    <= b_dbg_spike_trace_valid;
            dbg_spike_v_sync    <= dbg_spike_v_meta;
            if (b_dbg_spike_trace_valid) dbg_spike_sb_q <= b_dbg_spike_trace;

            dbg_link_fatal_meta <= b_irq_link_fatal | ep_irq_link_fatal;
            dbg_link_fatal_sync <= dbg_link_fatal_meta;

            dbg_bridge_err_meta <= b_irq_bridge_error;
            dbg_bridge_err_sync <= dbg_bridge_err_meta;
        end
    end

    logic [127:0] trace_din;
    logic         trace_din_valid;
    logic         trace_trigger_irq;
    logic         trace_trigger_link_error;
    logic [127:0] trace_dout;
    logic         trace_valid;

    // Pack trace payload from synchronized sources.
    assign trace_din = {57'h0,
                       dbg_bridge_err_sync,    // bit 68
                       dbg_link_fatal_sync,    // bit 67
                       link_state_from_endpoint, // bits[66:64]
                       dbg_spike_sb_q};        // bits[63:0]
    assign trace_din_valid          = dbg_spike_v_sync;
    assign trace_trigger_irq        = dbg_bridge_err_sync | dbg_link_fatal_sync;
    assign trace_trigger_link_error = dbg_link_fatal_sync;

    debug_dfx_plane #(
        .TRACE_FIFO_DEPTH (256),
        .TRACE_DATA_W     (128)
    ) u_dfx (
        .jtag_tck                 (jtag_tck),
        .jtag_tms                 (jtag_tms),
        .jtag_tdi                 (jtag_tdi),
        .jtag_trst_n              (jtag_trst_n),
        .jtag_tdo                 (jtag_tdo),
        .hipi_sb_clk              (hipi_sb_clk),
        .hipi_sb_rst_n            (hipi_sb_rst_n),
        .csr_req_valid            (dbg_csr_req_valid),
        .csr_req_wr               (dbg_csr_req_wr),
        .csr_req_addr             (dbg_csr_req_addr),
        .csr_req_wdata            (dbg_csr_req_wdata),
        .csr_req_ready            (dbg_csr_req_ready),
        .csr_req_rdata            (dbg_csr_req_rdata),
        .trace_trigger_irq        (trace_trigger_irq),
        .trace_trigger_link_error (trace_trigger_link_error),
        .trace_din                (trace_din),
        .trace_din_valid          (trace_din_valid),
        .err_inj_crc              (),
        .err_inj_ecc_single       (),
        .err_inj_ecc_double       (),
        .err_inj_arq_drop         (),
        .err_inj_mem_ecc          (),
        .trace_dout               (trace_dout),
        .trace_valid              (trace_valid)
    );

endmodule

`default_nettype wire
