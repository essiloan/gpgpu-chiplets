// SPDX-License-Identifier: Apache-2.0
//
// FTP-023 / FTP-043 — hipi_link_layer FSM.
// DOWN -> TRAINING -> READY (all lanes pass) ; READY->DEGRADED on RP loss;
// READY->ERROR on fatal_crc; ERROR->TRAINING on link_reset.

`timescale 1ns/1ps

module tb_hipi_link_layer;
    localparam int N = 72;
    logic hipi_logic_clk, rst_n, hipi_sb_clk;
    logic train_req, link_reset, fallback_enable;
    logic sideband_remote_presence, training_done_pulse;
    logic [N-1:0] training_lanes_pass;
    logic fatal_crc_pulse, electrical_fault_pulse;
    wire [2:0]  link_state_out;
    wire [15:0] training_status_out;
    wire        crc_error_pulse;
    wire        link_ready;
    wire        remote_presence_loss_pulse;

    hipi_link_layer #(.NUM_LANES(N)) dut (
        .hipi_logic_clk(hipi_logic_clk), .rst_n(rst_n), .hipi_sb_clk(hipi_sb_clk),
        .train_req(train_req), .link_reset(link_reset), .fallback_enable(fallback_enable),
        .sideband_remote_presence(sideband_remote_presence),
        .training_done_pulse(training_done_pulse),
        .training_lanes_pass(training_lanes_pass),
        .fatal_crc_pulse(fatal_crc_pulse),
        .electrical_fault_pulse(electrical_fault_pulse),
        .link_state_out(link_state_out), .training_status_out(training_status_out),
        .crc_error_pulse(crc_error_pulse),
        .link_ready(link_ready),
        .remote_presence_loss_pulse(remote_presence_loss_pulse)
    );

    initial hipi_logic_clk = 0;
    initial hipi_sb_clk = 0;
    always #5 hipi_logic_clk = ~hipi_logic_clk;
    always #25 hipi_sb_clk = ~hipi_sb_clk;

    int errors = 0, cases = 0;

    task automatic pulse_sb(input logic sig);
        @(negedge hipi_sb_clk); sig = 1;
        @(negedge hipi_sb_clk); sig = 0;
    endtask

    initial begin
        rst_n = 0; train_req = 0; link_reset = 0; fallback_enable = 0;
        sideband_remote_presence = 0; training_done_pulse = 0;
        training_lanes_pass = '0; fatal_crc_pulse = 0; electrical_fault_pulse = 0;
        repeat(3) @(posedge hipi_sb_clk);
        rst_n = 1;

        cases = cases + 1;
        if (link_state_out !== 3'b000) begin errors = errors + 1; $display("FAIL initial DOWN got=%b", link_state_out); end
        else $display("PASS initial DOWN");

        // DOWN -> TRAINING
        sideband_remote_presence = 1; train_req = 1;
        @(posedge hipi_sb_clk); @(posedge hipi_sb_clk);
        cases = cases + 1;
        if (link_state_out !== 3'b001) begin errors = errors + 1; $display("FAIL TRAINING got=%b", link_state_out); end
        else $display("PASS TRAINING");

        // TRAINING -> READY (all lanes pass)
        training_lanes_pass = {N{1'b1}};
        pulse_sb(training_done_pulse);
        @(posedge hipi_sb_clk);
        cases = cases + 1;
        if (link_state_out !== 3'b010) begin errors = errors + 1; $display("FAIL READY got=%b", link_state_out); end
        else $display("PASS READY");
        cases = cases + 1;
        if (!link_ready) begin errors = errors + 1; $display("FAIL link_ready=0 in READY"); end
        else $display("PASS link_ready=1");

        // READY -> DEGRADED on RP loss
        sideband_remote_presence = 0;
        @(posedge hipi_sb_clk); @(posedge hipi_sb_clk);
        cases = cases + 1;
        if (link_state_out !== 3'b011) begin errors = errors + 1; $display("FAIL DEGRADED got=%b", link_state_out); end
        else $display("PASS DEGRADED on RP loss");
        cases = cases + 1;
        if (!remote_presence_loss_pulse) begin errors = errors + 1; $display("FAIL rp_loss_pulse"); end
        else $display("PASS rp_loss_pulse");

        // DEGRADED -> ERROR on fatal_crc
        sideband_remote_presence = 1;
        pulse_sb(fatal_crc_pulse);
        @(posedge hipi_sb_clk);
        cases = cases + 1;
        if (link_state_out !== 3'b100) begin errors = errors + 1; $display("FAIL ERROR got=%b", link_state_out); end
        else $display("PASS ERROR on fatal_crc");

        // ERROR -> TRAINING on link_reset
        link_reset = 1;
        @(posedge hipi_sb_clk); @(posedge hipi_sb_clk);
        cases = cases + 1;
        if (link_state_out !== 3'b001) begin errors = errors + 1; $display("FAIL retrain got=%b", link_state_out); end
        else $display("PASS retrain from ERROR");
        link_reset = 0;

        // TRAINING -> DEGRADED (partial lanes)
        training_lanes_pass = '0;
        training_lanes_pass[0] = 1'b1;
        pulse_sb(training_done_pulse);
        @(posedge hipi_sb_clk);
        cases = cases + 1;
        if (link_state_out !== 3'b011) begin errors = errors + 1; $display("FAIL DEGRADED partial got=%b", link_state_out); end
        else $display("PASS DEGRADED partial");

        if (errors == 0) $display("TB_HIPI_LINK_LAYER: PASS (%0d/%0d)", cases, cases);
        else             $display("TB_HIPI_LINK_LAYER: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule
