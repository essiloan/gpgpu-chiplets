// SPDX-License-Identifier: Apache-2.0
//
// FTP-017/018/040/041 — hipi_protocol_layer bidirectional tunnel.
// Two instances cross-coupled at PAIF (compute.paif_tx -> memory.paif_rx and v.v.).
// Compute role drives s_axi_aw/w/ar; memory role drives m_axi_* from received flits.
// A dummy AXI slave on the memory side returns B/R immediately.

`timescale 1ns/1ps

module tb_hipi_protocol_loopback;
    localparam int W = 768, AW = 48, DW = 128, IW = 8;
    logic clk, rst_n;

    // Compute protocol layer ports (s_axi side driven by TB; m_axi tied; paif cross-coupled)
    logic        c_aw_v; logic [AW-1:0] c_aw_addr; logic [IW-1:0] c_aw_id;
    logic [7:0]  c_aw_len; logic [2:0] c_aw_size; logic [1:0] c_aw_burst;
    wire         c_aw_r;
    logic        c_w_v; logic [DW-1:0] c_w_data; logic [DW/8-1:0] c_w_strb; logic c_w_last;
    wire         c_w_r;
    wire         c_b_v; wire [1:0] c_b_resp; wire [IW-1:0] c_b_id; logic c_b_r;
    logic        c_ar_v; logic [AW-1:0] c_ar_addr; logic [IW-1:0] c_ar_id;
    logic [7:0]  c_ar_len; logic [2:0] c_ar_size; logic [1:0] c_ar_burst;
    wire         c_ar_r;
    wire         c_r_v; wire [DW-1:0] c_r_data; wire [1:0] c_r_resp;
    wire         c_r_last; wire [IW-1:0] c_r_id; logic c_r_r;

    // Compute m_axi tied off
    wire c_m_aw_v; wire [AW-1:0] c_m_aw_addr; wire [IW-1:0] c_m_aw_id;
    wire [7:0] c_m_aw_len; wire [2:0] c_m_aw_size; wire [1:0] c_m_aw_burst;
    logic c_m_aw_r = 1;
    wire c_m_w_v; wire [DW-1:0] c_m_w_data; wire [DW/8-1:0] c_m_w_strb; wire c_m_w_last;
    logic c_m_w_r = 1;
    logic c_m_b_v = 0; logic [1:0] c_m_b_resp = 0; logic [IW-1:0] c_m_b_id = 0; wire c_m_b_r;
    wire c_m_ar_v; wire [AW-1:0] c_m_ar_addr; wire [IW-1:0] c_m_ar_id;
    wire [7:0] c_m_ar_len; wire [2:0] c_m_ar_size; wire [1:0] c_m_ar_burst;
    logic c_m_ar_r = 1;
    logic c_m_r_v = 0; logic [DW-1:0] c_m_r_data = 0; logic [1:0] c_m_r_resp = 0;
    logic c_m_r_last = 0; logic [IW-1:0] c_m_r_id = 0; wire c_m_r_r;

    // c_paif_tx_* : compute PL TX outputs (drive memory PL RX inputs)
    wire         c_paif_tx_v; wire [W-1:0] c_paif_tx_d;
    // c_paif_rx_* : compute PL RX inputs (driven by memory PL TX outputs)
    wire         c_paif_rx_v; wire [W-1:0] c_paif_rx_d;
    // Ready cross-coupling: each PL's paif_tx_ready (input) is driven by the
    // OTHER PL's paif_rx_ready (output). Names: <src>_to_<dst>_ready.
    wire         c_rx_to_m_tx_r;  // compute.paif_rx_ready -> memory.paif_tx_ready
    wire         m_rx_to_c_tx_r;  // memory.paif_rx_ready  -> compute.paif_tx_ready

    // Memory protocol layer
    logic        m_aw_v; logic [AW-1:0] m_aw_addr; logic [IW-1:0] m_aw_id;
    logic [7:0]  m_aw_len; logic [2:0] m_aw_size; logic [1:0] m_aw_burst;
    wire         m_aw_r;
    logic        m_w_v; logic [DW-1:0] m_w_data; logic [DW/8-1:0] m_w_strb; logic m_w_last;
    wire         m_w_r;
    wire         m_b_v; wire [1:0] m_b_resp; wire [IW-1:0] m_b_id; logic m_b_r;
    logic        m_ar_v; logic [AW-1:0] m_ar_addr; logic [IW-1:0] m_ar_id;
    logic [7:0]  m_ar_len; logic [2:0] m_ar_size; logic [1:0] m_ar_burst;
    wire         m_ar_r;
    wire         m_r_v; wire [DW-1:0] m_r_data; wire [1:0] m_r_resp;
    wire         m_r_last; wire [IW-1:0] m_r_id; logic m_r_r;

    wire m_m_aw_v; wire [AW-1:0] m_m_aw_addr; wire [IW-1:0] m_m_aw_id;
    wire [7:0] m_m_aw_len; wire [2:0] m_m_aw_size; wire [1:0] m_m_aw_burst;
    logic m_m_aw_r = 1;
    wire m_m_w_v; wire [DW-1:0] m_m_w_data; wire [DW/8-1:0] m_m_w_strb; wire m_m_w_last;
    logic m_m_w_r = 1;
    logic m_m_b_v = 0; logic [1:0] m_m_b_resp = 0; logic [IW-1:0] m_m_b_id = 0; wire m_m_b_r;
    wire m_m_ar_v; wire [AW-1:0] m_m_ar_addr; wire [IW-1:0] m_m_ar_id;
    wire [7:0] m_m_ar_len; wire [2:0] m_m_ar_size; wire [1:0] m_m_ar_burst;
    logic m_m_ar_r = 1;
    logic m_m_r_v = 0; logic [DW-1:0] m_m_r_data = 0; logic [1:0] m_m_r_resp = 0;
    logic m_m_r_last = 0; logic [IW-1:0] m_m_r_id = 0; wire m_m_r_r;

    wire         m_paif_tx_v; wire [W-1:0] m_paif_tx_d;

    hipi_protocol_layer #(.PAIF_WIDTH(W), .AXI_ADDR_WIDTH(AW),
                          .AXI_DATA_WIDTH(DW), .AXI_ID_WIDTH(IW)
    ) c_pl (
        .hipi_logic_clk(clk), .rst_n(rst_n),
        .s_axi_aw_valid(c_aw_v), .s_axi_aw_addr(c_aw_addr), .s_axi_aw_id(c_aw_id),
        .s_axi_aw_len(c_aw_len), .s_axi_aw_size(c_aw_size), .s_axi_aw_burst(c_aw_burst),
        .s_axi_aw_ready(c_aw_r),
        .s_axi_w_valid(c_w_v), .s_axi_w_data(c_w_data), .s_axi_w_strb(c_w_strb),
        .s_axi_w_last(c_w_last), .s_axi_w_ready(c_w_r),
        .s_axi_b_valid(c_b_v), .s_axi_b_resp(c_b_resp), .s_axi_b_id(c_b_id), .s_axi_b_ready(c_b_r),
        .s_axi_ar_valid(c_ar_v), .s_axi_ar_addr(c_ar_addr), .s_axi_ar_id(c_ar_id),
        .s_axi_ar_len(c_ar_len), .s_axi_ar_size(c_ar_size), .s_axi_ar_burst(c_ar_burst),
        .s_axi_ar_ready(c_ar_r),
        .s_axi_r_valid(c_r_v), .s_axi_r_data(c_r_data), .s_axi_r_resp(c_r_resp),
        .s_axi_r_last(c_r_last), .s_axi_r_id(c_r_id), .s_axi_r_ready(c_r_r),
        .m_axi_aw_valid(c_m_aw_v), .m_axi_aw_addr(c_m_aw_addr), .m_axi_aw_id(c_m_aw_id),
        .m_axi_aw_len(c_m_aw_len), .m_axi_aw_size(c_m_aw_size), .m_axi_aw_burst(c_m_aw_burst),
        .m_axi_aw_ready(c_m_aw_r),
        .m_axi_w_valid(c_m_w_v), .m_axi_w_data(c_m_w_data), .m_axi_w_strb(c_m_w_strb),
        .m_axi_w_last(c_m_w_last), .m_axi_w_ready(c_m_w_r),
        .m_axi_b_valid(c_m_b_v), .m_axi_b_resp(c_m_b_resp), .m_axi_b_id(c_m_b_id), .m_axi_b_ready(c_m_b_r),
        .m_axi_ar_valid(c_m_ar_v), .m_axi_ar_addr(c_m_ar_addr), .m_axi_ar_id(c_m_ar_id),
        .m_axi_ar_len(c_m_ar_len), .m_axi_ar_size(c_m_ar_size), .m_axi_ar_burst(c_m_ar_burst),
        .m_axi_ar_ready(c_m_ar_r),
        .m_axi_r_valid(c_m_r_v), .m_axi_r_data(c_m_r_data), .m_axi_r_resp(c_m_r_resp),
        .m_axi_r_last(c_m_r_last), .m_axi_r_id(c_m_r_id), .m_axi_r_ready(c_m_r_r),
        .paif_tx_valid(c_paif_tx_v), .paif_tx_data(c_paif_tx_d), .paif_tx_ready(m_rx_to_c_tx_r),
        .paif_rx_valid(m_paif_tx_v), .paif_rx_data(m_paif_tx_d), .paif_rx_ready(c_rx_to_m_tx_r)
    );

    hipi_protocol_layer #(.PAIF_WIDTH(W), .AXI_ADDR_WIDTH(AW),
                          .AXI_DATA_WIDTH(DW), .AXI_ID_WIDTH(IW)
    ) m_pl (
        .hipi_logic_clk(clk), .rst_n(rst_n),
        .s_axi_aw_valid(m_aw_v), .s_axi_aw_addr(m_aw_addr), .s_axi_aw_id(m_aw_id),
        .s_axi_aw_len(m_aw_len), .s_axi_aw_size(m_aw_size), .s_axi_aw_burst(m_aw_burst),
        .s_axi_aw_ready(m_aw_r),
        .s_axi_w_valid(m_w_v), .s_axi_w_data(m_w_data), .s_axi_w_strb(m_w_strb),
        .s_axi_w_last(m_w_last), .s_axi_w_ready(m_w_r),
        .s_axi_b_valid(m_b_v), .s_axi_b_resp(m_b_resp), .s_axi_b_id(m_b_id), .s_axi_b_ready(m_b_r),
        .s_axi_ar_valid(m_ar_v), .s_axi_ar_addr(m_ar_addr), .s_axi_ar_id(m_ar_id),
        .s_axi_ar_len(m_ar_len), .s_axi_ar_size(m_ar_size), .s_axi_ar_burst(m_ar_burst),
        .s_axi_ar_ready(m_ar_r),
        .s_axi_r_valid(m_r_v), .s_axi_r_data(m_r_data), .s_axi_r_resp(m_r_resp),
        .s_axi_r_last(m_r_last), .s_axi_r_id(m_r_id), .s_axi_r_ready(m_r_r),
        .m_axi_aw_valid(m_m_aw_v), .m_axi_aw_addr(m_m_aw_addr), .m_axi_aw_id(m_m_aw_id),
        .m_axi_aw_len(m_m_aw_len), .m_axi_aw_size(m_m_aw_size), .m_axi_aw_burst(m_m_aw_burst),
        .m_axi_aw_ready(m_m_aw_r),
        .m_axi_w_valid(m_m_w_v), .m_axi_w_data(m_m_w_data), .m_axi_w_strb(m_m_w_strb),
        .m_axi_w_last(m_m_w_last), .m_axi_w_ready(m_m_w_r),
        .m_axi_b_valid(m_m_b_v), .m_axi_b_resp(m_m_b_resp), .m_axi_b_id(m_m_b_id), .m_axi_b_ready(m_m_b_r),
        .m_axi_ar_valid(m_m_ar_v), .m_axi_ar_addr(m_m_ar_addr), .m_axi_ar_id(m_m_ar_id),
        .m_axi_ar_len(m_m_ar_len), .m_axi_ar_size(m_m_ar_size), .m_axi_ar_burst(m_m_ar_burst),
        .m_axi_ar_ready(m_m_ar_r),
        .m_axi_r_valid(m_m_r_v), .m_axi_r_data(m_m_r_data), .m_axi_r_resp(m_m_r_resp),
        .m_axi_r_last(m_m_r_last), .m_axi_r_id(m_m_r_id), .m_axi_r_ready(m_m_r_r),
        .paif_tx_valid(m_paif_tx_v), .paif_tx_data(m_paif_tx_d), .paif_tx_ready(c_rx_to_m_tx_r),
        .paif_rx_valid(c_paif_tx_v), .paif_rx_data(c_paif_tx_d), .paif_rx_ready(m_rx_to_c_tx_r)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    int errors = 0, cases = 0;

    initial begin
        rst_n = 0;
        c_aw_v=0; c_aw_addr=0; c_aw_id=0; c_aw_len=0; c_aw_size=0; c_aw_burst=0;
        c_w_v=0; c_w_data=0; c_w_strb=0; c_w_last=0; c_b_r=1;
        c_ar_v=0; c_ar_addr=0; c_ar_id=0; c_ar_len=0; c_ar_size=0; c_ar_burst=0; c_r_r=1;
        m_aw_v=0; m_aw_addr=0; m_aw_id=0; m_aw_len=0; m_aw_size=0; m_aw_burst=0;
        m_w_v=0; m_w_data=0; m_w_strb=0; m_w_last=0; m_b_r=1;
        m_ar_v=0; m_ar_addr=0; m_ar_id=0; m_ar_len=0; m_ar_size=0; m_ar_burst=0; m_r_r=1;
        repeat(3) @(posedge clk);
        rst_n = 1;

        // ---- Compute-side AW -> tunnel -> memory m_axi_aw ----
        @(negedge clk);
        c_aw_v = 1; c_aw_addr = 48'hCAFE_BABE_DEAD; c_aw_id = 8'h42;
        c_aw_len = 8'd7; c_aw_size = 3'd4; c_aw_burst = 2'b01;
        // Memory side: dummy AXI slave ready
        m_m_aw_r = 1; m_m_w_r = 1;
        // wait until c_aw accepted and forwarded
        begin : aw_fwd
            int g = 0;
            while (!(c_aw_v && c_aw_r) && g < 30) begin @(posedge clk); g++; end
            @(posedge clk);
            c_aw_v = 0;
            // wait for m_m_aw_v
            g = 0;
            while (!m_m_aw_v && g < 60) begin @(posedge clk); g++; end
            cases = cases + 1;
            if (!m_m_aw_v) begin errors = errors + 1; $display("FAIL AW not forwarded"); end
            else begin
                $display("PASS AW forwarded addr=%h id=%h", m_m_aw_addr, m_m_aw_id);
                cases = cases + 1;
                if (m_m_aw_addr !== 48'hCAFE_BABE_DEAD || m_m_aw_id !== 8'h42) begin
                    errors = errors + 1; $display("FAIL AW fields");
                end
            end
        end

        // ---- Compute-side W -> tunnel -> memory m_axi_w ----
        @(negedge clk);
        c_w_v = 1; c_w_data = 128'hAA55AA55; c_w_strb = 16'hFFFF; c_w_last = 1;
        begin : w_fwd
            int g = 0;
            while (!m_m_w_v && g < 60) begin @(posedge clk); g++; end
            cases = cases + 1;
            if (!m_m_w_v) begin errors = errors + 1; $display("FAIL W not forwarded"); end
            else $display("PASS W forwarded data=%h", m_m_w_data);
        end
        @(negedge clk); c_w_v = 0;

        // ---- Memory-side B -> reverse tunnel -> compute s_axi_b ----
        @(negedge clk);
        m_m_b_v = 1; m_m_b_id = 8'h42; m_m_b_resp = 2'b00;
        begin : b_rev
            int g = 0;
            while (!c_b_v && g < 60) begin @(posedge clk); g++; end
            cases = cases + 1;
            if (!c_b_v) begin errors = errors + 1; $display("FAIL B not reversed"); end
            else $display("PASS B reversed id=%h", c_b_id);
        end
        @(negedge clk); m_m_b_v = 0;

        // ---- Compute-side AR -> tunnel -> memory m_axi_ar ----
        @(negedge clk);
        c_ar_v = 1; c_ar_addr = 48'h0001_0203_0405; c_ar_id = 8'h7E;
        c_ar_len = 8'd7; c_ar_size = 3'd4; c_ar_burst = 2'b01;
        begin : ar_fwd
            int g = 0;
            while (!m_m_ar_v && g < 60) begin @(posedge clk); g++; end
            cases = cases + 1;
            if (!m_m_ar_v) begin errors = errors + 1; $display("FAIL AR not forwarded"); end
            else $display("PASS AR forwarded");
        end
        @(negedge clk); c_ar_v = 0;

        // ---- Memory-side R -> reverse tunnel -> compute s_axi_r ----
        @(negedge clk);
        m_m_r_v = 1; m_m_r_id = 8'h7E; m_m_r_data = 128'hD00D_F00D;
        m_m_r_resp = 2'b00; m_m_r_last = 1;
        begin : r_rev
            int g = 0;
            while (!c_r_v && g < 60) begin @(posedge clk); g++; end
            cases = cases + 1;
            if (!c_r_v) begin errors = errors + 1; $display("FAIL R not reversed"); end
            else $display("PASS R reversed data=%h", c_r_data);
        end
        @(negedge clk); m_m_r_v = 0;

        if (errors == 0) $display("TB_HIPI_PROTOCOL_LOOPBACK: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_HIPI_PROTOCOL_LOOPBACK: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
