// SPDX-License-Identifier: Apache-2.0
//
// FTP-012 — bridge_pkg.tl_size_to_axi_size() boundary coverage.
// Drives tl_size = 0,1,2,3,4,5,6,7,8,15,127 and checks the saturating map.
// Pure-combinational function; no clock required.

`timescale 1ns/1ps

import bridge_pkg::*;

module tb_bridge_pkg_axi_size;

    int errors = 0;
    int cases  = 0;

    task automatic chk(input logic [6:0] tl_size,
                       input logic [2:0] expected,
                       input string      note);
        logic [2:0] got;
        got = tl_size_to_axi_size(tl_size);
        cases = cases + 1;
        if (got !== expected) begin
            errors = errors + 1;
            $display("FAIL tl_size=%0d expected=%0d got=%0d (%s)",
                     tl_size, expected, got, note);
        end else begin
            $display("PASS tl_size=%0d -> axi_size=%0d (%s)",
                     tl_size, got, note);
        end
    endtask

    // err_cat_to_bit coverage
    task automatic chk_cat(input err_cat_e c, input logic [4:0] expected);
        logic [4:0] got;
        got = err_cat_to_bit(c);
        cases = cases + 1;
        if (got !== expected) begin
            errors = errors + 1;
            $display("FAIL err_cat=%0d expected=5'b%5b got=5'b%5b", c, expected, got);
        end else $display("PASS err_cat=%0d -> 5'b%5b", c, got);
    endtask

    initial begin
        // FTP-012 boundary cases
        chk(7'd0, 3'd0, "1B");
        chk(7'd1, 3'd1, "2B");
        chk(7'd2, 3'd2, "4B");
        chk(7'd3, 3'd3, "8B");
        chk(7'd4, 3'd4, "16B bridge beat");
        chk(7'd5, 3'd5, "32B IFetch");
        chk(7'd6, 3'd6, "64B");
        chk(7'd7, 3'd7, "128B cache line");
        chk(7'd8, 3'd7, "saturate >7");
        chk(7'd15, 3'd7, "saturate high");
        chk(7'd127, 3'd7, "saturate max");

        // err_cat_to_bit coverage
        chk_cat(ERR_BRIDGE_DECODE,   5'b00001);
        chk_cat(ERR_BRIDGE_TIMEOUT,  5'b00010);
        chk_cat(ERR_HIPI_LINK_ERROR, 5'b00100);
        chk_cat(ERR_MEM_ECC_FATAL,   5'b01000);
        chk_cat(ERR_SECURITY_FAULT,  5'b10000);

        if (errors == 0) $display("TB_BRIDGE_PKG_AXI_SIZE: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_BRIDGE_PKG_AXI_SIZE: FAIL (%0d errors)", errors);
        $finish;
    end

endmodule
