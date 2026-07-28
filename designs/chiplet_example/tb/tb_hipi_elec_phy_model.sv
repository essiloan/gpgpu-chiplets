// SPDX-License-Identifier: Apache-2.0
//
// FTP-024/025/026/061 — hipi_elec_phy_model training FSM + cross-coupled framer.
// Two instances cross-coupled (compute.tx -> memory.rx and vice versa).
// Verify training_done pulse, then loopback a PAIF flit compute->memory->compute.

`timescale 1ns/1ps

module tb_hipi_elec_phy_model;
    localparam int N = 72, W = 768;
    logic hipi_logic_clk, hipi_sb_clk, rst_n, hipi_sb_rst_n;

    // Compute endpoint
    logic        c_cpif_tx_valid; logic [W-1:0] c_cpif_tx_data;
    wire         c_cpif_tx_ready, c_cpif_rx_valid;
    wire  [W-1:0] c_cpif_rx_data;
    logic        c_cpif_rx_ready;
    logic        c_training_start;
    wire         c_training_done, c_deskew_done, c_lane_repair_done;
    wire  [N-1:0] c_lanes_pass;
    wire  [N-1:0] c_tx_p, c_tx_n, c_rx_p, c_rx_n;
    logic         c_sb_rp_in; wire c_sb_rp_out;
    logic         c_sb_cfg_req; wire c_sb_cfg_ack;

    // Memory endpoint
    logic        m_cpif_tx_valid; logic [W-1:0] m_cpif_tx_data;
    wire         m_cpif_tx_ready, m_cpif_rx_valid;
    wire  [W-1:0] m_cpif_rx_data;
    logic        m_cpif_rx_ready;
    logic        m_training_start;
    wire         m_training_done, m_deskew_done, m_lane_repair_done;
    wire  [N-1:0] m_lanes_pass;
    wire  [N-1:0] m_tx_p, m_tx_n, m_rx_p, m_rx_n;
    logic         m_sb_rp_in; wire m_sb_rp_out;
    logic         m_sb_cfg_req; wire m_sb_cfg_ack;

    hipi_elec_phy_model #(.NUM_LANES(N), .PAIF_WIDTH(W)) c_ep (
        .hipi_logic_clk(hipi_logic_clk), .hipi_sb_clk(hipi_sb_clk),
        .rst_n(rst_n), .hipi_sb_rst_n(hipi_sb_rst_n),
        .cpif_tx_valid(c_cpif_tx_valid), .cpif_tx_data(c_cpif_tx_data),
        .cpif_tx_ready(c_cpif_tx_ready),
        .cpif_rx_valid(c_cpif_rx_valid), .cpif_rx_data(c_cpif_rx_data),
        .cpif_rx_ready(c_cpif_rx_ready),
        .training_start(c_training_start), .training_done(c_training_done),
        .lanes_pass(c_lanes_pass), .deskew_done(c_deskew_done),
        .lane_repair_done(c_lane_repair_done),
        .hipi_tx_p(c_tx_p), .hipi_tx_n(c_tx_n),
        .hipi_rx_p(m_tx_p), .hipi_rx_n(m_tx_n),
        .sideband_remote_presence_in(c_sb_rp_in),
        .sideband_remote_presence_out(c_sb_rp_out),
        .sideband_cfg_req(c_sb_cfg_req), .sideband_cfg_ack(c_sb_cfg_ack)
    );

    hipi_elec_phy_model #(.NUM_LANES(N), .PAIF_WIDTH(W)) m_ep (
        .hipi_logic_clk(hipi_logic_clk), .hipi_sb_clk(hipi_sb_clk),
        .rst_n(rst_n), .hipi_sb_rst_n(hipi_sb_rst_n),
        .cpif_tx_valid(m_cpif_tx_valid), .cpif_tx_data(m_cpif_tx_data),
        .cpif_tx_ready(m_cpif_tx_ready),
        .cpif_rx_valid(m_cpif_rx_valid), .cpif_rx_data(m_cpif_rx_data),
        .cpif_rx_ready(m_cpif_rx_ready),
        .training_start(m_training_start), .training_done(m_training_done),
        .lanes_pass(m_lanes_pass), .deskew_done(m_deskew_done),
        .lane_repair_done(m_lane_repair_done),
        .hipi_tx_p(m_tx_p), .hipi_tx_n(m_tx_n),
        .hipi_rx_p(c_tx_p), .hipi_rx_n(c_tx_n),
        .sideband_remote_presence_in(m_sb_rp_in),
        .sideband_remote_presence_out(m_sb_rp_out),
        .sideband_cfg_req(m_sb_cfg_req), .sideband_cfg_ack(m_sb_cfg_ack)
    );

    initial hipi_logic_clk = 0;
    initial hipi_sb_clk = 0;
    always #5 hipi_logic_clk = ~hipi_logic_clk;
    always #25 hipi_sb_clk = ~hipi_sb_clk;

    int errors = 0, cases = 0;

    initial begin
        rst_n = 0; hipi_sb_rst_n = 0;
        c_cpif_tx_valid = 0; c_cpif_tx_data = 0; c_cpif_rx_ready = 1;
        c_training_start = 0; c_sb_rp_in = 1; c_sb_cfg_req = 0;
        m_cpif_tx_valid = 0; m_cpif_tx_data = 0; m_cpif_rx_ready = 1;
        m_training_start = 0; m_sb_rp_in = 1; m_sb_cfg_req = 0;
        repeat(3) @(posedge hipi_sb_clk);
        rst_n = 1; hipi_sb_rst_n = 1;

        // Trigger training on both
        c_training_start = 1; m_training_start = 1;
        // Wait long enough for FSM to walk: SEND_PATTERN(64) + DESKEW(64) + REPAIR + LINK_UP
        begin : train_wait
            int cyc = 0;
            int c_done = 0, m_done = 0;
            while ((cyc < 300) && !(c_done && m_done)) begin
                @(posedge hipi_sb_clk);
                if (c_training_done) c_done = 1;
                if (m_training_done) m_done = 1;
                cyc++;
            end
            cases = cases + 1;
            if (!(c_done && m_done)) begin
                errors = errors + 1; $display("FAIL training not done (c=%0d m=%0d) cyc=%0d", c_done, m_done, cyc);
            end else $display("PASS training done on both");
        end
        c_training_start = 0; m_training_start = 0;

        // Loopback: compute tx -> memory rx
        @(negedge hipi_logic_clk);
        c_cpif_tx_valid = 1; c_cpif_tx_data = {12{64'hA5A5_5A5A_DEAD_BEEF}};
        begin : tx_wait
            int g = 0;
            while (!(c_cpif_tx_valid && c_cpif_tx_ready) && g < 50) begin @(posedge hipi_logic_clk); g++; end
            if (g >= 50) begin errors = errors + 1; $display("FAIL cpif_tx not accepted"); end
        end
        @(negedge hipi_logic_clk);
        c_cpif_tx_valid = 0;

        // Wait for memory rx
        begin : rx_wait
            int g = 0;
            while (!m_cpif_rx_valid && g < 200) begin @(posedge hipi_logic_clk); g++; end
            cases = cases + 1;
            if (!m_cpif_rx_valid) begin errors = errors + 1; $display("FAIL m_cpif_rx never valid"); end
            else begin
                if (m_cpif_rx_data !== {12{64'hA5A5_5A5A_DEAD_BEEF}}) begin
                    errors = errors + 1; $display("FAIL m_cpif_rx_data mismatch");
                end else $display("PASS loopback compute->memory");
            end
        end

        // Reverse direction
        @(negedge hipi_logic_clk);
        m_cpif_tx_valid = 1; m_cpif_tx_data = {12{64'h0F0F_0F0F_CAFE_BABE}};
        begin : tx_wait2
            int g = 0;
            while (!(m_cpif_tx_valid && m_cpif_tx_ready) && g < 50) begin @(posedge hipi_logic_clk); g++; end
        end
        @(negedge hipi_logic_clk);
        m_cpif_tx_valid = 0;
        begin : rx_wait2
            int g = 0;
            while (!c_cpif_rx_valid && g < 200) begin @(posedge hipi_logic_clk); g++; end
            cases = cases + 1;
            if (!c_cpif_rx_valid) begin errors = errors + 1; $display("FAIL c_cpif_rx never valid"); end
            else $display("PASS reverse loopback");
        end

        if (errors == 0) $display("TB_HIPI_ELEC_PHY_MODEL: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_HIPI_ELEC_PHY_MODEL: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
