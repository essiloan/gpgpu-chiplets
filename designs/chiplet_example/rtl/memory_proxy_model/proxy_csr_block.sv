// SPDX-License-Identifier: Apache-2.0
//
// M12e proxy_csr_block — host-visible CSR file for memory_proxy_model.
// Implements mas.md §5.7.1 `proxy_csr` block (local offset 0x6000,
// host global 0xFF00_0000_C000..FFFF). Registers per mas.json register_blocks[]:
//
//   0x00 CFG_READ_LATENCY         16b RW  default 50
//   0x04 CFG_WRITE_LATENCY        16b RW  default 20
//   0x08 CFG_ECC_ENABLE            1b RW  default 1
//   0x0C CFG_THERMAL_THROTTLE_PCT  7b RW  default 0   (AMB-03 fix)
//   0x10 MEM_ECC_ERROR_COUNTER    16b RC

`default_nettype none

module proxy_csr_block (
    input  logic        clk,        // mem_clk
    input  logic        rst_n,

    input  logic        csr_req_valid,
    input  logic        csr_req_wr,
    input  logic [19:0] csr_req_addr,
    input  logic [31:0] csr_req_wdata,
    output logic        csr_req_ready,
    output logic [31:0] csr_req_rdata,

    output logic [15:0] cfg_read_latency,
    output logic [15:0] cfg_write_latency,
    output logic        cfg_ecc_enable,
    output logic [6:0]  cfg_thermal_throttle_pct,

    // ECC error pulse (single + double, aggregated)
    input  logic        mem_ecc_error_pulse,
    output logic [15:0] mem_ecc_error_counter
);

    logic [15:0] rd_lat_q, rd_lat_d;
    logic [15:0] wr_lat_q, wr_lat_d;
    logic        ecc_en_q, ecc_en_d;
    logic [6:0]  thr_q,    thr_d;
    logic [15:0] err_cnt_q, err_cnt_d;

    always_comb begin
        rd_lat_d  = rd_lat_q;
        wr_lat_d  = wr_lat_q;
        ecc_en_d  = ecc_en_q;
        thr_d     = thr_q;
        err_cnt_d = err_cnt_q;

        // Saturating counter
        if (mem_ecc_error_pulse && err_cnt_q != 16'hFFFF) begin
            err_cnt_d = err_cnt_q + 16'd1;
        end

        if (csr_req_valid && csr_req_wr && csr_req_ready) begin
            case (csr_req_addr[19:0])
                20'h00000: rd_lat_d  = csr_req_wdata[15:0];
                20'h00004: wr_lat_d  = csr_req_wdata[15:0];
                20'h00008: ecc_en_d  = csr_req_wdata[0];
                20'h0000C: thr_d     = csr_req_wdata[6:0];
                20'h00010: err_cnt_d = 16'h0;     // write-any-to-clear
                default:   ;
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_lat_q  <= 16'd50;
            wr_lat_q  <= 16'd20;
            ecc_en_q  <= 1'b1;
            thr_q     <= 7'd0;
            err_cnt_q <= 16'h0;
        end else begin
            rd_lat_q  <= rd_lat_d;
            wr_lat_q  <= wr_lat_d;
            ecc_en_q  <= ecc_en_d;
            thr_q     <= thr_d;
            err_cnt_q <= err_cnt_d;
        end
    end

    always_comb begin
        csr_req_rdata = 32'h0;
        case (csr_req_addr[19:0])
            20'h00000: csr_req_rdata = {16'h0, rd_lat_q};
            20'h00004: csr_req_rdata = {16'h0, wr_lat_q};
            20'h00008: csr_req_rdata = {31'h0, ecc_en_q};
            20'h0000C: csr_req_rdata = {25'h0, thr_q};
            20'h00010: csr_req_rdata = {16'h0, err_cnt_q};
            default:   csr_req_rdata = 32'h0;
        endcase
    end

    assign csr_req_ready             = 1'b1;
    assign cfg_read_latency          = rd_lat_q;
    assign cfg_write_latency         = wr_lat_q;
    assign cfg_ecc_enable            = ecc_en_q;
    assign cfg_thermal_throttle_pct  = thr_q;
    assign mem_ecc_error_counter     = err_cnt_q;

endmodule

`default_nettype wire
