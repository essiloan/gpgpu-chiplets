// SPDX-License-Identifier: Apache-2.0
//
// bb_sync_fifo async FIFO coverage (FTP: CDC isolator).
// Push N items, pop them, verify order + full/empty flags.
// Also exercises full backpressure and empty deassert.

`timescale 1ns/1ps

module tb_bb_sync_fifo;
    localparam int W = 16, D = 8;

    logic wr_clk, wr_rst_n, wr_en;
    logic [W-1:0] wr_data;
    wire  full;

    logic rd_clk, rd_rst_n, rd_en;
    wire  [W-1:0] rd_data;
    wire  empty;

    bb_sync_fifo #(.WIDTH(W), .DEPTH(D)) dut (
        .wr_clk(wr_clk), .wr_rst_n(wr_rst_n), .wr_en(wr_en), .wr_data(wr_data), .full(full),
        .rd_clk(rd_clk), .rd_rst_n(rd_rst_n), .rd_en(rd_en), .rd_data(rd_data), .empty(empty)
    );

    // Asymmetric clocks (rd slower than wr)
    initial wr_clk = 0;
    initial rd_clk = 0;
    always #5  wr_clk = ~wr_clk;
    always #7  rd_clk = ~rd_clk;

    int errors = 0, cases = 0;

    task automatic push(input logic [W-1:0] d);
        @(negedge wr_clk);
        while (full) @(negedge wr_clk);
        wr_en   = 1'b1;
        wr_data = d;
        @(negedge wr_clk);
        wr_en = 1'b0;
    endtask

    task automatic pop(ref logic [W-1:0] got);
        @(negedge rd_clk);
        while (empty) @(negedge rd_clk);
        rd_en = 1'b1;
        @(negedge rd_clk);
        rd_en = 1'b0;
        got = rd_data;
    endtask

    logic [W-1:0] got;
    initial begin
        wr_rst_n = 0; rd_rst_n = 0; wr_en = 0; wr_data = 0; rd_en = 0;
        repeat(3) @(negedge wr_clk);
        wr_rst_n = 1; rd_rst_n = 1;
        repeat(3) @(negedge wr_clk);

        // Check initial empty
        cases = cases + 1;
        if (!empty) begin errors = errors + 1; $display("FAIL not empty after reset"); end
        else $display("PASS empty after reset");

        // Push D items (fill)
        for (int i = 0; i < D; i++) push(i[W-1:0]);

        // One more should see full (backpressure)
        @(negedge wr_clk);
        cases = cases + 1;
        if (!full) begin errors = errors + 1; $display("FAIL expected full after D pushes"); end
        else $display("PASS full asserted after D pushes");

        // Pop them all and check order
        for (int i = 0; i < D; i++) begin
            pop(got);
            cases = cases + 1;
            if (got !== i[W-1:0]) begin errors = errors + 1; $display("FAIL pop[%0d] got=%h", i, got); end
        end
        @(negedge rd_clk);
        cases = cases + 1;
        if (!empty) begin errors = errors + 1; $display("FAIL not empty after draining"); end
        else $display("PASS empty after drain");

        // Concurrent push/pop test
        fork
            begin : pdr
                for (int i = 0; i < 32; i++) push(i[W-1:0]);
            end
            begin : csm
                for (int i = 0; i < 32; i++) begin
                    pop(got);
                    cases = cases + 1;
                    if (got !== i[W-1:0]) begin errors = errors + 1; $display("FAIL cnc pop[%0d] got=%h", i, got); end
                end
            end
        join

        if (errors == 0) $display("TB_BB_SYNC_FIFO: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_BB_SYNC_FIFO: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
