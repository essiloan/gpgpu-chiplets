// SPDX-License-Identifier: Apache-2.0
//
// FTP (CDC primitive) — bb_two_ff_sync 2-flop synchronizer.
// Verify: reset clears to 0; after deassert, q_dst follows d_src delayed by 2 dst_clk edges.

`timescale 1ns/1ps

module tb_bb_two_ff_sync;
    logic clk, rst_n;
    logic [3:0] d_src;
    wire  [3:0] q_dst;

    bb_two_ff_sync #(.WIDTH(4)) dut (
        .dst_clk(clk), .dst_rst_n(rst_n), .d_src(d_src), .q_dst(q_dst)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    initial begin
        rst_n = 0; d_src = 4'h0;
        repeat(3) @(posedge clk);
        if (q_dst !== 4'h0) begin errors = errors + 1; $display("FAIL reset clear"); end
        else $display("PASS reset clear");
        cases = cases + 1;

        rst_n = 1;
        d_src = 4'hA; @(posedge clk); // meta captures A
        @(posedge clk); // stable captures A
        cases = cases + 1;
        if (q_dst !== 4'hA) begin errors = errors + 1; $display("FAIL d_src=A got=%h", q_dst); end
        else $display("PASS d_src=A -> %h", q_dst);

        // Walk all values
        for (int i = 0; i < 16; i++) begin
            d_src = i[3:0];
            @(posedge clk); @(posedge clk);
            cases = cases + 1;
            if (q_dst !== i[3:0]) begin errors = errors + 1; $display("FAIL walk i=%0d got=%h", i, q_dst); end
        end
        if (errors == 0) $display("TB_TWO_FF_SYNC: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_TWO_FF_SYNC: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
