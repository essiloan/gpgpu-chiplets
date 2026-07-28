// M11 canonical-payload check.
// M11 has two trigger paths:
//   crc_err_thresh_hit -> FF_CODE_CRC_THRESH=0x11
//   retrain_thresh_hit -> FF_CODE_RETRAIN_THRESH=0x21
// Both are non-txn link events -> reqid 0xFB.
// Triggering these requires the CRC/ARQ counters to cross thresholds, which is complex.
// SIMPLER APPROACH: use a "force" to override the threshold signals to 1, then check the
// ff_payload output. This is a legal fault-injection (we are forcing the trigger condition,
// not the output).
`default_nettype none
`timescale 1ns/1ps

module tb_m11_canonical;

    task automatic bb_test_begin(input string t); $display("BB_TEST_BEGIN test_id=%s", t); endtask
    task automatic bb_check(input string n, input bit ok); $display("BB_CHECK name=%s status=%s count=%0d", n, ok ? "PASS":"FAIL", ok); endtask
    task automatic bb_test_end(input string v, input int e); $display("BB_TEST_END verdict=%s errors=%0d", v, e); endtask

    logic clk_hipi, rst_hipi_n;
    initial clk_hipi = 1'b0;
    always #5 clk_hipi = ~clk_hipi;

    // M11 has many ports; we instantiate with all-tied and force the threshold signals
    // Use the actual port list of hipi_endpoint
    logic [767:0] paif_tx_data; logic paif_tx_valid, paif_tx_ready;
    logic [767:0] paif_rx_data; logic paif_rx_valid, paif_rx_ready;
    logic sideband_tx, sideband_rx;
    logic [125:0] m_axi_mem_aw; logic m_axi_mem_aw_valid, m_axi_mem_aw_ready;
    logic [1177:0] m_axi_mem_w; logic m_axi_mem_w_valid, m_axi_mem_w_ready;
    logic [34:0] m_axi_mem_b; logic m_axi_mem_b_valid, m_axi_mem_b_ready;
    logic [125:0] m_axi_mem_ar; logic m_axi_mem_ar_valid, m_axi_mem_ar_ready;
    logic [1059:0] m_axi_mem_r; logic m_axi_mem_r_valid, m_axi_mem_r_ready;
    logic [66:0] m_axil_ctrl_aw; logic m_axil_ctrl_aw_valid, m_axil_ctrl_aw_ready;
    logic [35:0] m_axil_ctrl_w; logic m_axil_ctrl_w_valid, m_axil_ctrl_w_ready;
    logic [1:0] m_axil_ctrl_b; logic m_axil_ctrl_b_valid, m_axil_ctrl_b_ready;
    logic [66:0] m_axil_ctrl_ar; logic m_axil_ctrl_ar_valid, m_axil_ctrl_ar_ready;
    logic [33:0] m_axil_ctrl_r; logic m_axil_ctrl_r_valid, m_axil_ctrl_r_ready;
    logic [3:0] link_state_o;
    logic [63:0] link_status_snapshot_o;
    logic fail_closed_paif_field_layout;
    logic [167:0] m11_ff_payload;
    logic m11_ff_valid, m11_ff_ack;
    logic [15:0] event_epoch_hipi;
    initial event_epoch_hipi = 16'h5678;

    hipi_endpoint u_m11 (
        .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
        .paif_tx_data(paif_tx_data), .paif_tx_valid(paif_tx_valid), .paif_tx_ready(paif_tx_ready),
        .paif_rx_data(paif_rx_data), .paif_rx_valid(paif_rx_valid), .paif_rx_ready(paif_rx_ready),
        .sideband_tx(sideband_tx), .sideband_rx(sideband_rx),
        .m_axi_mem_aw(m_axi_mem_aw), .m_axi_mem_aw_valid(m_axi_mem_aw_valid), .m_axi_mem_aw_ready(m_axi_mem_aw_ready),
        .m_axi_mem_w(m_axi_mem_w), .m_axi_mem_w_valid(m_axi_mem_w_valid), .m_axi_mem_w_ready(m_axi_mem_w_ready),
        .m_axi_mem_b(m_axi_mem_b), .m_axi_mem_b_valid(m_axi_mem_b_valid), .m_axi_mem_b_ready(m_axi_mem_b_ready),
        .m_axi_mem_ar(m_axi_mem_ar), .m_axi_mem_ar_valid(m_axi_mem_ar_valid), .m_axi_mem_ar_ready(m_axi_mem_ar_ready),
        .m_axi_mem_r(m_axi_mem_r), .m_axi_mem_r_valid(m_axi_mem_r_valid), .m_axi_mem_r_ready(m_axi_mem_r_ready),
        .m_axil_ctrl_aw(m_axil_ctrl_aw), .m_axil_ctrl_aw_valid(m_axil_ctrl_aw_valid), .m_axil_ctrl_aw_ready(m_axil_ctrl_aw_ready),
        .m_axil_ctrl_w(m_axil_ctrl_w), .m_axil_ctrl_w_valid(m_axil_ctrl_w_valid), .m_axil_ctrl_w_ready(m_axil_ctrl_w_ready),
        .m_axil_ctrl_b(m_axil_ctrl_b), .m_axil_ctrl_b_valid(m_axil_ctrl_b_valid), .m_axil_ctrl_b_ready(m_axil_ctrl_b_ready),
        .m_axil_ctrl_ar(m_axil_ctrl_ar), .m_axil_ctrl_ar_valid(m_axil_ctrl_ar_valid), .m_axil_ctrl_ar_ready(m_axil_ctrl_ar_ready),
        .m_axil_ctrl_r(m_axil_ctrl_r), .m_axil_ctrl_r_valid(m_axil_ctrl_r_valid), .m_axil_ctrl_r_ready(m_axil_ctrl_r_ready),
        .link_state_o(link_state_o),
        .link_status_snapshot_o(link_status_snapshot_o),
        .fail_closed_paif_field_layout(fail_closed_paif_field_layout),
        .first_fault_evt_payload_o(m11_ff_payload),
        .first_fault_evt_valid_o(m11_ff_valid),
        .first_fault_evt_ack_i(m11_ff_ack),
        .event_epoch_i(event_epoch_hipi)
    );

    int errors = 0;

    initial begin
        rst_hipi_n = 0;
        paif_tx_ready = 0; paif_rx_valid = 0; sideband_rx = 0;
        m_axi_mem_aw_ready = 0; m_axi_mem_w_ready = 0; m_axi_mem_b_valid = 0;
        m_axi_mem_ar_ready = 0; m_axi_mem_r_valid = 0;
        m_axil_ctrl_aw_ready = 0; m_axil_ctrl_w_ready = 0; m_axil_ctrl_b_valid = 0;
        m_axil_ctrl_ar_ready = 0; m_axil_ctrl_r_valid = 0;
        m11_ff_ack = 0;
        repeat (5) @(posedge clk_hipi);
        rst_hipi_n = 1;
        repeat (10) @(posedge clk_hipi);

        bb_test_begin("T-RTLC0022-M11-crc-thresh-trigger");
        // Force crc_err_thresh_hit=1 to trigger FF with code 0x11
        // The threshold is an internal combinational signal; force the underlying counter to be large.
        // Per M11 source: crc_err_thresh_hit = (crc_err_count_q >= CRC_ERR_THRESHOLD)
        // Force the counter directly.
        force u_m11.crc_err_count_q = 16'hFFFF;
        repeat (5) @(posedge clk_hipi);
        // Now wait for ff_pending_q to set
        repeat (5) @(posedge clk_hipi);

        if (m11_ff_valid) begin
            bb_check("M11_event_epoch_canonical", m11_ff_payload[167:152] == event_epoch_hipi);
            if (m11_ff_payload[167:152] != event_epoch_hipi) errors = errors + 1;
            bb_check("M11_launch_sequence_unpolluted", m11_ff_payload[151:120] == 32'h0);
            if (m11_ff_payload[151:120] != 32'h0) errors = errors + 1;
            bb_check("M11_fault_code_canonical_0x11_crc", m11_ff_payload[119:112] == 8'h11);
            if (m11_ff_payload[119:112] != 8'h11) errors = errors + 1;
            bb_check("M11_requester_id_0xFB", m11_ff_payload[111:104] == 8'hFB);
            if (m11_ff_payload[111:104] != 8'hFB) errors = errors + 1;
            bb_check("M11_address_zero", m11_ff_payload[103:40] == 64'h0);
            if (m11_ff_payload[103:40] != 64'h0) errors = errors + 1;
            bb_check("M11_reset_cause_zero", m11_ff_payload[7:0] == 8'h0);
            if (m11_ff_payload[7:0] != 8'h0) errors = errors + 1;
            bb_check("M11_NO_mispack_at_151_144", m11_ff_payload[151:144] == 8'h0);
            if (m11_ff_payload[151:144] != 8'h0) errors = errors + 1;
            // Check NO non-canonical layout (old bug)
            bb_check("M11_NO_event_code_at_23_16", m11_ff_payload[23:16] != 8'h11);
            if (m11_ff_payload[23:16] == 8'h11) errors = errors + 1;
            bb_check("M11_NO_event_epoch_at_15_0", m11_ff_payload[15:0] != event_epoch_hipi);
            if (m11_ff_payload[15:0] == event_epoch_hipi) errors = errors + 1;
        end else begin
            bb_check("M11_ff_valid_observed", 1'b0);
            errors = errors + 1;
        end
        bb_test_end(errors == 0 ? "PASS" : "FAIL", errors);

        // Release force
        release u_m11.crc_err_count_q;
        // Ack to clear
        m11_ff_ack = 1;
        repeat (5) @(posedge clk_hipi);
        m11_ff_ack = 0;
        repeat (10) @(posedge clk_hipi);

        $finish;
    end

    initial begin #50000; $display("BB_TEST_END verdict=FAIL errors=999 timeout"); $finish; end

endmodule
`default_nettype wire
