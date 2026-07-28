// SPDX-License-Identifier: Apache-2.0
//
// M12 memory_proxy_model — wraps the frozen DRAM_AXI_VIP black box (M13).
// Per mas.md §2.6 and directive 5 to RTL guru, M12 MUST wrap M13; M13's ports
// MUST NOT be renamed, resized, or regenerated.
//
// Pipeline: bridge (or M11) AXI5 master -> M12b addr_decode_48to28 ->
//   M12a axi_burst_reshape (8x128b -> 1x1024b) -> DRAM_AXI_VIP.
//
// Implements AMB-03 thermal throttle (cfg_thermal_throttle_pct: every
// 100-cycle window, gate s_axi_r_ready and s_axi_aw_ready for N cycles).

`default_nettype none

module memory_proxy_model #(
    parameter int BRIDGE_DATA_W = 128,
    parameter int VIP_DATA_W    = 1024,
    parameter int BEAT_PER_LINE = 8,
    parameter int AXI_ID_WIDTH  = 8,
    parameter int AXI_ADDR_WIDTH = 48
) (
    input  logic                          mem_clk,
    input  logic                          rst_n,

    // AXI5 slave (toward upstream: hipi_endpoint_memory or test harness)
    input  logic                          s_axi_aw_valid,
    input  logic [AXI_ADDR_WIDTH-1:0]     s_axi_aw_addr,
    input  logic [AXI_ID_WIDTH-1:0]       s_axi_aw_id,
    input  logic [7:0]                    s_axi_aw_len,
    input  logic [2:0]                    s_axi_aw_size,
    input  logic [1:0]                    s_axi_aw_burst,
    output logic                          s_axi_aw_ready,

    input  logic                          s_axi_w_valid,
    input  logic [BRIDGE_DATA_W-1:0]      s_axi_w_data,
    input  logic [BRIDGE_DATA_W/8-1:0]    s_axi_w_strb,
    input  logic                          s_axi_w_last,
    output logic                          s_axi_w_ready,

    output logic                          s_axi_b_valid,
    output logic [1:0]                    s_axi_b_resp,
    output logic [AXI_ID_WIDTH-1:0]       s_axi_b_id,
    input  logic                          s_axi_b_ready,

    input  logic                          s_axi_ar_valid,
    input  logic [AXI_ADDR_WIDTH-1:0]     s_axi_ar_addr,
    input  logic [AXI_ID_WIDTH-1:0]       s_axi_ar_id,
    input  logic [7:0]                    s_axi_ar_len,
    input  logic [2:0]                    s_axi_ar_size,
    input  logic [1:0]                    s_axi_ar_burst,
    output logic                          s_axi_ar_ready,

    output logic                          s_axi_r_valid,
    output logic [BRIDGE_DATA_W-1:0]      s_axi_r_data,
    output logic [1:0]                    s_axi_r_resp,
    output logic                          s_axi_r_last,
    output logic [AXI_ID_WIDTH-1:0]       s_axi_r_id,
    input  logic                          s_axi_r_ready,

    // CSR (AXI4-Lite subset, mem_clk domain)
    input  logic                          csr_req_valid,
    input  logic                          csr_req_wr,
    input  logic [19:0]                   csr_req_addr,
    input  logic [31:0]                   csr_req_wdata,
    output logic                          csr_req_ready,
    output logic [31:0]                   csr_req_rdata,

    // Status / IRQ
    output logic                          irq_mem_ecc_corrected,
    output logic                          irq_mem_ecc_fatal,
    output logic                          status_mem_init_done,
    output logic                          status_mem_ready
);

    // ----- CSR block -----
    logic [15:0] cfg_read_latency;
    logic [15:0] cfg_write_latency;
    logic        cfg_ecc_enable;
    logic [6:0]  cfg_thermal_throttle_pct;
    logic [15:0] mem_ecc_error_counter;
    logic        mem_ecc_error_pulse;

    proxy_csr_block u_csr (
        .clk                       (mem_clk),
        .rst_n                     (rst_n),
        .csr_req_valid             (csr_req_valid),
        .csr_req_wr                (csr_req_wr),
        .csr_req_addr              (csr_req_addr),
        .csr_req_wdata             (csr_req_wdata),
        .csr_req_ready             (csr_req_ready),
        .csr_req_rdata             (csr_req_rdata),
        .cfg_read_latency          (cfg_read_latency),
        .cfg_write_latency         (cfg_write_latency),
        .cfg_ecc_enable            (cfg_ecc_enable),
        .cfg_thermal_throttle_pct  (cfg_thermal_throttle_pct),
        .mem_ecc_error_pulse       (mem_ecc_error_pulse),
        .mem_ecc_error_counter     (mem_ecc_error_counter)
    );

    // ----- Thermal throttle (AMB-03 fix) -----
    // Every 100-cycle window, gate ready signals for N cycles where N=throttle_pct
    logic [6:0]  throttle_window_q;
    logic [6:0]  throttle_active_q;
    logic        throttle_block;

    always_ff @(posedge mem_clk or negedge rst_n) begin
        if (!rst_n) begin
            throttle_window_q  <= 7'd0;
            throttle_active_q  <= 7'd0;
        end else begin
            if (throttle_window_q >= 7'd99) begin
                throttle_window_q <= 7'd0;
                throttle_active_q <= cfg_thermal_throttle_pct;
            end else begin
                throttle_window_q <= throttle_window_q + 7'd1;
                if (throttle_active_q > 7'd0) begin
                    throttle_active_q <= throttle_active_q - 7'd1;
                end
            end
        end
    end
    assign throttle_block = (throttle_active_q != 7'd0);

    // ----- addr_decode_48to28 -----
    logic [27:0] decoded_addr;
    logic [47:0] active_aw_addr;
    logic [47:0] active_ar_addr;

    // Use the in-flight AXI address for decode (combinational)
    assign active_aw_addr = s_axi_aw_addr;
    assign active_ar_addr = s_axi_ar_addr;

    // Two decoders (write and read path), each picks the right address
    logic [27:0] decoded_aw_addr;
    logic [27:0] decoded_ar_addr;
    addr_decode_48to28 u_dec_aw (.addr_global(active_aw_addr), .addr_local(decoded_aw_addr));
    addr_decode_48to28 u_dec_ar (.addr_global(active_ar_addr), .addr_local(decoded_ar_addr));

    // ----- axi_burst_reshape (M12a) -----
    logic        rs_aw_ready;
    logic        rs_w_ready;
    logic        rs_b_valid;
    logic [1:0]  rs_b_resp;
    logic [7:0]  rs_b_id;
    logic        rs_ar_ready;
    logic        rs_r_valid;
    logic [BRIDGE_DATA_W-1:0] rs_r_data;
    logic [1:0]  rs_r_resp;
    logic        rs_r_last;
    logic [7:0]  rs_r_id;

    // VIP-side signals from reshape
    logic        v_aw_valid;
    logic [27:0] v_aw_addr;
    logic [7:0]  v_aw_id;
    logic [7:0]  v_aw_len;
    logic [2:0]  v_aw_size;
    logic [1:0]  v_aw_burst;
    logic        v_aw_ready;
    logic        v_w_valid;
    logic [VIP_DATA_W-1:0] v_w_data;
    logic [VIP_DATA_W/8-1:0] v_w_strb;
    logic        v_w_last;
    logic        v_w_ready;
    logic        v_b_valid;
    logic [1:0]  v_b_resp;
    logic [7:0]  v_b_id;
    logic        v_b_ready;
    logic        v_ar_valid;
    logic [27:0] v_ar_addr;
    logic [7:0]  v_ar_id;
    logic [7:0]  v_ar_len;
    logic [2:0]  v_ar_size;
    logic [1:0]  v_ar_burst;
    logic        v_ar_ready;
    logic        v_r_valid;
    logic [VIP_DATA_W-1:0] v_r_data;
    logic [1:0]  v_r_resp;
    logic        v_r_last;
    logic [7:0]  v_r_id;
    logic        v_r_ready;

    axi_burst_reshape #(
        .BRIDGE_DATA_W (BRIDGE_DATA_W),
        .VIP_DATA_W    (VIP_DATA_W),
        .BEAT_PER_LINE (BEAT_PER_LINE)
    ) u_reshape (
        .clk             (mem_clk),
        .rst_n           (rst_n),
        .b_aw_valid      (s_axi_aw_valid),
        .b_aw_addr       (s_axi_aw_addr),
        .b_aw_id         (s_axi_aw_id),
        .b_aw_burst      (s_axi_aw_burst),
        .b_aw_ready      (rs_aw_ready),
        .b_w_valid       (s_axi_w_valid),
        .b_w_data        (s_axi_w_data),
        .b_w_strb        (s_axi_w_strb),
        .b_w_last        (s_axi_w_last),
        .b_w_ready       (rs_w_ready),
        .b_b_valid       (rs_b_valid),
        .b_b_resp        (rs_b_resp),
        .b_b_id          (rs_b_id),
        .b_b_ready       (s_axi_b_ready),
        .b_ar_valid      (s_axi_ar_valid),
        .b_ar_addr       (s_axi_ar_addr),
        .b_ar_id         (s_axi_ar_id),
        .b_ar_burst      (s_axi_ar_burst),
        .b_ar_ready      (rs_ar_ready),
        .b_r_valid       (rs_r_valid),
        .b_r_data        (rs_r_data),
        .b_r_resp        (rs_r_resp),
        .b_r_last        (rs_r_last),
        .b_r_id          (rs_r_id),
        .b_r_ready       (s_axi_r_ready),
        .v_aw_valid      (v_aw_valid),
        .v_aw_addr       (v_aw_addr),
        .v_aw_id         (v_aw_id),
        .v_aw_len        (v_aw_len),
        .v_aw_size       (v_aw_size),
        .v_aw_burst      (v_aw_burst),
        .v_aw_ready      (v_aw_ready),
        .v_w_valid       (v_w_valid),
        .v_w_data        (v_w_data),
        .v_w_strb        (v_w_strb),
        .v_w_last        (v_w_last),
        .v_w_ready       (v_w_ready),
        .v_b_valid       (v_b_valid),
        .v_b_resp        (v_b_resp),
        .v_b_id          (v_b_id),
        .v_b_ready       (v_b_ready),
        .v_ar_valid      (v_ar_valid),
        .v_ar_addr       (v_ar_addr),
        .v_ar_id         (v_ar_id),
        .v_ar_len        (v_ar_len),
        .v_ar_size       (v_ar_size),
        .v_ar_burst      (v_ar_burst),
        .v_ar_ready      (v_ar_ready),
        .v_r_valid       (v_r_valid),
        .v_r_data        (v_r_data),
        .v_r_resp        (v_r_resp),
        .v_r_last        (v_r_last),
        .v_r_id          (v_r_id),
        .v_r_ready       (v_r_ready),
        .decoded_aw_addr_in (decoded_aw_addr),
        .decoded_ar_addr_in (decoded_ar_addr)
    );

    // Thermal throttle: gate s_axi_aw_ready and s_axi_r_ready
    assign s_axi_aw_ready = rs_aw_ready && !throttle_block;
    assign s_axi_w_ready  = rs_w_ready;
    assign s_axi_b_valid  = rs_b_valid;
    assign s_axi_b_resp   = rs_b_resp;
    assign s_axi_b_id     = rs_b_id;
    assign s_axi_ar_ready = rs_ar_ready;
    assign s_axi_r_valid  = rs_r_valid;
    assign s_axi_r_data   = rs_r_data;
    assign s_axi_r_resp   = rs_r_resp;
    assign s_axi_r_last   = rs_r_last;
    assign s_axi_r_id     = rs_r_id;
    // r_ready is gated by thermal throttle (s_axi_r_ready is input; we apply
    // throttle inside reshape by gating v_r_ready):
    assign v_r_ready      = s_axi_r_ready && !throttle_block;
    assign v_b_ready      = 1'b1;

    // ----- DRAM_AXI_VIP black box (FROZEN — directive to RTL guru item 1) -----
    logic        vip_mem_ready;
    logic [31:0] vip_mem_usage;

    DRAM_AXI_VIP #(
        .DATA_WIDTH    (VIP_DATA_W),
        .STRB_WIDTH    (VIP_DATA_W/8),
        .ID_WIDTH      (8),
        .MEM_SIZE_B    (268435456)
    ) u_vip (
        .clk           (mem_clk),
        .rst_n         (rst_n),
        .aw_valid      (v_aw_valid),
        .aw_ready      (v_aw_ready),
        .aw_addr       (v_aw_addr),
        .aw_id         (v_aw_id),
        .aw_len        (v_aw_len),
        .aw_size       (v_aw_size),
        .aw_burst      (v_aw_burst),
        .w_valid       (v_w_valid),
        .w_ready       (v_w_ready),
        .w_data        (v_w_data),
        .w_strb        (v_w_strb),
        .w_last        (v_w_last),
        .b_valid       (v_b_valid),
        .b_ready       (v_b_ready),
        .b_resp        (v_b_resp),
        .b_id          (v_b_id),
        .ar_valid      (v_ar_valid),
        .ar_ready      (v_ar_ready),
        .ar_addr       (v_ar_addr),
        .ar_id         (v_ar_id),
        .ar_len        (v_ar_len),
        .ar_size       (v_ar_size),
        .ar_burst      (v_ar_burst),
        .r_valid       (v_r_valid),
        .r_ready       (v_r_ready),
        .r_data        (v_r_data),
        .r_resp        (v_r_resp),
        .r_last        (v_r_last),
        .r_id          (v_r_id),
        .mem_ready     (vip_mem_ready),
        .mem_usage     (vip_mem_usage)
    );

    // Status outputs (Phase-1: simple tie-offs since VIP is behavioral)
    assign status_mem_init_done = 1'b1;
    assign status_mem_ready     = vip_mem_ready;
    assign irq_mem_ecc_corrected = 1'b0;
    assign irq_mem_ecc_fatal    = 1'b0;
    assign mem_ecc_error_pulse  = 1'b0;

endmodule

`default_nettype wire
