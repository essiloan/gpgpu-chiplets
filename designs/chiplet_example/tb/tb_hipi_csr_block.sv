// SPDX-License-Identifier: Apache-2.0
//
// FTP (hipi CSR) — hipi_csr_block.

`timescale 1ns/1ps

module tb_hipi_csr_block;
    logic clk, rst_n;
    logic csr_req_valid, csr_req_wr;
    logic [15:0] csr_req_addr;
    logic [31:0] csr_req_wdata;
    wire  csr_req_ready;
    wire  [31:0] csr_req_rdata;
    logic [2:0]  link_state_in;
    logic [15:0] training_status_in;
    logic        crc_error_pulse;
    wire         train_req, link_reset, fallback_enable;

    hipi_csr_block dut (
        .clk(clk), .rst_n(rst_n),
        .csr_req_valid(csr_req_valid), .csr_req_wr(csr_req_wr),
        .csr_req_addr(csr_req_addr), .csr_req_wdata(csr_req_wdata),
        .csr_req_ready(csr_req_ready), .csr_req_rdata(csr_req_rdata),
        .link_state_in(link_state_in), .training_status_in(training_status_in),
        .crc_error_pulse(crc_error_pulse),
        .train_req(train_req), .link_reset(link_reset), .fallback_enable(fallback_enable)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    task automatic wr(input logic [15:0] a, input logic [31:0] d);
        @(negedge clk);
        csr_req_valid = 1; csr_req_wr = 1; csr_req_addr = a; csr_req_wdata = d;
        @(negedge clk);
        csr_req_valid = 0; csr_req_wr = 0;
    endtask

    task automatic rd(input logic [15:0] a, output logic [31:0] d);
        @(negedge clk);
        csr_req_valid = 1; csr_req_wr = 0; csr_req_addr = a; csr_req_wdata = 0;
        #1; d = csr_req_rdata;
        @(negedge clk);
        csr_req_valid = 0;
    endtask

    logic [31:0] r;
    initial begin
        rst_n = 0; csr_req_valid = 0; csr_req_wr = 0; csr_req_addr = 0;
        csr_req_wdata = 0; link_state_in = 3'b010; training_status_in = 16'hF0F0;
        crc_error_pulse = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;

        rd(16'h0000, r);
        cases = cases + 1;
        if (r[2:0] !== 3'b010) begin errors = errors + 1; $display("FAIL LINK_STATE RO"); end
        else $display("PASS LINK_STATE RO");
        rd(16'h0008, r);
        cases = cases + 1;
        if (r[15:0] !== 16'hF0F0) begin errors = errors + 1; $display("FAIL TRAIN_STATUS"); end
        else $display("PASS TRAIN_STATUS");

        wr(16'h0004, 32'h0000_0005);
        cases = cases + 1;
        if (train_req !== 1'b1 || link_reset !== 1'b0 || fallback_enable !== 1'b1) begin
            errors = errors + 1; $display("FAIL link_ctrl bits");
        end else $display("PASS link_ctrl bits");

        repeat(3) begin
            @(negedge clk); crc_error_pulse = 1;
            @(negedge clk); crc_error_pulse = 0;
        end
        rd(16'h000C, r);
        cases = cases + 1;
        if (r[15:0] !== 16'd3) begin errors = errors + 1; $display("FAIL err_cnt=%0d", r[15:0]); end
        else $display("PASS err_cnt=3");
        wr(16'h000C, 32'h0);
        rd(16'h000C, r);
        cases = cases + 1;
        if (r[15:0] !== 16'd0) begin errors = errors + 1; $display("FAIL err_cnt clear"); end
        else $display("PASS err_cnt clear");

        if (errors == 0) $display("TB_HIPI_CSR_BLOCK: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_HIPI_CSR_BLOCK: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
