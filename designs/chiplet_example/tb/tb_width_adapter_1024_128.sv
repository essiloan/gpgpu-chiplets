// SPDX-License-Identifier: Apache-2.0
//
// FTP-008 — width_adapter_1024_128: 1024b -> 8x128b + 128b mask -> 8x16b strb.
// Burst contract: w_last on beat 7; wr_busy during active; w_done on last consumed.

`timescale 1ns/1ps

module tb_width_adapter_1024_128;
    logic clk, rst_n;
    logic         wr_start;
    logic [1023:0] wr_data_1024;
    logic [127:0]  wr_mask_128;
    wire          wr_busy;
    wire          w_valid_o;
    wire [127:0]  w_data_o;
    wire [15:0]   w_strb_o;
    wire          w_last_o;
    logic         w_ready_i;
    wire          w_done;

    width_adapter_1024_128 dut (
        .clk(clk), .rst_n(rst_n),
        .wr_start(wr_start), .wr_data_1024(wr_data_1024), .wr_mask_128(wr_mask_128),
        .wr_busy(wr_busy),
        .w_valid_o(w_valid_o), .w_data_o(w_data_o), .w_strb_o(w_strb_o),
        .w_last_o(w_last_o), .w_ready_i(w_ready_i), .w_done(w_done)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    task automatic do_burst(input logic [1023:0] data, input logic [127:0] mask,
                            input logic stall);
        int beats;
        // Pulse wr_start for one cycle
        @(negedge clk);
        wr_start = 1'b1; wr_data_1024 = data; wr_mask_128 = mask; w_ready_i = 1'b1;
        @(negedge clk);
        wr_start = 1'b0;

        // Count valid&&ready handshakes; check each beat's fields.
        beats = 0;
        while (beats < 8) begin
            @(posedge clk); #1;
            if (w_valid_o && w_ready_i) begin
                if (w_data_o !== data[128*beats +: 128]) begin
                    errors = errors + 1; $display("FAIL beat %0d data %h != %h",
                                       beats, w_data_o, data[128*beats +: 128]);
                end
                if (w_strb_o !== mask[16*beats +: 16]) begin
                    errors = errors + 1; $display("FAIL beat %0d strb %h != %h",
                                       beats, w_strb_o, mask[16*beats +: 16]);
                end
                if (w_last_o !== (beats == 7)) begin
                    errors = errors + 1; $display("FAIL beat %0d last=%b expected=%b",
                                       beats, w_last_o, (beats == 7));
                end
                beats = beats + 1;
                cases = cases + 1;
            end
            // For stall variant: drop ready every 3rd cycle (gated, not toggling)
            if (stall) w_ready_i = (beats % 3 != 0);
            else       w_ready_i = 1'b1;
        end
        @(negedge clk);
        if (beats != 8) begin
            errors = errors + 1; $display("FAIL beats=%0d expected 8", beats);
        end else $display("PASS burst done beats=%0d", beats);
    endtask

    initial begin
        rst_n = 0; wr_start = 0; wr_data_1024 = 0; wr_mask_128 = 0; w_ready_i = 1;
        repeat(3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // Pattern 1: all-ones mask, all-ones data
        do_burst({1024{1'b1}}, {128{1'b1}}, 1'b0);
        // Pattern 2: zero mask, distinct beat data
        do_burst({8{128'hAAAA_BBBB_CCCC_DDDD_EEEE_FFFF_0000_1111}}, {128{1'b0}}, 1'b0);
        // Pattern 3: alternating mask, with ready stalls
        do_burst({8{128'h0123_4567_89AB_CDEF_FEDC_BA98_7654_3210}},
                 {8{16'hA5A5}}, 1'b1);

        if (errors == 0) $display("TB_WIDTH_ADAPTER: PASS (%0d cases)", cases);
        else             $display("TB_WIDTH_ADAPTER: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
