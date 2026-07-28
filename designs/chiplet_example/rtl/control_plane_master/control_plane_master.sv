// SPDX-License-Identifier: Apache-2.0
//
// M01 control_plane_master — boot FSM + CSR fabric + reset/clock gating +
// irq aggregator. Implements mas.md §2.8 and boot_fsm.md.
//
// Boot FSM states (4-bit per AMB-06 LO fix):
//   S0..S8 + S_ERR. State[3] distinguishes S7/S8 (S7=0111, S8=1000).
//
// Outputs:
//   - per-domain reset_n and clk_en (M01c)
//   - irq_* aggregated outputs (M01d)
//   - boot_fsm_state visible in CSR
//   - io_cycle_cnt[19:0] free-running (drives GPU.io_cycle_cnt, E-02)
//   - io_icache_invalidate CSR-triggered pulse (E-03)

`default_nettype none

module control_plane_master #(
    parameter int CYCLE_CNT_WIDTH = 20
) (
    input  logic        host_clk,
    input  logic        core_clk,
    input  logic        csr_clk,
    input  logic        hipi_sb_clk,
    input  logic        mem_clk,
    input  logic        por_n,

    // PLL status (async, sampled in core_clk)
    input  logic        core_pll_locked,
    input  logic        hipi_pll_locked,

    // Sideband / training status (2ff-synced into host_clk)
    input  logic        sideband_remote_presence,
    input  logic        training_done,
    input  logic [2:0]  link_state_from_endpoint,
    input  logic        mem_init_done,

    // Host CSR (AXI4-Lite subset, csr_clk)
    input  logic        host_csr_req_valid,
    input  logic        host_csr_req_wr,
    input  logic [31:0] host_csr_req_addr,
    input  logic [31:0] host_csr_req_wdata,
    output logic        host_csr_req_ready,
    output logic [31:0] host_csr_req_rdata,

    // Routed CSR downstream (per-block)
    //   Compute hipi CSR (hipi_sb_clk domain; CDC inside the target)
    output logic        hipi_csr_req_valid,
    output logic        hipi_csr_req_wr,
    output logic [15:0] hipi_csr_req_addr,
    output logic [31:0] hipi_csr_req_wdata,
    input  logic        hipi_csr_req_ready,
    input  logic [31:0] hipi_csr_req_rdata,

    //   Bridge CSR (core_clk domain; CDC handled upstream of this module)
    output logic        bridge_csr_req_valid,
    output logic        bridge_csr_req_wr,
    output logic [19:0] bridge_csr_req_addr,
    output logic [31:0] bridge_csr_req_wdata,
    input  logic        bridge_csr_req_ready,
    input  logic [31:0] bridge_csr_req_rdata,

    //   Proxy CSR (mem_clk domain)
    output logic        proxy_csr_req_valid,
    output logic        proxy_csr_req_wr,
    output logic [19:0] proxy_csr_req_addr,
    output logic [31:0] proxy_csr_req_wdata,
    input  logic        proxy_csr_req_ready,
    input  logic [31:0] proxy_csr_req_rdata,

    //   Debug CSR (hipi_sb_clk domain)
    output logic        dbg_csr_req_valid,
    output logic        dbg_csr_req_wr,
    output logic [15:0] dbg_csr_req_addr,
    output logic [31:0] dbg_csr_req_wdata,
    input  logic        dbg_csr_req_ready,
    input  logic [31:0] dbg_csr_req_rdata,

    // Per-domain reset_n / clk_en outputs (M01c)
    output logic        core_rst_n,
    output logic        hipi_rst_n,
    output logic        hipi_sb_rst_n,
    output logic        mem_rst_n,
    output logic        csr_rst_n,
    output logic        bridge_rst_n,
    output logic        gpu_reset_n,        // active-HIGH (Chisel convention)

    output logic        cgpu_clk_en,
    output logic        bridge_clk_en,
    output logic        hipi_clk_en,
    output logic        mem_clk_en,

    // Free-running cycle counter for GPU.io_cycle_cnt (E-02)
    output logic [CYCLE_CNT_WIDTH-1:0] io_cycle_cnt,
    output logic        io_icache_invalidate,

    // Boot FSM state (CSR visible)
    output logic [3:0]  boot_fsm_state,

    // IRQ inputs from subsystems (aggregated)
    input  logic        i_link_fatal,
    input  logic        i_link_degraded,
    input  logic        i_bridge_error,
    input  logic        i_mem_ecc,
    input  logic        i_security_fault,

    // Aggregated IRQ outputs (host_clk domain)
    output logic        irq_link_fatal,
    output logic        irq_link_degraded,
    output logic        irq_bridge_error,
    output logic        irq_mem_ecc,
    output logic        irq_security_fault
);

    // ----------------------------------------------------------------------
    // Boot FSM (M01a)
    // ----------------------------------------------------------------------
    typedef enum logic [3:0] {
        S0_POR_ASSERT       = 4'd0,
        S1_CLK_STABLE       = 4'd1,
        S2_DBG_SB_AVAILABLE = 4'd2,
        S3_HIPI_CFG_NEG     = 4'd3,
        S4_HIPI_TRAINING    = 4'd4,
        S5_MEM_PROXY_INIT   = 4'd5,
        S6_BRIDGE_CFG       = 4'd6,
        S7_DATA_PLANE_EN    = 4'd7,
        S8_RUN              = 4'd8,
        S_ERR               = 4'd15
    } boot_state_t;

    boot_state_t boot_q, boot_d;
    logic [2:0]  cfg_retry_q, cfg_retry_d;
    logic        bridge_cfg_done_q;

    always_comb begin
        boot_d        = boot_q;
        cfg_retry_d   = cfg_retry_q;

        case (boot_q)
            S0_POR_ASSERT:       if (por_n)                              boot_d = S1_CLK_STABLE;
            S1_CLK_STABLE:       if (core_pll_locked && hipi_pll_locked) boot_d = S2_DBG_SB_AVAILABLE;
            S2_DBG_SB_AVAILABLE: if (sideband_remote_presence)           boot_d = S3_HIPI_CFG_NEG;
            S3_HIPI_CFG_NEG:     if (training_done)                      boot_d = S4_HIPI_TRAINING;
            S4_HIPI_TRAINING: begin
                if (link_state_from_endpoint == 3'b010 /*READY*/ ||
                    link_state_from_endpoint == 3'b011 /*DEGRADED*/) begin
                    boot_d = S5_MEM_PROXY_INIT;
                end else if (link_state_from_endpoint == 3'b100 /*ERROR*/ &&
                             cfg_retry_q >= 3'd3) begin
                    boot_d = S_ERR;
                end else if (link_state_from_endpoint == 3'b100 &&
                             cfg_retry_q < 3'd3) begin
                    boot_d      = S3_HIPI_CFG_NEG;
                    cfg_retry_d = cfg_retry_q + 3'd1;
                end
            end
            S5_MEM_PROXY_INIT:   if (mem_init_done)                      boot_d = S6_BRIDGE_CFG;
            S6_BRIDGE_CFG:       if (bridge_cfg_done_q)                  boot_d = S7_DATA_PLANE_EN;
            S7_DATA_PLANE_EN:    boot_d = S8_RUN;
            S8_RUN:              boot_d = S8_RUN;
            S_ERR:               boot_d = S_ERR;
            default:             boot_d = S0_POR_ASSERT;
        endcase

        if (!por_n) boot_d = S0_POR_ASSERT;
    end

    always_ff @(posedge host_clk or negedge por_n) begin
        if (!por_n) begin
            boot_q              <= S0_POR_ASSERT;
            cfg_retry_q         <= '0;
            bridge_cfg_done_q   <= 1'b0;
        end else begin
            boot_q              <= boot_d;
            cfg_retry_q         <= cfg_retry_d;
            // bridge_cfg_done: set when host writes a sentinel CSR (Phase-1:
            // assert after entering S6 + bridge_cfg CSR bit being written).
            if (boot_q == S6_BRIDGE_CFG && bridge_csr_req_valid) begin
                bridge_cfg_done_q <= 1'b1;
            end else if (boot_q == S0_POR_ASSERT) begin
                bridge_cfg_done_q <= 1'b0;
            end
        end
    end

    assign boot_fsm_state = boot_q;

    // ----------------------------------------------------------------------
    // Reset / clock gating (M01c)
    // ----------------------------------------------------------------------
    assign csr_rst_n    = (boot_q != S0_POR_ASSERT) ? por_n : 1'b0;
    assign hipi_sb_rst_n = (boot_q inside {S2_DBG_SB_AVAILABLE,
                                            S3_HIPI_CFG_NEG, S4_HIPI_TRAINING,
                                            S5_MEM_PROXY_INIT, S6_BRIDGE_CFG,
                                            S7_DATA_PLANE_EN, S8_RUN}) ? por_n : 1'b0;
    assign hipi_rst_n   = (boot_q inside {S4_HIPI_TRAINING, S5_MEM_PROXY_INIT,
                                            S6_BRIDGE_CFG, S7_DATA_PLANE_EN, S8_RUN}) ? por_n : 1'b0;
    assign mem_rst_n    = (boot_q inside {S5_MEM_PROXY_INIT, S6_BRIDGE_CFG,
                                            S7_DATA_PLANE_EN, S8_RUN}) ? por_n : 1'b0;
    assign bridge_rst_n = (boot_q inside {S6_BRIDGE_CFG, S7_DATA_PLANE_EN, S8_RUN}) ? por_n : 1'b0;
    assign core_rst_n   = (boot_q inside {S7_DATA_PLANE_EN, S8_RUN}) ? por_n : 1'b0;

    // GPU reset is active-high (Chisel). Inverted core_rst_n.
    assign gpu_reset_n  = ~core_rst_n;

    assign cgpu_clk_en  = (boot_q != S0_POR_ASSERT);
    assign bridge_clk_en = (boot_q inside {S6_BRIDGE_CFG, S7_DATA_PLANE_EN, S8_RUN});
    assign hipi_clk_en  = (boot_q inside {S4_HIPI_TRAINING, S5_MEM_PROXY_INIT,
                                            S6_BRIDGE_CFG, S7_DATA_PLANE_EN, S8_RUN});
    assign mem_clk_en   = (boot_q inside {S5_MEM_PROXY_INIT, S6_BRIDGE_CFG,
                                            S7_DATA_PLANE_EN, S8_RUN});

    // ----------------------------------------------------------------------
    // Cycle counter (E-02: drives GPU.io_cycle_cnt[19:0])
    // ----------------------------------------------------------------------
    logic [CYCLE_CNT_WIDTH-1:0] cyc_cnt_q;
    always_ff @(posedge core_clk or negedge core_rst_n) begin
        if (!core_rst_n) cyc_cnt_q <= '0;
        else             cyc_cnt_q <= cyc_cnt_q + 1'b1;
    end
    assign io_cycle_cnt = cyc_cnt_q;

    // i_icache_invalidate: Phase-1 tie-low (host CSR trigger; not yet wired)
    assign io_icache_invalidate = 1'b0;

    // ----------------------------------------------------------------------
    // CSR decoder / router (M01b)
    // Top 8b of host_csr_req_addr decodes the target block.
    // ----------------------------------------------------------------------
    logic [7:0] csr_target;
    assign csr_target = host_csr_req_addr[31:24];

    always_comb begin
        hipi_csr_req_valid   = 1'b0;
        hipi_csr_req_wr      = 1'b0;
        hipi_csr_req_addr    = host_csr_req_addr[15:0];
        hipi_csr_req_wdata   = host_csr_req_wdata;
        bridge_csr_req_valid = 1'b0;
        bridge_csr_req_wr    = 1'b0;
        bridge_csr_req_addr  = host_csr_req_addr[19:0];
        bridge_csr_req_wdata = host_csr_req_wdata;
        proxy_csr_req_valid  = 1'b0;
        proxy_csr_req_wr     = 1'b0;
        proxy_csr_req_addr   = host_csr_req_addr[19:0];
        proxy_csr_req_wdata  = host_csr_req_wdata;
        dbg_csr_req_valid    = 1'b0;
        dbg_csr_req_wr       = 1'b0;
        dbg_csr_req_addr     = host_csr_req_addr[15:0];
        dbg_csr_req_wdata    = host_csr_req_wdata;
        host_csr_req_ready   = 1'b0;
        host_csr_req_rdata   = 32'h0;

        case (csr_target)
            8'hFF: begin
                // per-block decode
                case (host_csr_req_addr[23:16])
                    8'h00: begin
                        // M01 internal (CSR visible: boot_fsm_state etc.)
                        host_csr_req_ready = 1'b1;
                        if (host_csr_req_valid && !host_csr_req_wr) begin
                            case (host_csr_req_addr[15:0])
                                16'h0000: host_csr_req_rdata = {28'h0, boot_fsm_state};
                                default:  host_csr_req_rdata = 32'h0;
                            endcase
                        end
                    end
                    8'h40: begin  // hipi CSR
                        hipi_csr_req_valid = host_csr_req_valid;
                        hipi_csr_req_wr    = host_csr_req_wr;
                        host_csr_req_ready = hipi_csr_req_ready;
                        host_csr_req_rdata = hipi_csr_req_rdata;
                    end
                    8'h80: begin  // bridge CSR
                        bridge_csr_req_valid = host_csr_req_valid;
                        bridge_csr_req_wr    = host_csr_req_wr;
                        host_csr_req_ready   = bridge_csr_req_ready;
                        host_csr_req_rdata   = bridge_csr_req_rdata;
                    end
                    8'hC0: begin  // proxy CSR
                        proxy_csr_req_valid = host_csr_req_valid;
                        proxy_csr_req_wr    = host_csr_req_wr;
                        host_csr_req_ready  = proxy_csr_req_ready;
                        host_csr_req_rdata  = proxy_csr_req_rdata;
                    end
                    default: host_csr_req_ready = 1'b1;
                endcase
            end
            8'hFD: begin  // debug CSR
                dbg_csr_req_valid  = host_csr_req_valid;
                dbg_csr_req_wr     = host_csr_req_wr;
                host_csr_req_ready = dbg_csr_req_ready;
                host_csr_req_rdata = dbg_csr_req_rdata;
            end
            default: host_csr_req_ready = 1'b1;   // unmapped: ack with zero
        endcase
    end

    // ----------------------------------------------------------------------
    // IRQ aggregator (M01d)
    // Sticky + mask. Phase-1: pass through (no masking).
    // ----------------------------------------------------------------------
    assign irq_link_fatal    = i_link_fatal;
    assign irq_link_degraded = i_link_degraded;
    assign irq_bridge_error  = i_bridge_error;
    assign irq_mem_ecc       = i_mem_ecc;
    assign irq_security_fault = i_security_fault;

endmodule

`default_nettype wire
