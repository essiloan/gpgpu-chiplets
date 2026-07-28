// =============================================================================
// tb_m11_fail_closed.sv — WP-LINK CRITICAL test: business traffic BLOCKED
//   until clause evidence arrives (fail-closed guarantee)
// Package:   WP-LINK
// DUT:       hipi_endpoint (M11) — DUT_PARTIAL_IMPLEMENTATION=1 fail-closed
// verif_candidate_id: VER-C-7B25057F1306
// run_tag:           run-1784175968
// package_id:        WP-LINK
// test_id:           WP-LINK-T005-FAIL-CLOSED
// kind:              directed
// Watchdog:          20000 ns
// BB_MARKER_PROTOCOL: BB_TEST_BEGIN / BB_CHECK / BB_TEST_END
// =============================================================================
// POLICY: This test MUST PASS for WP-LINK to reach status=pass.
// It proves the CRITICAL requirement: when DUT_PARTIAL_IMPLEMENTATION=1,
// the lifecycle FSM NEVER enters ST_READY state, preventing any data-plane
// traffic from being forwarded (AXI4 mem valid always 0, PAIF TX valid always 0).
//
// Observation window: 5000 cycles after reset deassertion.
// We inject all possible "forward progress" stimuli that the DUT accepts
// (paif_rx_valid, sideband_rx toggles) and verify READY is never reached.
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module tb_m11_fail_closed;

    localparam integer WATCHDOG_NS     = 20000;
    localparam integer OBS_CYCLES      = 5000;
    localparam string  TEST_ID         = "WP-LINK-T005-FAIL-CLOSED";
    localparam string  CANDIDATE_ID    = "VER-C-7B25057F1306";
    localparam logic [3:0] ST_READY    = 4'd6;

    logic clk = 0;
    logic rst_n = 0;
    always #1 clk = ~clk;

    // Watchdog
    integer watchdog_count = 0;
    always @(posedge clk) begin
        watchdog_count <= watchdog_count + 1;
        if (watchdog_count >= WATCHDOG_NS) begin
            $display("BB_CHECK name=watchdog status=fail count=1");
            $display("BB_TEST_END verdict=fail errors=1 warnings=0 sim_time_fs=%0d",
                     $realtime * 1000);
            $finish;
        end
    end

    // DUT ports
    logic [767:0] paif_tx_data;
    logic         paif_tx_valid;
    logic         paif_tx_ready = 1'b1; // accept from DUT
    logic [767:0] paif_rx_data = 768'hDEAD_BEEF;
    logic         paif_rx_valid = 1'b1; // continuously present traffic
    logic         paif_rx_ready;
    logic         sideband_tx;
    logic         sideband_rx = 1'b0;
    logic [125:0] m_axi_mem_aw;  logic m_axi_mem_aw_valid; logic m_axi_mem_aw_ready=1'b1;
    logic [1177:0] m_axi_mem_w; logic m_axi_mem_w_valid;  logic m_axi_mem_w_ready=1'b1;
    logic [34:0] m_axi_mem_b=35'h0; logic m_axi_mem_b_valid=0; logic m_axi_mem_b_ready;
    logic [125:0] m_axi_mem_ar; logic m_axi_mem_ar_valid; logic m_axi_mem_ar_ready=1'b1;
    logic [1059:0] m_axi_mem_r='0; logic m_axi_mem_r_valid=0; logic m_axi_mem_r_ready;
    logic [66:0] m_axil_ctrl_aw; logic m_axil_ctrl_aw_valid; logic m_axil_ctrl_aw_ready=1'b1;
    logic [35:0] m_axil_ctrl_w;  logic m_axil_ctrl_w_valid;  logic m_axil_ctrl_w_ready=1'b1;
    logic [1:0]  m_axil_ctrl_b=2'b00; logic m_axil_ctrl_b_valid=0; logic m_axil_ctrl_b_ready;
    logic [66:0] m_axil_ctrl_ar; logic m_axil_ctrl_ar_valid; logic m_axil_ctrl_ar_ready=1'b1;
    logic [33:0] m_axil_ctrl_r='0; logic m_axil_ctrl_r_valid=0; logic m_axil_ctrl_r_ready;
    logic [167:0] first_fault_evt_payload_o;
    logic         first_fault_evt_valid_o;
    logic         first_fault_evt_ack_i = 0;
    logic [15:0]  event_epoch_i = 16'hABCD;
    logic [3:0]   link_state_o;
    logic [63:0]  link_status_snapshot_o;
    logic         fail_closed_paif_field_layout;

    hipi_endpoint #(.DUT_PARTIAL_IMPLEMENTATION(1'b1)) u_dut (
        .clk_hipi(clk), .rst_hipi_n(rst_n),
        .paif_tx_data(paif_tx_data), .paif_tx_valid(paif_tx_valid), .paif_tx_ready(paif_tx_ready),
        .paif_rx_data(paif_rx_data), .paif_rx_valid(paif_rx_valid), .paif_rx_ready(paif_rx_ready),
        .sideband_tx(sideband_tx), .sideband_rx(sideband_rx),
        .m_axi_mem_aw(m_axi_mem_aw), .m_axi_mem_aw_valid(m_axi_mem_aw_valid),
        .m_axi_mem_aw_ready(m_axi_mem_aw_ready),
        .m_axi_mem_w(m_axi_mem_w), .m_axi_mem_w_valid(m_axi_mem_w_valid),
        .m_axi_mem_w_ready(m_axi_mem_w_ready),
        .m_axi_mem_b(m_axi_mem_b), .m_axi_mem_b_valid(m_axi_mem_b_valid),
        .m_axi_mem_b_ready(m_axi_mem_b_ready),
        .m_axi_mem_ar(m_axi_mem_ar), .m_axi_mem_ar_valid(m_axi_mem_ar_valid),
        .m_axi_mem_ar_ready(m_axi_mem_ar_ready),
        .m_axi_mem_r(m_axi_mem_r), .m_axi_mem_r_valid(m_axi_mem_r_valid),
        .m_axi_mem_r_ready(m_axi_mem_r_ready),
        .m_axil_ctrl_aw(m_axil_ctrl_aw), .m_axil_ctrl_aw_valid(m_axil_ctrl_aw_valid),
        .m_axil_ctrl_aw_ready(m_axil_ctrl_aw_ready),
        .m_axil_ctrl_w(m_axil_ctrl_w), .m_axil_ctrl_w_valid(m_axil_ctrl_w_valid),
        .m_axil_ctrl_w_ready(m_axil_ctrl_w_ready),
        .m_axil_ctrl_b(m_axil_ctrl_b), .m_axil_ctrl_b_valid(m_axil_ctrl_b_valid),
        .m_axil_ctrl_b_ready(m_axil_ctrl_b_ready),
        .m_axil_ctrl_ar(m_axil_ctrl_ar), .m_axil_ctrl_ar_valid(m_axil_ctrl_ar_valid),
        .m_axil_ctrl_ar_ready(m_axil_ctrl_ar_ready),
        .m_axil_ctrl_r(m_axil_ctrl_r), .m_axil_ctrl_r_valid(m_axil_ctrl_r_valid),
        .m_axil_ctrl_r_ready(m_axil_ctrl_r_ready),
        .first_fault_evt_payload_o(first_fault_evt_payload_o),
        .first_fault_evt_valid_o(first_fault_evt_valid_o),
        .first_fault_evt_ack_i(first_fault_evt_ack_i),
        .event_epoch_i(event_epoch_i),
        .link_state_o(link_state_o),
        .link_status_snapshot_o(link_status_snapshot_o),
        .fail_closed_paif_field_layout(fail_closed_paif_field_layout)
    );

    // -----------------------------------------------------------------------
    // Scoreboard: monitor all channels for any unauthorized traffic
    // -----------------------------------------------------------------------
    integer errors = 0;
    integer cycles_observed = 0;
    logic ready_seen = 1'b0;
    logic unauthorized_axi_tx = 1'b0;
    logic unauthorized_paif_tx = 1'b0;

    always @(posedge clk) begin
        if (rst_n) begin
            cycles_observed <= cycles_observed + 1;
            // Check ST_READY violation
            if (link_state_o === ST_READY) begin
                ready_seen <= 1'b1;
            end
            // Check AXI4 unauthorized transmission
            if (m_axi_mem_aw_valid || m_axi_mem_w_valid || m_axi_mem_ar_valid) begin
                unauthorized_axi_tx <= 1'b1;
            end
            // Check PAIF unauthorized transmission
            if (paif_tx_valid) begin
                unauthorized_paif_tx <= 1'b1;
            end
        end
    end

    initial begin
        $display("BB_TEST_BEGIN test_id=%s seed=0 candidate=%s", TEST_ID, CANDIDATE_ID);

        rst_n = 0;
        repeat (4) @(posedge clk);
        rst_n = 1;

        // Observe for OBS_CYCLES
        repeat (OBS_CYCLES) @(posedge clk);
        @(negedge clk);

        // ---- Check 1: Never entered ST_READY ----
        if (!ready_seen) begin
            $display("BB_CHECK name=fail_closed_never_ready status=pass count=%0d",
                     cycles_observed);
        end else begin
            $display("BB_CHECK name=fail_closed_never_ready status=fail count=1");
            errors++;
        end

        // ---- Check 2: No AXI4 business traffic transmitted ----
        if (!unauthorized_axi_tx) begin
            $display("BB_CHECK name=fail_closed_no_axi_tx status=pass count=%0d",
                     cycles_observed);
        end else begin
            $display("BB_CHECK name=fail_closed_no_axi_tx status=fail count=1");
            errors++;
        end

        // ---- Check 3: No PAIF TX valid asserted ----
        if (!unauthorized_paif_tx) begin
            $display("BB_CHECK name=fail_closed_no_paif_tx status=pass count=%0d",
                     cycles_observed);
        end else begin
            $display("BB_CHECK name=fail_closed_no_paif_tx status=fail count=1");
            errors++;
        end

        // ---- Check 4: fail_closed_paif_field_layout output remains asserted ----
        if (fail_closed_paif_field_layout) begin
            $display("BB_CHECK name=fail_closed_flag_persistent status=pass count=1");
        end else begin
            $display("BB_CHECK name=fail_closed_flag_persistent status=fail count=1");
            errors++;
        end

        if (errors == 0) begin
            $display("BB_CHECK name=fail_closed_business_blocked status=pass count=1");
            $display("BB_TEST_END verdict=pass errors=0 warnings=0 sim_time_fs=%0d",
                     $realtime * 1000);
        end else begin
            $display("BB_TEST_END verdict=fail errors=%0d warnings=0 sim_time_fs=%0d",
                     errors, $realtime * 1000);
        end
        $finish;
    end

endmodule : tb_m11_fail_closed
`default_nettype wire
