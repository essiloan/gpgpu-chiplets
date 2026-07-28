// SPDX-License-Identifier: Apache-2.0
//
// FTP-028 — addr_decode_48to28 truncation. C-02 fix.
// Pure-combinational; check low 28 bits pass through, high bits dropped.

`timescale 1ns/1ps

module tb_addr_decode_48to28;
    logic [47:0] addr_global;
    logic [27:0] addr_local;
    int errors = 0, cases = 0;

    addr_decode_48to28 dut (.addr_global(addr_global), .addr_local(addr_local));

    task automatic chk(input logic [47:0] g, input logic [27:0] exp, input string note);
        cases = cases + 1;
        addr_global = g;
        #1;
        if (addr_local !== exp) begin
            errors = errors + 1; $display("FAIL addr_global=%h expected=%h got=%h (%s)", g, exp, addr_local, note);
        end else $display("PASS %h -> %h (%s)", g, addr_local, note);
    endtask

    initial begin
        chk(48'h0000_0000_0000, 28'h000_0000, "zero");
        chk(48'h0000_0000_FFFF_FFFF, 28'hFFF_FFFF, "low-28 all ones");
        chk(48'hFFFF_FFFF_FFFF_FFFF, 28'hFFF_FFFF, "all ones -> truncated");
        chk(48'hABCD_EF01_2345, 28'h0123_45, "mid");
        chk(48'h0000_1000_0000, 28'h000_0000, "bit28 set -> truncated to 0");
        chk(48'h0000_0FFF_FFFF, 28'hFFF_FFFF, "max in-window");
        if (errors == 0) $display("TB_ADDR_DECODE: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_ADDR_DECODE: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
