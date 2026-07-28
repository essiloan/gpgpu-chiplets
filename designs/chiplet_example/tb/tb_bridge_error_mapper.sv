// SPDX-License-Identifier: Apache-2.0
//
// FTP-016 / FTP-050 / FTP-054 — bridge_error_mapper.
// Sticky W1C bits, fatal_block, irq mapping (mas.md §5.7).
// Categories: DECODE[0], TIMEOUT[1], LINK_ERROR[2], MEM_ECC[3], SECURITY[4].

`timescale 1ns/1ps

module tb_bridge_error_mapper;
    logic clk, rst_n;
    logic err_decode, err_timeout, err_link_error, err_mem_ecc_fatal, err_security_fault;
    logic [4:0] w1c_clear;
    logic       link_state_ready;
    wire [4:0]  bridge_error_status;
    wire        fatal_block;
    wire        irq_bridge_error;
    wire        irq_link_fatal;
    wire        irq_mem_ecc;
    wire        irq_security_fault;

    bridge_error_mapper dut (
        .clk(clk), .rst_n(rst_n),
        .err_decode(err_decode), .err_timeout(err_timeout),
        .err_link_error(err_link_error), .err_mem_ecc_fatal(err_mem_ecc_fatal),
        .err_security_fault(err_security_fault),
        .w1c_clear(w1c_clear), .link_state_ready(link_state_ready),
        .bridge_error_status(bridge_error_status), .fatal_block(fatal_block),
        .irq_bridge_error(irq_bridge_error), .irq_link_fatal(irq_link_fatal),
        .irq_mem_ecc(irq_mem_ecc), .irq_security_fault(irq_security_fault)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    task automatic chk_status(input logic [4:0] exp, input string note);
        cases = cases + 1;
        @(posedge clk); #1;
        if (bridge_error_status !== exp) begin
            errors = errors + 1; $display("FAIL status %s got=%b exp=%b", note, bridge_error_status, exp);
        end else $display("PASS status %s = %b", note, bridge_error_status);
    endtask

    task automatic fire(input logic d, input logic t, input logic l, input logic m, input logic s);
        @(negedge clk);
        err_decode = d; err_timeout = t; err_link_error = l;
        err_mem_ecc_fatal = m; err_security_fault = s;
        @(negedge clk);
        err_decode = 0; err_timeout = 0; err_link_error = 0;
        err_mem_ecc_fatal = 0; err_security_fault = 0;
    endtask

    initial begin
        rst_n = 0; err_decode = 0; err_timeout = 0; err_link_error = 0;
        err_mem_ecc_fatal = 0; err_security_fault = 0; w1c_clear = 0; link_state_ready = 1;
        repeat(3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);
        chk_status(5'b00000, "after reset");

        // Fire each category individually
        fire(1, 0, 0, 0, 0);
        chk_status(5'b00001, "decode");
        fire(0, 1, 0, 0, 0);
        chk_status(5'b00011, "decode+timeout");
        fire(0, 0, 1, 0, 0);
        chk_status(5'b00111, "+link");
        fire(0, 0, 0, 1, 0);
        chk_status(5'b01111, "+ecc");
        fire(0, 0, 0, 0, 1);
        chk_status(5'b11111, "+security all");

        // Check IRQ mapping
        cases = cases + 1;
        if (!irq_bridge_error || !irq_link_fatal || !irq_mem_ecc || !irq_security_fault) begin
            errors = errors + 1; $display("FAIL irq map all set");
        end else $display("PASS irq map all set");

        // W1C clear bit 4
        @(negedge clk); w1c_clear = 5'b10000;
        @(posedge clk); #1;
        w1c_clear = 0;
        chk_status(5'b01111, "after W1C[4]");

        // W1C clear all
        @(negedge clk); w1c_clear = 5'b01111;
        @(posedge clk); #1;
        w1c_clear = 0;
        chk_status(5'b00000, "after W1C all");

        // link_state_ready=0 -> fatal_block should be 1 even with no sticky
        link_state_ready = 0;
        @(posedge clk); #1;
        cases = cases + 1;
        if (!fatal_block) begin errors = errors + 1; $display("FAIL fatal_block not set on link down"); end
        else $display("PASS fatal_block set on link down");
        link_state_ready = 1;

        // Simultaneous fire
        fire(1, 1, 1, 1, 1);
        chk_status(5'b11111, "simultaneous");

        if (errors == 0) $display("TB_BRIDGE_ERROR_MAPPER: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_BRIDGE_ERROR_MAPPER: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
