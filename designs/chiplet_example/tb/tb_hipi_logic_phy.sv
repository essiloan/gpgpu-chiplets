// SPDX-License-Identifier: Apache-2.0
//
// FTP (logic_phy pipeline) — hipi_logic_phy PAIF pipeline depth + ready passthrough.

`timescale 1ns/1ps

module tb_hipi_logic_phy;
    localparam int W = 768, P = 4;
    logic hipi_logic_clk, hipi_sb_clk, rst_n, hipi_sb_rst_n;
    logic paif_tx_valid; logic [W-1:0] paif_tx_data;
    wire  paif_tx_ready, paif_rx_valid;
    wire [W-1:0] paif_rx_data;
    logic paif_rx_ready;
    wire cpif_tx_valid; wire [W-1:0] cpif_tx_data;
    logic cpif_tx_ready;
    logic cpif_rx_valid; logic [W-1:0] cpif_rx_data;
    wire  cpif_rx_ready;
    logic deskew_done, lane_repair_done;
    wire  logic_phy_ready;

    hipi_logic_phy #(.PAIF_WIDTH(W), .PAIF_PIPE_STAGES(P)) dut (
        .hipi_logic_clk(hipi_logic_clk), .hipi_sb_clk(hipi_sb_clk),
        .rst_n(rst_n), .hipi_sb_rst_n(hipi_sb_rst_n),
        .paif_tx_valid(paif_tx_valid), .paif_tx_data(paif_tx_data),
        .paif_tx_ready(paif_tx_ready),
        .paif_rx_valid(paif_rx_valid), .paif_rx_data(paif_rx_data),
        .paif_rx_ready(paif_rx_ready),
        .cpif_tx_valid(cpif_tx_valid), .cpif_tx_data(cpif_tx_data),
        .cpif_tx_ready(cpif_tx_ready),
        .cpif_rx_valid(cpif_rx_valid), .cpif_rx_data(cpif_rx_data),
        .cpif_rx_ready(cpif_rx_ready),
        .deskew_done(deskew_done), .lane_repair_done(lane_repair_done),
        .logic_phy_ready(logic_phy_ready)
    );

    initial hipi_logic_clk = 0;
    initial hipi_sb_clk = 0;
    always #5 hipi_logic_clk = ~hipi_logic_clk;
    always #25 hipi_sb_clk = ~hipi_sb_clk;

    int errors = 0, cases = 0;

    initial begin
        rst_n = 0; hipi_sb_rst_n = 0;
        paif_tx_valid = 0; paif_tx_data = 0; paif_rx_ready = 1;
        cpif_tx_ready = 1; cpif_rx_valid = 0; cpif_rx_data = 0;
        deskew_done = 0; lane_repair_done = 0;
        repeat(3) @(posedge hipi_logic_clk);
        rst_n = 1; hipi_sb_rst_n = 1;

        // logic_phy_ready
        cases = cases + 1;
        if (logic_phy_ready) begin errors = errors + 1; $display("FAIL ready before sideband"); end
        else $display("PASS not ready before sideband");
        deskew_done = 1; lane_repair_done = 1;
        @(posedge hipi_logic_clk); #1;
        cases = cases + 1;
        if (!logic_phy_ready) begin errors = errors + 1; $display("FAIL ready after sideband"); end
        else $display("PASS ready after sideband");

        // Pipeline depth: send 1 flit, see it appear at cpif_tx after P cycles
        @(negedge hipi_logic_clk);
        paif_tx_valid = 1; paif_tx_data = {96{8'hAB}};
        repeat(P) @(posedge hipi_logic_clk);
        @(negedge hipi_logic_clk);
        paif_tx_valid = 0;
        cases = cases + 1;
        if (!cpif_tx_valid || cpif_tx_data !== {96{8'hAB}}) begin
            errors = errors + 1; $display("FAIL pipeline out valid=%b data!=AB", cpif_tx_valid);
        end else $display("PASS pipeline depth P=%0d", P);

        // RX passthrough
        cpif_rx_valid = 1; cpif_rx_data = {96{8'hCD}};
        @(posedge hipi_logic_clk); #1;
        cases = cases + 1;
        if (!paif_rx_valid || paif_rx_data !== {96{8'hCD}}) begin
            errors = errors + 1; $display("FAIL rx passthrough");
        end else $display("PASS rx passthrough");
        cpif_rx_valid = 0;

        if (errors == 0) $display("TB_HIPI_LOGIC_PHY: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_HIPI_LOGIC_PHY: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
