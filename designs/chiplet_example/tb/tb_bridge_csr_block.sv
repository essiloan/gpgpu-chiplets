// SPDX-License-Identifier: Apache-2.0
//
// FTP (CSR) — bridge_csr_block.
// RW WIN_BASE/WIN_LIMIT/TIMEOUT_CYCLES, RO SRC_ID_TABLE_DEPTH, RW1C BRIDGE_ERROR_STATUS, RO IRQ.

`timescale 1ns/1ps

module tb_bridge_csr_block;
    logic clk, rst_n;
    logic csr_req_valid, csr_req_wr;
    logic [19:0] csr_req_addr;
    logic [31:0] csr_req_wdata;
    wire  csr_req_ready;
    wire  [31:0] csr_req_rdata;
    wire [47:0] cfg_win_base;
    wire [31:0] cfg_win_limit;
    wire [31:0] cfg_timeout_cycles;
    logic [4:0] bridge_error_status_in;
    logic       irq_bridge_error_in;
    wire [4:0]  w1c_clear;

    bridge_csr_block #(.SRC_ID_TABLE_DEPTH(32)) dut (
        .clk(clk), .rst_n(rst_n),
        .csr_req_valid(csr_req_valid), .csr_req_wr(csr_req_wr),
        .csr_req_addr(csr_req_addr), .csr_req_wdata(csr_req_wdata),
        .csr_req_ready(csr_req_ready), .csr_req_rdata(csr_req_rdata),
        .cfg_win_base(cfg_win_base), .cfg_win_limit(cfg_win_limit),
        .cfg_timeout_cycles(cfg_timeout_cycles),
        .bridge_error_status_in(bridge_error_status_in),
        .irq_bridge_error_in(irq_bridge_error_in),
        .w1c_clear(w1c_clear)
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
        #1;
        d = csr_req_rdata;
        @(negedge clk);
        csr_req_valid = 0;
    endtask

    logic [31:0] rdata;
    initial begin
        rst_n = 0; csr_req_valid = 0; csr_req_wr = 0; csr_req_addr = 0;
        csr_req_wdata = 0; bridge_error_status_in = 5'b00000; irq_bridge_error_in = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // Defaults
        cases = cases + 1;
        if (cfg_win_base !== 48'hFD00_0000_0000) begin errors = errors + 1; $display("FAIL default win_base=%h", cfg_win_base); end
        else $display("PASS default win_base");
        cases = cases + 1;
        if (cfg_win_limit !== 32'h0001_0000) begin errors = errors + 1; $display("FAIL default win_limit=%h", cfg_win_limit); end
        else $display("PASS default win_limit");
        cases = cases + 1;
        if (cfg_timeout_cycles !== 32'd4096) begin errors = errors + 1; $display("FAIL default timeout=%0d", cfg_timeout_cycles); end
        else $display("PASS default timeout");

        // RO SRC_ID_TABLE_DEPTH
        rd(20'h00010, rdata);
        cases = cases + 1;
        if (rdata[7:0] !== 8'd32) begin errors = errors + 1; $display("FAIL depth ro=%0d", rdata[7:0]); end
        else $display("PASS depth=32 RO");

        // RW WIN_BASE low
        wr(20'h00000, 32'hDEAD_BEEF);
        rd(20'h00000, rdata);
        cases = cases + 1;
        if (cfg_win_base[31:0] !== 32'hDEAD_BEEF || rdata !== 32'hDEAD_BEEF) begin
            errors = errors + 1; $display("FAIL win_base[31:0] cfg=%h rdata=%h", cfg_win_base[31:0], rdata);
        end else $display("PASS win_base[31:0]");

        // RW WIN_BASE high
        wr(20'h00004, 32'h0000_BEEF);
        rd(20'h00004, rdata);
        cases = cases + 1;
        if (cfg_win_base[47:32] !== 16'hBEEF || rdata[15:0] !== 16'hBEEF) begin
            errors = errors + 1; $display("FAIL win_base[47:32]");
        end else $display("PASS win_base[47:32]");

        // RW WIN_LIMIT
        wr(20'h00008, 32'hCAFE_BABE);
        cases = cases + 1;
        if (cfg_win_limit !== 32'hCAFE_BABE) begin errors = errors + 1; $display("FAIL win_limit"); end
        else $display("PASS win_limit");

        // RW TIMEOUT
        wr(20'h00014, 32'd12345);
        cases = cases + 1;
        if (cfg_timeout_cycles !== 32'd12345) begin errors = errors + 1; $display("FAIL timeout"); end
        else $display("PASS timeout");

        // BRIDGE_ERROR_STATUS RO mirror
        bridge_error_status_in = 5'b10101;
        rd(20'h00018, rdata);
        cases = cases + 1;
        if (rdata[4:0] !== 5'b10101) begin errors = errors + 1; $display("FAIL status ro=%b", rdata[4:0]); end
        else $display("PASS status RO mirror");

        // W1C passthrough
        irq_bridge_error_in = 1;
        rd(20'h0001C, rdata);
        cases = cases + 1;
        if (rdata[0] !== 1'b1) begin errors = errors + 1; $display("FAIL irq ro"); end
        else $display("PASS irq RO");

        wr(20'h00018, 32'h00000007);
        cases = cases + 1;
        if (w1c_clear !== 5'b00111) begin errors = errors + 1; $display("FAIL w1c=%b", w1c_clear); end
        else $display("PASS w1c passthrough");

        if (errors == 0) $display("TB_BRIDGE_CSR_BLOCK: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_BRIDGE_CSR_BLOCK: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
