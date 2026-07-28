// SPDX-License-Identifier: Apache-2.0
//
// FTP-007 / FTP-056 — addr_window_remap.
// In-window: WIN_BASE <= base+local < WIN_BASE+WIN_LIMIT.
// Out-of-window (security fault): window_violation asserts.

`timescale 1ns/1ps

module tb_addr_window_remap;
    logic clk, rst_n;
    logic [47:0] cfg_win_base;
    logic [31:0] cfg_win_limit;
    logic        in_valid;
    logic [31:0] in_addr_local;
    logic        in_is_mem_op;
    wire         out_valid;
    wire [47:0]  out_addr_global;
    wire         window_violation;

    addr_window_remap dut (
        .clk(clk), .rst_n(rst_n),
        .cfg_win_base(cfg_win_base), .cfg_win_limit(cfg_win_limit),
        .in_valid(in_valid), .in_addr_local(in_addr_local), .in_is_mem_op(in_is_mem_op),
        .out_valid(out_valid), .out_addr_global(out_addr_global),
        .window_violation(window_violation)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    task automatic chk(input logic [47:0] base, input logic [31:0] limit,
                       input logic [31:0] local_addr, input logic is_mem,
                       input logic exp_viol);
        logic [47:0] exp_g;
        cases = cases + 1;
        cfg_win_base = base; cfg_win_limit = limit;
        in_valid = 1'b1; in_addr_local = local_addr; in_is_mem_op = is_mem;
        exp_g = base + {16'h0000, local_addr};
        #1;
        if (window_violation !== exp_viol) begin
            errors = errors + 1; $display("FAIL vio base=%h local_addr=%h got=%b exp=%b", base, local_addr, window_violation, exp_viol);
        end else if (out_addr_global !== exp_g) begin
            errors = errors + 1; $display("FAIL addr base=%h local_addr=%h got=%h exp=%h", base, local_addr, out_addr_global, exp_g);
        end else $display("PASS base=%h local_addr=%h -> %h vio=%b", base, local_addr, out_addr_global, window_violation);
    endtask

    initial begin
        rst_n = 0; cfg_win_base = 0; cfg_win_limit = 0; in_valid = 0; in_addr_local = 0; in_is_mem_op = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;

        // Default window: base=0xFD00_0000_0000, limit=0x0001_0000 (64KB)
        // in-window: local = 0x0000_8000 -> addr_global = base+0x8000 = within
        chk(48'hFD00_0000_0000, 32'h0001_0000, 32'h0000_8000, 1'b1, 1'b0);

        // Boundary: local=0 -> addr_global=base (in-window)
        chk(48'hFD00_0000_0000, 32'h0001_0000, 32'h0000_0000, 1'b1, 1'b0);

        // Boundary: local=0xFFFF (max in-window) -> addr_global=base+0xFFFF (in)
        chk(48'hFD00_0000_0000, 32'h0001_0000, 32'h0000_FFFF, 1'b1, 1'b0);

        // Out-of-window: local=0x0001_0000 -> addr_global=base+limit (== upper bound, OOB)
        chk(48'hFD00_0000_0000, 32'h0001_0000, 32'h0001_0000, 1'b1, 1'b1);

        // Out-of-window: local large -> wrap below base? (no wrap in 48b)
        chk(48'hFD00_0000_0000, 32'h0001_0000, 32'hFFFF_FFFF, 1'b1, 1'b1);

        // is_mem_op=0 -> no violation even if OOB
        chk(48'hFD00_0000_0000, 32'h0001_0000, 32'hFFFF_FFFF, 1'b0, 1'b0);

        // In-valid=0 -> no violation (in_valid gates)
        in_valid = 1'b0; #1;
        cases = cases + 1;
        if (window_violation !== 1'b0) begin errors = errors + 1; $display("FAIL in_valid=0 should not assert vio"); end
        else $display("PASS in_valid=0 no violation");

        if (errors == 0) $display("TB_ADDR_WINDOW_REMAP: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_ADDR_WINDOW_REMAP: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
