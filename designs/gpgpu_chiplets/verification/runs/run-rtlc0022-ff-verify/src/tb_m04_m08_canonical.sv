// M04 (security_policy_agent) + M08 (gpgpu_subsystem_wrapper) canonical-payload check.
// Both have static `assign first_fault_evt_payload_o = {FF_EPOCH, FF_SEQ, FF_CODE, FF_REQID, FF_ADDR, FF_SYNDR, FF_RCAUSE}`.
// We instantiate each with reset applied, drive no stimulus, and read the payload output.
// M04 authorized code 0x41 (LIFECYCLE_ILLEGAL_TRANSITION), reqid 0xF2.
// M08 authorized code 0x62 (WATCHDOG_TIMEOUT), reqid 0xF3.
`default_nettype none
`timescale 1ns/1ps

module tb_m04_m08_canonical;

    task automatic bb_test_begin(input string t); $display("BB_TEST_BEGIN test_id=%s", t); endtask
    task automatic bb_check(input string n, input bit ok); $display("BB_CHECK name=%s status=%s count=%0d", n, ok ? "PASS":"FAIL", ok); endtask
    task automatic bb_test_end(input string v, input int e); $display("BB_TEST_END verdict=%s errors=%0d", v, e); endtask

    logic clk_sys, clk_gpgpu, rst_sys_n, rst_gpgpu_n;
    initial clk_sys = 1'b0; initial clk_gpgpu = 1'b0;
    always #5 clk_sys = ~clk_sys;
    always #5 clk_gpgpu = ~clk_gpgpu;

    // ---------- M04 instance ----------
    logic [1:0]  m04_lifecycle_strap;
    logic        m04_auth_result_inject;
    logic        m04_manifest_version_match, m04_manifest_build_match;
    logic [1:0]  m04_lifecycle_state;
    logic        m04_debug_auth_ok, m04_jtag_bus_grant, m04_sysdbg_access_grant;
    logic        m04_firewall_default_deny, m04_dft_enable, m04_alert_escalation;
    logic        m04_audit_log_valid;
    logic [31:0] m04_audit_log_data;
    logic [5:0]  m04_firewall_aperture_enable;
    logic [167:0] m04_ff_payload;

    security_policy_agent u_m04 (
        .clk_sys(clk_sys), .rst_sys_n(rst_sys_n),
        .lifecycle_strap(m04_lifecycle_strap),
        .auth_result_inject(m04_auth_result_inject),
        .manifest_version_match(m04_manifest_version_match),
        .manifest_build_match(m04_manifest_build_match),
        .lifecycle_state(m04_lifecycle_state),
        .debug_auth_ok(m04_debug_auth_ok),
        .jtag_bus_grant(m04_jtag_bus_grant),
        .sysdbg_access_grant(m04_sysdbg_access_grant),
        .firewall_default_deny(m04_firewall_default_deny),
        .firewall_aperture_enable(m04_firewall_aperture_enable),
        .dft_enable(m04_dft_enable),
        .alert_escalation(m04_alert_escalation),
        .audit_log_valid(m04_audit_log_valid),
        .audit_log_data(m04_audit_log_data),
        .first_fault_evt_payload_o(m04_ff_payload)
    );

    // ---------- M08 instance ----------
    logic rst_gpgpu_n_m08;
    logic m08_gpu_busy, m08_init_done, m08_launch_ack, m08_fault_irq, m08_gpu_irq;
    logic [31:0] m08_host_req_bits_addr, m08_host_req_bits_wdata;
    logic [3:0]  m08_host_req_bits_wstrb;
    logic        m08_host_req_bits_ren, m08_host_req_valid, m08_host_req_ready;
    logic [31:0] m08_host_rsp_bits_rdata;
    logic [1:0]  m08_host_rsp_bits_rresp;
    logic        m08_gpu_clock_gate_en, m08_gpu_clock_gate_ack;
    logic        m08_launch_valid, m08_launch_done, m08_interrupt;
    logic        m08_first_fault_evt_valid;
    logic [167:0] m08_first_fault_evt_payload;
    logic [63:0] m08_m_axil_araddr; logic m08_m_axil_arvalid, m08_m_axil_arready;
    logic [31:0] m08_m_axil_rdata; logic [1:0] m08_m_axil_rresp;
    logic        m08_m_axil_rvalid, m08_m_axil_rready;
    logic        m08_m_axil_awvalid, m08_m_axil_awready;
    logic [31:0] m08_m_axil_wdata; logic [3:0] m08_m_axil_wstrb;
    logic        m08_m_axil_wvalid, m08_m_axil_wready;
    logic [1:0]  m08_m_axil_bresp; logic m08_m_axil_bvalid, m08_m_axil_bready;

    gpgpu_subsystem_wrapper u_m08 (
        .clk_gpgpu(clk_gpgpu), .rst_gpgpu_n(rst_gpgpu_n),
        .gpu_busy(m08_gpu_busy),
        .init_done(m08_init_done),
        .launch_ack(m08_launch_ack),
        .fault_irq(m08_fault_irq),
        .gpu_irq(m08_gpu_irq),
        .host_req_bits_addr(m08_host_req_bits_addr),
        .host_req_bits_wdata(m08_host_req_bits_wdata),
        .host_req_bits_wstrb(m08_host_req_bits_wstrb),
        .host_req_bits_ren(m08_host_req_bits_ren),
        .host_req_valid(m08_host_req_valid),
        .host_req_ready(m08_host_req_ready),
        .host_rsp_bits_rdata(m08_host_rsp_bits_rdata),
        .host_rsp_bits_rresp(m08_host_rsp_bits_rresp),
        .gpu_clock_gate_en(m08_gpu_clock_gate_en),
        .gpu_clock_gate_ack(m08_gpu_clock_gate_ack),
        .launch_valid(m08_launch_valid),
        .launch_done(m08_launch_done),
        .interrupt(m08_interrupt),
        .first_fault_evt_valid(m08_first_fault_evt_valid),
        .first_fault_evt_payload(m08_first_fault_evt_payload),
        // master AXI-Lite (unconnected => tie to driven regs)
        .m_axil_araddr(m08_m_axil_araddr),
        .m_axil_arvalid(m08_m_axil_arvalid), .m_axil_arready(m08_m_axil_arready),
        .m_axil_rdata(m08_m_axil_rdata), .m_axil_rresp(m08_m_axil_rresp),
        .m_axil_rvalid(m08_m_axil_rvalid), .m_axil_rready(m08_m_axil_rready),
        .m_axil_awvalid(m08_m_axil_awvalid), .m_axil_awready(m08_m_axil_awready),
        .m_axil_wdata(m08_m_axil_wdata), .m_axil_wstrb(m08_m_axil_wstrb),
        .m_axil_wvalid(m08_m_axil_wvalid), .m_axil_wready(m08_m_axil_wready),
        .m_axil_bresp(m08_m_axil_bresp), .m_axil_bvalid(m08_m_axil_bvalid), .m_axil_bready(m08_m_axil_bready)
    );

    int errors_m04 = 0;
    int errors_m08 = 0;

    initial begin
        rst_sys_n = 0; rst_gpgpu_n = 0;
        m04_lifecycle_strap = 2'b00;
        m04_auth_result_inject = 0;
        m04_manifest_version_match = 1; m04_manifest_build_match = 1;
        m08_host_req_bits_addr = 0; m08_host_req_bits_wdata = 0; m08_host_req_bits_wstrb = 0;
        m08_host_req_bits_ren = 0; m08_host_req_valid = 0; m08_host_req_ready = 1;
        m08_host_rsp_bits_rdata = 0; m08_host_rsp_bits_rresp = 0;
        m08_gpu_clock_gate_en = 0;
        m08_launch_valid = 0;
        m08_m_axil_araddr = 0; m08_m_axil_arvalid = 0; m08_m_axil_arready = 1;
        m08_m_axil_rdata = 0; m08_m_axil_rresp = 0; m08_m_axil_rvalid = 0; m08_m_axil_rready = 1;
        m08_m_axil_awvalid = 0; m08_m_axil_awready = 1;
        m08_m_axil_wdata = 0; m08_m_axil_wstrb = 0; m08_m_axil_wvalid = 0; m08_m_axil_wready = 1;
        m08_m_axil_bresp = 0; m08_m_axil_bvalid = 0; m08_m_axil_bready = 1;
        repeat (5) @(posedge clk_sys);
        rst_sys_n = 1; rst_gpgpu_n = 1;
        repeat (10) @(posedge clk_sys);

        bb_test_begin("T-RTLC0022-M04-static-payload");
        // M04 payload is static: epoch=0, seq=DEAD0004, code=0x41, reqid=0xF2, addr=0, syndr=0, rcause=0
        bb_check("M04_fault_code_canonical_0x41", m04_ff_payload[119:112] == 8'h41);
        if (m04_ff_payload[119:112] != 8'h41) errors_m04 = errors_m04 + 1;
        bb_check("M04_requester_id_0xF2", m04_ff_payload[111:104] == 8'hF2);
        if (m04_ff_payload[111:104] != 8'hF2) errors_m04 = errors_m04 + 1;
        bb_check("M04_no_unauthorized_0xAA", m04_ff_payload[119:112] != 8'hAA);
        if (m04_ff_payload[119:112] == 8'hAA) errors_m04 = errors_m04 + 1;
        bb_check("M04_NO_mispack_at_151_144", m04_ff_payload[151:144] == 8'h0);
        if (m04_ff_payload[151:144] != 8'h0) errors_m04 = errors_m04 + 1;
        bb_check("M04_address_zero", m04_ff_payload[103:40] == 64'h0);
        if (m04_ff_payload[103:40] != 64'h0) errors_m04 = errors_m04 + 1;
        bb_test_end(errors_m04 == 0 ? "PASS" : "FAIL", errors_m04);

        bb_test_begin("T-RTLC0022-M08-static-payload");
        // M08 payload is static when no fault triggered: epoch=0, seq=DEAD0008, code=0x62, reqid=0xF3, addr=0, syndr=0, rcause=0
        bb_check("M08_fault_code_canonical_0x62", m08_first_fault_evt_payload[119:112] == 8'h62);
        if (m08_first_fault_evt_payload[119:112] != 8'h62) errors_m08 = errors_m08 + 1;
        bb_check("M08_requester_id_0xF3", m08_first_fault_evt_payload[111:104] == 8'hF3);
        if (m08_first_fault_evt_payload[111:104] != 8'hF3) errors_m08 = errors_m08 + 1;
        bb_check("M08_no_unauthorized_0xFE", m08_first_fault_evt_payload[119:112] != 8'hFE);
        if (m08_first_fault_evt_payload[119:112] == 8'hFE) errors_m08 = errors_m08 + 1;
        bb_check("M08_NO_mispack_at_151_144", m08_first_fault_evt_payload[151:144] == 8'h0);
        if (m08_first_fault_evt_payload[151:144] != 8'h0) errors_m08 = errors_m08 + 1;
        bb_check("M08_address_zero", m08_first_fault_evt_payload[103:40] == 64'h0);
        if (m08_first_fault_evt_payload[103:40] != 64'h0) errors_m08 = errors_m08 + 1;
        bb_test_end(errors_m08 == 0 ? "PASS" : "FAIL", errors_m08);

        $finish;
    end

    initial begin #50000; $display("BB_TEST_END verdict=FAIL errors=999 timeout"); $finish; end

endmodule
`default_nettype wire
