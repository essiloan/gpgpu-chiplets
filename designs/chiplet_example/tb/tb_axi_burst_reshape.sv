// SPDX-License-Identifier: Apache-2.0
//
// FTP-027 / FTP-032 — axi_burst_reshape.
// Write: 8x128b (len=7,size=4) -> 1x1024b (len=0,size=7); strb 16b*8 -> 128b.
// Read: 1x1024b -> 8x128b, r_last on beat 7.

`timescale 1ns/1ps

module tb_axi_burst_reshape;
    logic clk, rst_n;

    // Bridge side
    logic        b_aw_valid; logic [47:0] b_aw_addr; logic [7:0] b_aw_id;
    logic [1:0]  b_aw_burst; wire  b_aw_ready;
    logic        b_w_valid;  logic [127:0] b_w_data; logic [15:0] b_w_strb;
    logic        b_w_last;   wire  b_w_ready;
    wire         b_b_valid;  wire [1:0] b_b_resp; wire [7:0] b_b_id;
    logic        b_b_ready;
    logic        b_ar_valid; logic [47:0] b_ar_addr; logic [7:0] b_ar_id;
    logic [1:0]  b_ar_burst; wire  b_ar_ready;
    wire         b_r_valid;  wire [127:0] b_r_data; wire [1:0] b_r_resp;
    wire         b_r_last;   wire [7:0] b_r_id; logic b_r_ready;

    // VIP side
    wire         v_aw_valid; wire [27:0] v_aw_addr; wire [7:0] v_aw_id;
    wire [7:0]   v_aw_len;   wire [2:0] v_aw_size; wire [1:0] v_aw_burst;
    logic        v_aw_ready;
    wire         v_w_valid;  wire [1023:0] v_w_data; wire [127:0] v_w_strb;
    wire         v_w_last;   logic v_w_ready;
    logic        v_b_valid;  logic [1:0] v_b_resp; logic [7:0] v_b_id;
    wire         v_b_ready;
    wire         v_ar_valid; wire [27:0] v_ar_addr; wire [7:0] v_ar_id;
    wire [7:0]   v_ar_len;   wire [2:0] v_ar_size; wire [1:0] v_ar_burst;
    logic        v_ar_ready;
    logic        v_r_valid;  logic [1023:0] v_r_data; logic [1:0] v_r_resp;
    logic        v_r_last;   logic [7:0] v_r_id; wire v_r_ready;

    logic [27:0] decoded_aw_addr_in, decoded_ar_addr_in;

    axi_burst_reshape dut (
        .clk(clk), .rst_n(rst_n),
        .b_aw_valid(b_aw_valid), .b_aw_addr(b_aw_addr), .b_aw_id(b_aw_id),
        .b_aw_burst(b_aw_burst), .b_aw_ready(b_aw_ready),
        .b_w_valid(b_w_valid), .b_w_data(b_w_data), .b_w_strb(b_w_strb),
        .b_w_last(b_w_last), .b_w_ready(b_w_ready),
        .b_b_valid(b_b_valid), .b_b_resp(b_b_resp), .b_b_id(b_b_id), .b_b_ready(b_b_ready),
        .b_ar_valid(b_ar_valid), .b_ar_addr(b_ar_addr), .b_ar_id(b_ar_id),
        .b_ar_burst(b_ar_burst), .b_ar_ready(b_ar_ready),
        .b_r_valid(b_r_valid), .b_r_data(b_r_data), .b_r_resp(b_r_resp),
        .b_r_last(b_r_last), .b_r_id(b_r_id), .b_r_ready(b_r_ready),
        .v_aw_valid(v_aw_valid), .v_aw_addr(v_aw_addr), .v_aw_id(v_aw_id),
        .v_aw_len(v_aw_len), .v_aw_size(v_aw_size), .v_aw_burst(v_aw_burst),
        .v_aw_ready(v_aw_ready),
        .v_w_valid(v_w_valid), .v_w_data(v_w_data), .v_w_strb(v_w_strb),
        .v_w_last(v_w_last), .v_w_ready(v_w_ready),
        .v_b_valid(v_b_valid), .v_b_resp(v_b_resp), .v_b_id(v_b_id), .v_b_ready(v_b_ready),
        .v_ar_valid(v_ar_valid), .v_ar_addr(v_ar_addr), .v_ar_id(v_ar_id),
        .v_ar_len(v_ar_len), .v_ar_size(v_ar_size), .v_ar_burst(v_ar_burst),
        .v_ar_ready(v_ar_ready),
        .v_r_valid(v_r_valid), .v_r_data(v_r_data), .v_r_resp(v_r_resp),
        .v_r_last(v_r_last), .v_r_id(v_r_id), .v_r_ready(v_r_ready),
        .decoded_aw_addr_in(decoded_aw_addr_in),
        .decoded_ar_addr_in(decoded_ar_addr_in)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    initial begin
        rst_n = 0;
        b_aw_valid=0; b_aw_addr=0; b_aw_id=0; b_aw_burst=0;
        b_w_valid=0; b_w_data=0; b_w_strb=0; b_w_last=0; b_b_ready=1;
        b_ar_valid=0; b_ar_addr=0; b_ar_id=0; b_ar_burst=0; b_r_ready=1;
        v_aw_ready=1; v_w_ready=1; v_b_valid=0; v_b_resp=0; v_b_id=0;
        v_ar_ready=1; v_r_valid=0; v_r_data=0; v_r_resp=0; v_r_last=0; v_r_id=0;
        decoded_aw_addr_in=0; decoded_ar_addr_in=0;
        repeat(3) @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // ---- WRITE: 8 beats, then check VIP sees 1x1024b ----
        decoded_aw_addr_in = 28'hABC_DEF0;
        b_aw_addr = 48'h0000_0000_DEAD;
        b_aw_id   = 8'h5A;
        b_aw_burst = 2'b01;
        b_aw_valid = 1;
        @(posedge clk);
        while (!b_aw_ready) @(posedge clk);
        @(posedge clk);
        b_aw_valid = 0;

        // Send 8 W beats
        b_w_valid = 1;
        for (int i = 0; i < 8; i++) begin
            b_w_data  = 128'hAAAA_0000_0000_0000_0000_0000_0000_0000 + i;
            b_w_strb  = 16'hFFFF;
            b_w_last  = (i == 7);
            @(posedge clk);
            while (!b_w_ready) @(posedge clk);
        end
        b_w_valid = 0;

        // Wait for VIP AW
        cases = cases + 1;
        begin : w_wait
            int g = 0;
            while (!(v_aw_valid && v_aw_ready) && g < 50) begin @(posedge clk); g++; end
            if (g >= 50) begin errors = errors + 1; $display("FAIL VIP AW never valid"); end
            else begin
                $display("PASS VIP AW valid addr=%h id=%h len=%0d size=%0d",
                         v_aw_addr, v_aw_id, v_aw_len, v_aw_size);
                cases = cases + 1;
                if (v_aw_len !== 8'd0 || v_aw_size !== 3'd7) begin
                    errors = errors + 1; $display("FAIL burst contract len=%0d size=%0d", v_aw_len, v_aw_size);
                end
                if (v_aw_addr !== 28'hABC_DEF0) begin errors = errors + 1; $display("FAIL VIP AW addr"); end
            end
        end

        // VIP W
        cases = cases + 1;
        begin : vw_wait
            int g = 0;
            while (!(v_w_valid && v_w_ready) && g < 50) begin @(posedge clk); g++; end
            if (g >= 50) begin errors = errors + 1; $display("FAIL VIP W never valid"); end
            else $display("PASS VIP W 1024b");
        end

        // VIP B -> bridge B
        v_b_valid = 1; v_b_id = 8'h5A; v_b_resp = 2'b00;
        @(posedge clk);
        v_b_valid = 0;
        @(posedge clk);
        cases = cases + 1;
        if (!b_b_valid) begin errors = errors + 1; $display("FAIL bridge B not valid"); end
        else $display("PASS bridge B");
        @(posedge clk);

        // ---- READ: bridge AR -> VIP AR -> VIP R -> bridge 8xR ----
        decoded_ar_addr_in = 28'h123_4567;
        b_ar_addr = 48'h0000_0000_BEEF;
        b_ar_id   = 8'h3C;
        b_ar_burst = 2'b01;
        b_ar_valid = 1;
        @(posedge clk);
        while (!b_ar_ready) @(posedge clk);
        @(posedge clk);
        b_ar_valid = 0;

        // VIP AR fires
        cases = cases + 1;
        begin : var_wait
            int g = 0;
            while (!(v_ar_valid && v_ar_ready) && g < 50) begin @(posedge clk); g++; end
            if (g >= 50) begin errors = errors + 1; $display("FAIL VIP AR never valid"); end
            else begin
                $display("PASS VIP AR addr=%h id=%h", v_ar_addr, v_ar_id);
                cases = cases + 1;
                if (v_ar_len !== 8'd0 || v_ar_size !== 3'd7) begin
                    errors = errors + 1; $display("FAIL read burst contract");
                end
            end
        end

        // VIP returns 1x1024b
        v_r_valid = 1;
        v_r_data  = {8{128'hBEEF_0000_0000_0000_0000_0000_0000_0001}};
        v_r_last  = 1;
        v_r_id    = 8'h3C;
        @(posedge clk);
        v_r_valid = 0;

        // Bridge should emit 8x128b
        begin
            int beats = 0;
            int g = 0;
            while (beats < 8 && g < 100) begin
                @(posedge clk);
                if (b_r_valid && b_r_ready) begin
                    beats++;
                    cases = cases + 1;
                    if (b_r_last !== (beats == 7)) begin
                        errors = errors + 1; $display("FAIL r_last at beat %0d", beats);
                    end
                end
                g++;
            end
            cases = cases + 1;
            if (beats != 8) begin errors = errors + 1; $display("FAIL bridge R beats=%0d", beats); end
            else $display("PASS bridge R 8 beats");
        end

        if (errors == 0) $display("TB_AXI_BURST_RESHAPE: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_AXI_BURST_RESHAPE: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
