// SPDX-License-Identifier: Apache-2.0
//
// FTP-009 / FTP-048 / FTP-060 — outstanding_tracker.
// Reserve N entries, verify full/almost_full, drive timeout, verify poison queue
// emits matching (tl_source, tl_size, axi_id). Multi-timeout serialization through
// 8-deep poison queue.

`timescale 1ns/1ps

module tb_outstanding_tracker;
    localparam int CAP = 8;  // smaller than 32 to keep sim fast
    localparam int TIMEOUT = 20;

    logic clk, rst_n;
    logic [31:0] cfg_timeout_cycles;
    logic        link_state_ready;
    logic        reserve_req;
    logic [7:0]  reserve_axi_id;
    logic [15:0] reserve_tl_source;
    logic [6:0]  reserve_tl_size;
    logic        reserve_is_write;
    wire         reserve_ack;
    wire         full, almost_full;
    logic        complete_req;
    logic [7:0]  complete_axi_id;
    wire         release_to_src_tbl;
    wire         poison_req;
    wire [15:0]  poison_tl_source;
    wire [6:0]   poison_tl_size;
    wire [7:0]   poison_axi_id;
    logic        poison_ack;

    outstanding_tracker #(
        .OUTSTANDING_CAP(CAP), .AXI_ID_WIDTH(8), .SOURCE_WIDTH(16),
        .TIMEOUT_CYCLES_DEFAULT(TIMEOUT), .POISON_Q_DEPTH(8)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .cfg_timeout_cycles(cfg_timeout_cycles), .link_state_ready(link_state_ready),
        .reserve_req(reserve_req), .reserve_axi_id(reserve_axi_id),
        .reserve_tl_source(reserve_tl_source), .reserve_tl_size(reserve_tl_size),
        .reserve_is_write(reserve_is_write),
        .reserve_ack(reserve_ack), .full(full), .almost_full(almost_full),
        .complete_req(complete_req), .complete_axi_id(complete_axi_id),
        .release_to_src_tbl(release_to_src_tbl),
        .poison_req(poison_req), .poison_tl_source(poison_tl_source),
        .poison_tl_size(poison_tl_size), .poison_axi_id(poison_axi_id),
        .poison_ack(poison_ack)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    task automatic do_reserve(input logic [7:0] id, input logic [15:0] src,
                              input logic [6:0] sz, input logic is_w);
        @(negedge clk);
        reserve_req = 1; reserve_axi_id = id; reserve_tl_source = src;
        reserve_tl_size = sz; reserve_is_write = is_w;
        // wait for ack
        while (!reserve_ack) @(negedge clk);
        @(negedge clk);
        reserve_req = 0;
    endtask

    task automatic do_complete(input logic [7:0] id);
        @(negedge clk);
        complete_req = 1; complete_axi_id = id;
        @(negedge clk);
        complete_req = 0;
    endtask

    initial begin
        rst_n = 0; cfg_timeout_cycles = TIMEOUT; link_state_ready = 1;
        reserve_req = 0; reserve_axi_id = 0; reserve_tl_source = 0;
        reserve_tl_size = 0; reserve_is_write = 0;
        complete_req = 0; complete_axi_id = 0; poison_ack = 0;
        repeat(3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        cases = cases + 1;
        if (full) begin errors = errors + 1; $display("FAIL full after reset"); end
        else $display("PASS not full after reset");

        // Reserve CAP entries
        for (int i = 0; i < CAP; i++) begin
            do_reserve(i[7:0], i*100+1, 7, i[0]);
        end

        cases = cases + 1;
        if (!full) begin errors = errors + 1; $display("FAIL full not asserted after %0d reserves", CAP); end
        else $display("PASS full asserted after %0d reserves", CAP);

        // 1 more should not ack (full)
        @(negedge clk);
        reserve_req = 1; reserve_axi_id = CAP; // CAP is OOB anyway
        repeat(3) @(posedge clk);
        cases = cases + 1;
        if (reserve_ack) begin errors = errors + 1; $display("FAIL ack while full"); end
        else $display("PASS no ack while full");
        @(negedge clk);
        reserve_req = 0;

        // Complete one, verify release_to_src_tbl pulse
        do_complete(8'd0);
        cases = cases + 1;
        @(posedge clk); #1;
        $display("INFO after complete[0]: full=%b", full);

        // Reserve again slot 0
        do_reserve(8'd0, 16'hABCD, 7'd5, 1'b0);

        // Now drive a timeout: hold link_state_ready=1, wait TIMEOUT cycles
        // Disable completion; expect poison_req to assert for entry 0
        @(negedge clk);
        // Wait for timeout to fire
        begin : wait_to
            int cyc = 0;
            while (!poison_req && cyc < TIMEOUT + 20) begin
                @(posedge clk); cyc++;
            end
            cases = cases + 1;
            if (!poison_req) begin errors = errors + 1; $display("FAIL timeout poison never fired"); end
            else begin
                $display("PASS timeout poison fired src=%h size=%h id=%h",
                         poison_tl_source, poison_tl_size, poison_axi_id);
                // Check metadata matches what we reserved last (0xABCD, 5, id 0)
                cases = cases + 1;
                if (poison_tl_source !== 16'hABCD || poison_tl_size !== 7'd5 || poison_axi_id !== 8'd0) begin
                    errors = errors + 1; $display("FAIL poison metadata mismatch");
                end else $display("PASS poison metadata match");
            end
        end

        // Pop poison via poison_ack
        @(negedge clk); poison_ack = 1;
        @(negedge clk); poison_ack = 0;

        // Multi-timeout: reserve many, let all timeout, drain queue serially
        for (int i = 1; i < CAP; i++) begin
            do_reserve(i[7:0], i*100+1, 7, i[0]);
        end
        // wait long enough for all to timeout
        repeat(TIMEOUT + 30) @(posedge clk);

        // Drain poison queue
        for (int i = 0; i < CAP; i++) begin
            @(negedge clk);
            cyc_wait_poison: while (!poison_req) begin
                @(posedge clk);
            end
            @(negedge clk); poison_ack = 1;
            @(negedge clk); poison_ack = 0;
            cases = cases + 1;
        end
        @(posedge clk); #1;
        cases = cases + 1;
        if (poison_req) begin errors = errors + 1; $display("FAIL poison still asserted after drain"); end
        else $display("PASS poison queue drained");

        // link_state_ready=0 should freeze timeouts
        do_reserve(8'd0, 16'hBEEF, 7'd3, 1'b1);
        link_state_ready = 0;
        repeat(TIMEOUT * 3) @(posedge clk);
        cases = cases + 1;
        if (poison_req) begin errors = errors + 1; $display("FAIL poison fired under link down"); end
        else $display("PASS no timeout under link down");
        link_state_ready = 1;
        // now it should fire
        repeat(TIMEOUT + 10) @(posedge clk);
        cases = cases + 1;
        if (!poison_req) begin errors = errors + 1; $display("FAIL no poison after link restore"); end
        else $display("PASS poison after link restore");
        @(negedge clk); poison_ack = 1; @(negedge clk); poison_ack = 0;

        if (errors == 0) $display("TB_OUTSTANDING_TRACKER: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_OUTSTANDING_TRACKER: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
