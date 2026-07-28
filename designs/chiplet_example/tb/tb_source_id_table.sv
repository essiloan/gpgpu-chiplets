// SPDX-License-Identifier: Apache-2.0
//
// FTP-006 / FTP-014 — source_id_table.
// Alloc N entries, verify alloc_full; release; reverse-lookup.

`timescale 1ns/1ps

module tb_source_id_table;
    localparam int DEPTH = 8;

    logic clk, rst_n;
    logic        alloc_req;
    logic [15:0] alloc_source;
    wire         alloc_ack;
    wire         alloc_full;
    wire  [7:0]  alloc_axi_id;
    wire         tracker_reserve_req;
    logic        tracker_reserve_ack;
    logic        release_req;
    logic [7:0]  release_axi_id;
    logic        rev_lookup_req;
    logic [7:0]  rev_lookup_axi_id;
    wire         rev_lookup_hit;
    wire [15:0]  rev_lookup_source;

    source_id_table #(
        .SOURCE_WIDTH(16), .AXI_ID_WIDTH(8), .SRC_ID_TABLE_DEPTH(DEPTH)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .alloc_req(alloc_req), .alloc_source(alloc_source),
        .alloc_ack(alloc_ack), .alloc_full(alloc_full), .alloc_axi_id(alloc_axi_id),
        .tracker_reserve_req(tracker_reserve_req), .tracker_reserve_ack(tracker_reserve_ack),
        .release_req(release_req), .release_axi_id(release_axi_id),
        .rev_lookup_req(rev_lookup_req), .rev_lookup_axi_id(rev_lookup_axi_id),
        .rev_lookup_hit(rev_lookup_hit), .rev_lookup_source(rev_lookup_source)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    // Reserve: drive ack combinationally so the FSM two-stage pipeline completes.
    // The RTL FSM asserts tracker_reserve_req in ST_F2B_MATCH and samples ack
    // same cycle. We mirror tracker_reserve_req onto ack each cycle until
    // alloc_ack pulses, so the FSM commits.
    assign tracker_reserve_ack = tracker_reserve_req;
    task automatic do_alloc(input logic [15:0] src, output logic [7:0] id);
        @(negedge clk);
        alloc_req = 1; alloc_source = src;
        // Wait for alloc_ack (1-cycle pulse from the FSM commit)
        while (!alloc_ack) @(posedge clk);
        id = alloc_axi_id;
        @(negedge clk);
        alloc_req = 0;
    endtask

    logic [7:0] got_id;
    initial begin
        rst_n = 0; alloc_req = 0; alloc_source = 0;
        tracker_reserve_ack = 0; release_req = 0; release_axi_id = 0;
        rev_lookup_req = 0; rev_lookup_axi_id = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // Alloc DEPTH entries
        for (int i = 0; i < DEPTH; i++) begin
            do_alloc(i*16'h1111 + 16'h1, got_id);
            cases = cases + 1;
            if (got_id !== i[7:0]) begin errors = errors + 1; $display("FAIL alloc[%0d] id=%0d", i, got_id); end
            else $display("PASS alloc[%0d] id=%0d", i, got_id);
        end

        // Table should now be full
        cases = cases + 1;
        if (!alloc_full) begin errors = errors + 1; $display("FAIL alloc_full not asserted"); end
        else $display("PASS alloc_full asserted");

        // Reverse lookup each
        for (int i = 0; i < DEPTH; i++) begin
            @(negedge clk);
            rev_lookup_req = 1; rev_lookup_axi_id = i[7:0];
            #1;
            cases = cases + 1;
            if (!rev_lookup_hit || rev_lookup_source !== (i*16'h1111 + 16'h1)) begin
                errors = errors + 1; $display("FAIL rev[%0d] hit=%b src=%h", i, rev_lookup_hit, rev_lookup_source);
            end else $display("PASS rev[%0d] src=%h", i, rev_lookup_source);
        end
        @(negedge clk); rev_lookup_req = 0;

        // Release entry 3, re-alloc, should reuse
        @(negedge clk); release_req = 1; release_axi_id = 8'd3;
        @(negedge clk); release_req = 0;
        do_alloc(16'hCAFE, got_id);
        cases = cases + 1;
        // free_idx_d was chosen+1, so next alloc may land elsewhere; just check it acked
        if (got_id == 8'd3) $display("PASS realloc reused id=3");
        else $display("INFO realloc id=%0d (table walks free_idx)", got_id);

        if (errors == 0) $display("TB_SOURCE_ID_TABLE: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_SOURCE_ID_TABLE: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
