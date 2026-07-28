// SPDX-License-Identifier: Apache-2.0
//
// M03h bridge_csr_block — host-visible CSR file for memory_d2d_bridge.
// Implements mas.md §5.7.1 `bridge_csr` block (local offset 0x5000,
// host global 0xFF00_0000_8000..BFFF). Registers per mas.json register_blocks[]:
//
//   0x00 WIN_BASE            48b RW  default 0xFD00_0000_0000
//   0x08 WIN_LIMIT           32b RW  default 0x0001_0000
//   0x10 SRC_ID_TABLE_DEPTH   8b RO  fixed = parameter
//   0x14 TIMEOUT_CYCLES      32b RW  default 4096
//   0x18 BRIDGE_ERROR_STATUS  5b RW1C read from M03g; write 1 to clear
//   0x1C IRQ_BRIDGE_ERROR     1b RO  mirror

`default_nettype none

module bridge_csr_block #(
    parameter int SRC_ID_TABLE_DEPTH = 32
) (
    input  logic        clk,
    input  logic        rst_n,

    // AXI4-Lite slave (csr_clk domain; CDC upstream of this module)
    input  logic        csr_req_valid,
    input  logic        csr_req_wr,
    input  logic [19:0] csr_req_addr,   // 20b local offset
    input  logic [31:0] csr_req_wdata,
    output logic        csr_req_ready,
    output logic [31:0] csr_req_rdata,

    // Reflect to bridge datapath
    output logic [47:0] cfg_win_base,
    output logic [31:0] cfg_win_limit,
    output logic [31:0] cfg_timeout_cycles,

    // From M03g bridge_error_mapper (read-only mirror)
    input  logic [4:0]  bridge_error_status_in,
    input  logic        irq_bridge_error_in,

    // To M03g (W1C writes pass through)
    output logic [4:0]  w1c_clear
);

    // Register storage
    logic [47:0] win_base_q;
    logic [31:0] win_limit_q;
    logic [31:0] timeout_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            win_base_q <= 48'hFD00_0000_0000;
            win_limit_q <= 32'h0001_0000;
            timeout_q   <= 32'd4096;
        end else if (csr_req_valid && csr_req_wr && csr_req_ready) begin
            case (csr_req_addr[19:0])
                20'h00000: win_base_q[31:0]  <= csr_req_wdata;
                20'h00004: win_base_q[47:32] <= csr_req_wdata[15:0];
                20'h00008: win_limit_q       <= csr_req_wdata;
                20'h00014: timeout_q         <= csr_req_wdata;
                default:  ; // RO / W1C handled separately
            endcase
        end
    end

    // W1C passthrough for BRIDGE_ERROR_STATUS (0x18)
    always_comb begin
        w1c_clear = 5'b0;
        if (csr_req_valid && csr_req_wr && csr_req_ready && csr_req_addr[19:0] == 20'h00018) begin
            w1c_clear = csr_req_wdata[4:0];
        end
    end

    // Read mux
    always_comb begin
        csr_req_rdata = 32'h0;
        case (csr_req_addr[19:0])
            20'h00000: csr_req_rdata = win_base_q[31:0];
            20'h00004: csr_req_rdata = {16'h0, win_base_q[47:32]};
            20'h00008: csr_req_rdata = win_limit_q;
            20'h00010: csr_req_rdata = {24'h0, 8'(SRC_ID_TABLE_DEPTH)};
            20'h00014: csr_req_rdata = timeout_q;
            20'h00018: csr_req_rdata = {27'h0, bridge_error_status_in};
            20'h0001C: csr_req_rdata = {31'h0, irq_bridge_error_in};
            default:   csr_req_rdata = 32'h0;
        endcase
    end

    assign csr_req_ready      = 1'b1;
    assign cfg_win_base       = win_base_q;
    assign cfg_win_limit      = win_limit_q;
    assign cfg_timeout_cycles = timeout_q;

endmodule

`default_nettype wire
