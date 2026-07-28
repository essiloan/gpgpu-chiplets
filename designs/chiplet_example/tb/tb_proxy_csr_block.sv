// SPDX-License-Identifier: Apache-2.0
//
// FTP-029/030/031 — proxy_csr_block: RW latencies/ecc/throttle, RC error counter.

`timescale 1ns/1ps

module tb_proxy_csr_block;
    logic clk, rst_n;
    logic csr_req_valid, csr_req_wr;
    logic [19:0] csr_req_addr;
    logic [31:0] csr_req_wdata;
    wire  csr_req_ready;
    wire  [31:0] csr_req_rdata;
    wire [15:0] cfg_read_latency, cfg_write_latency;
    wire        cfg_ecc_enable;
    wire [6:0]  cfg_thermal_throttle_pct;
    logic       mem_ecc_error_pulse;
    wire [15:0] mem_ecc_error_counter;

    proxy_csr_block dut (
        .clk(clk), .rst_n(rst_n),
        .csr_req_valid(csr_req_valid), .csr_req_wr(csr_req_wr),
        .csr_req_addr(csr_req_addr), .csr_req_wdata(csr_req_wdata),
        .csr_req_ready(csr_req_ready), .csr_req_rdata(csr_req_rdata),
        .cfg_read_latency(cfg_read_latency), .cfg_write_latency(cfg_write_latency),
        .cfg_ecc_enable(cfg_ecc_enable),
        .cfg_thermal_throttle_pct(cfg_thermal_throttle_pct),
        .mem_ecc_error_pulse(mem_ecc_error_pulse),
        .mem_ecc_error_counter(mem_ecc_error_counter)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    task automatic wr(input logic [19:0] a, input logic [31:0] d);
        @(negedge clk);
        csr_req_valid = 1; csr_req_wr = 1; csr_req_addr = a; csr_req_wdata = d;
        @(negedge clk);
        csr_req_valid = 0; csr_req_wr = 0;
    endtask

    task automatic rd(input logic [19:0] a, output logic [31:0] d);
        @(negedge clk);
        csr_req_valid = 1; csr_req_wr = 0; csr_req_addr = a; csr_req_wdata = 0;
        #1; d = csr_req_rdata;
        @(negedge clk);
        csr_req_valid = 0;
    endtask

    logic [31:0] r;
    initial begin
        rst_n = 0; csr_req_valid = 0; csr_req_wr = 0; csr_req_addr = 0;
        csr_req_wdata = 0; mem_ecc_error_pulse = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;

        // Defaults
        cases = cases + 1;
        if (cfg_read_latency !== 16'd50) begin errors = errors + 1; $display("FAIL rd_lat default"); end
        else $display("PASS rd_lat default=50");
        cases = cases + 1;
        if (cfg_write_latency !== 16'd20) begin errors = errors + 1; $display("FAIL wr_lat default"); end
        else $display("PASS wr_lat default=20");
        cases = cases + 1;
        if (!cfg_ecc_enable) begin errors = errors + 1; $display("FAIL ecc default"); end
        else $display("PASS ecc default=1");
        cases = cases + 1;
        if (cfg_thermal_throttle_pct !== 7'd0) begin errors = errors + 1; $display("FAIL thr default"); end
        else $display("PASS thr default=0");

        // RW
        wr(20'h00000, 32'd1234);
        wr(20'h00004, 32'd5678);
        wr(20'h00008, 32'h0);
        wr(20'h0000C, 32'd25);
        cases = cases + 1;
        if (cfg_read_latency !== 16'd1234 || cfg_write_latency !== 16'd5678 ||
            cfg_ecc_enable !== 1'b0 || cfg_thermal_throttle_pct !== 7'd25) begin
            errors = errors + 1; $display("FAIL RW cfg");
        end else $display("PASS RW cfg");

        // Error counter
        repeat(5) begin
            @(negedge clk); mem_ecc_error_pulse = 1;
            @(negedge clk); mem_ecc_error_pulse = 0;
        end
        rd(20'h00010, r);
        cases = cases + 1;
        if (r[15:0] !== 16'd5) begin errors = errors + 1; $display("FAIL err_cnt=%0d", r[15:0]); end
        else $display("PASS err_cnt=5");

        // W1C (write-any-clear)
        wr(20'h00010, 32'h0);
        rd(20'h00010, r);
        cases = cases + 1;
        if (r[15:0] !== 16'd0) begin errors = errors + 1; $display("FAIL err_cnt clear"); end
        else $display("PASS err_cnt clear");

        if (errors == 0) $display("TB_PROXY_CSR_BLOCK: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_PROXY_CSR_BLOCK: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
