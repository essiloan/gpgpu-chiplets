// =============================================================================
// Module:      gpgpu_chiplet_top
// Design:      gpgpu_chiplets
// Module ID:   M01
// Work Package: WP-generated_top
// Flow ID:     RTL-gpgpu_chiplets-1784122203
// Req Trace:   SYS-001 SYS-002 SYS-003 SYS-004 SYS-005 SYS-010 SYS-011 SYS-012
//              SYS-013 SYS-015 SYS-020 SYS-021 SYS-022 SYS-023 SYS-024 SYS-025
//              SYS-026 SYS-027 SYS-028 SYS-029 SYS-030 SYS-031 SYS-032 SYS-033
//              SYS-034 SYS-035 SYS-050 SYS-051 SYS-064 SYS-065 SYS-071 SYS-076
//
// Description: Top-level integration module for the GPGPU chiplet.
//   Wires all 17 sub-modules (M02..M18) together.
//   Contains the inline m01_first_fault_aggregator (14 producers, 7 legs,
//   first-event-wins sticky register with hold-until-ack semantics).
//
// Top-level I/O:
//   clk_sys/clk_gpgpu/clk_mem/clk_hipi (500 MHz), ref_clk (25 MHz), por_n
//   io_host_req_bits[351:0], io_host_rsp[33:0]
//   hipi_tx_data[767:0], hipi_rx_data[767:0]
//   tck/tms/tdi/tdo/tdo_oe, irq
//
// Ownership: WP-generated_top (rtl_ownership.py check-write ALLOWED)
// Synthesis:  Genus-synthesizable (no latches, async reset, sync release)
// =============================================================================
`default_nettype none
`timescale 1ns/1ps

module gpgpu_chiplet_top (
    // -----------------------------------------------------------------------
    // Clock and reset
    // -----------------------------------------------------------------------
    input  wire         clk_sys,           // 500 MHz system domain
    input  wire         clk_gpgpu,         // 500 MHz GPGPU domain
    input  wire         clk_mem,           // 500 MHz memory domain
    input  wire         clk_hipi,          // 500 MHz HIPI domain
    input  wire         ref_clk,           // 25 MHz reference
    input  wire         por_n,             // async active-low POR

    // -----------------------------------------------------------------------
    // Host interface (control/data plane via GPGPU subsystem)
    // -----------------------------------------------------------------------
    input  wire [351:0] io_host_req_bits,  // HIPI control ingress (19 fields packed)
    output wire [33:0]  io_host_rsp,       // host response (32-bit data + 2-bit resp)

    // -----------------------------------------------------------------------
    // HIPI physical-layer interface
    // -----------------------------------------------------------------------
    output wire [767:0] hipi_tx_data,      // HIPI PAIF TX (768-bit)
    input  wire [767:0] hipi_rx_data,      // HIPI PAIF RX (768-bit)

    // -----------------------------------------------------------------------
    // JTAG/DFT interface
    // -----------------------------------------------------------------------
    input  wire         tck,
    input  wire         tms,
    input  wire         tdi,
    output wire         tdo,
    output wire         tdo_oe,

    // -----------------------------------------------------------------------
    // Interrupt
    // -----------------------------------------------------------------------
    output wire         irq
);

    // =========================================================================
    // Internal net declarations
    // =========================================================================

    // -----------------------------------------------------------------------
    // M02: clock_reset_manager outputs
    // -----------------------------------------------------------------------
    wire        rst_sys_n;
    wire        rst_gpgpu_n;
    wire        rst_mem_n;
    wire        rst_hipi_n;
    wire        clk_sys_qualified;
    wire        clk_gpgpu_qualified;
    wire        clk_mem_qualified;
    wire        clk_hipi_qualified;
    wire [15:0] epoch_broadcast;
    wire        epoch_broadcast_valid;
    wire [3:0]  reset_release_ack;
    wire [7:0]  reset_cause;
    wire [3:0]  clock_health_status;
    wire [3:0]  reset_release_req;  // M03 -> M02

    // -----------------------------------------------------------------------
    // M04: security_policy_agent outputs
    // -----------------------------------------------------------------------
    wire [1:0]  lifecycle_state;
    wire        debug_auth_ok;
    wire        jtag_bus_grant;
    wire        sysdbg_access_grant;
    wire        firewall_default_deny;
    wire [5:0]  firewall_aperture_enable;
    wire        dft_enable;
    wire        alert_escalation;
    wire        audit_log_valid;
    wire [31:0] audit_log_data;
    // M04 first-fault (leg 1: security events)
    wire [167:0] m04_ff_payload;
    // M04 first-fault (LEG_SEC, clk_sys same-domain): valid derived from the
    // 168-bit payload epoch-nonzero convention (mirror of M03 sibling at
    // LEG_CTRL). The per-field reconstruction was removed — M04 drives the
    // full 168-bit envelope via first_fault_evt_payload_o(m04_ff_payload).
    wire        m04_ff_valid = (m04_ff_payload[167:152] != 16'd0);
    wire        m04_ff_ack;

    // M04 strap inputs (tie to default/safe values; JTAG auth wired below)
    wire [1:0]  lifecycle_strap    = 2'b00;  // TEST mode by default (override via strap)
    wire        auth_result_inject = debug_auth_ok;
    wire        manifest_version_match = 1'b1;
    wire        manifest_build_match   = 1'b1;

    // -----------------------------------------------------------------------
    // M03: local_system_controller outputs
    // -----------------------------------------------------------------------
    wire        compat_mismatch_sticky;
    wire [2:0]  activity_state;
    wire [7:0]  boot_status;
    wire        launch_gate;
    wire        bulk_gate;
    wire        firewall_enable;
    wire        dram_init_req;
    wire        gpgpu_scoped_reset_req;
    wire        hipi_retrain_req;
    wire        fatal_latched;
    wire [167:0] m03_ff_payload;  // M03 first-fault payload output (leg 0: system ctrl)

    // M03 input signals from other modules
    wire        hipi_link_ready;     // from M11 (link_state_o == READY)
    wire        hipi_profile_match;  // stub tie to 1 (fail-closed check in M11)
    wire        hipi_u0_ready;       // from M11 lifecycle
    wire        compat_pass;         // stub tie 1 (compat check in M11)
    wire        dram_init_valid;     // from M14
    wire        dram_ras_fault;      // from M14
    wire        gpgpu_wrapper_ready; // from M08
    wire        gpgpu_wg_done;       // from M08 gpu_busy (inverted)
    wire        gpgpu_fault;         // from M08 (ff valid)
    wire        first_fault_valid;   // from inline aggregator
    wire        watchdog_expired;    // stub tie 0
    wire        security_alert;      // from M04
    wire        recovery_req;        // stub tie 0
    wire [31:0] recovery_sequence;   // stub tie 0

    // hipi_link_ready: M11 link_state == READY (4'd6)
    wire [3:0] u_hipi_endpoint_link_state;

    assign hipi_profile_match = 1'b1;
    assign hipi_u0_ready      = (u_hipi_endpoint_link_state == 4'd4); // ST_U0_MGMT_SERVICE
    assign compat_pass        = 1'b1;
    assign watchdog_expired   = 1'b0;
    assign recovery_req       = 1'b0;
    assign recovery_sequence  = 32'h0;
    assign security_alert     = alert_escalation;

    // -----------------------------------------------------------------------
    // M05: system_csr outputs
    // -----------------------------------------------------------------------
    wire        m05_irq;
    wire [2:0]  irq_mask;
    wire        snapshot_request;
    wire [31:0] snapshot_sequence;
    // M05 AXI4-Lite slave (from M07 m0 port)
    wire [63:0] m05_axil_awaddr;
    wire        m05_axil_awvalid;
    wire        m05_axil_awready;
    wire [31:0] m05_axil_wdata;
    wire [3:0]  m05_axil_wstrb;
    wire        m05_axil_wvalid;
    wire        m05_axil_wready;
    wire [1:0]  m05_axil_bresp;
    wire        m05_axil_bvalid;
    wire        m05_axil_bready;
    wire [63:0] m05_axil_araddr;
    wire        m05_axil_arvalid;
    wire        m05_axil_arready;
    wire [31:0] m05_axil_rdata;
    wire [1:0]  m05_axil_rresp;
    wire        m05_axil_rvalid;
    wire        m05_axil_rready;

    // M05 inputs
    wire        m05_completion_pending = 1'b0; // stub
    wire [167:0] m05_ff_snapshot;   // from inline aggregator
    wire [63:0]  counter_snapshot_data  = 64'd0; // stub
    wire         counter_snapshot_valid = 1'b0;  // stub

    // -----------------------------------------------------------------------
    // M06: ctrl_ingress_mux interconnect
    // -----------------------------------------------------------------------
    // M13 AXI4-Lite master -> M06 hipi_ctrl slave
    wire [63:0] m13_m_axil_aw_addr;
    wire [2:0]  m13_m_axil_aw_prot;
    wire        m13_m_axil_aw_valid;
    wire        m13_m_axil_aw_ready;
    wire [31:0] m13_m_axil_w_data;
    wire [3:0]  m13_m_axil_w_strb;
    wire        m13_m_axil_w_valid;
    wire        m13_m_axil_w_ready;
    wire [1:0]  m13_m_axil_b_resp;
    wire        m13_m_axil_b_valid;
    wire        m13_m_axil_b_ready;
    wire [63:0] m13_m_axil_ar_addr;
    wire [2:0]  m13_m_axil_ar_prot;
    wire        m13_m_axil_ar_valid;
    wire        m13_m_axil_ar_ready;
    wire [31:0] m13_m_axil_r_data;
    wire [1:0]  m13_m_axil_r_resp;
    wire        m13_m_axil_r_valid;
    wire        m13_m_axil_r_ready;

    // M16 AXI4-Lite master -> M06 sysdbg slave
    wire [63:0] m16_axi4l_awaddr;
    wire        m16_axi4l_awvalid;
    wire        m16_axi4l_awready;
    wire [31:0] m16_axi4l_wdata;
    wire [3:0]  m16_axi4l_wstrb;
    wire        m16_axi4l_wvalid;
    wire        m16_axi4l_wready;
    wire [1:0]  m16_axi4l_bresp;
    wire        m16_axi4l_bvalid;
    wire        m16_axi4l_bready;
    wire [63:0] m16_axi4l_araddr;
    wire        m16_axi4l_arvalid;
    wire        m16_axi4l_arready;
    wire [31:0] m16_axi4l_rdata;
    wire [1:0]  m16_axi4l_rresp;
    wire        m16_axi4l_rvalid;
    wire        m16_axi4l_rready;

    // M06 downstream master -> M07
    wire [63:0] m06_m_axil_awaddr;
    wire        m06_m_axil_awvalid;
    wire        m06_m_axil_awready;
    wire [31:0] m06_m_axil_wdata;
    wire [3:0]  m06_m_axil_wstrb;
    wire        m06_m_axil_wvalid;
    wire        m06_m_axil_wready;
    wire [1:0]  m06_m_axil_bresp;
    wire        m06_m_axil_bvalid;
    wire        m06_m_axil_bready;
    wire [63:0] m06_m_axil_araddr;
    wire        m06_m_axil_arvalid;
    wire        m06_m_axil_arready;
    wire [31:0] m06_m_axil_rdata;
    wire [1:0]  m06_m_axil_rresp;
    wire        m06_m_axil_rvalid;
    wire        m06_m_axil_rready;
    wire        m06_owner_select;
    wire        m06_quiescent;

    // -----------------------------------------------------------------------
    // M07: axil_ctrl_fabric_1m2s -> M05 and M08 slave ports
    // -----------------------------------------------------------------------
    // M07 slave 0 -> M05
    wire [63:0] m07_m0_axil_awaddr;
    wire        m07_m0_axil_awvalid;
    wire        m07_m0_axil_awready;
    wire [31:0] m07_m0_axil_wdata;
    wire [3:0]  m07_m0_axil_wstrb;
    wire        m07_m0_axil_wvalid;
    wire        m07_m0_axil_wready;
    wire [1:0]  m07_m0_axil_bresp;
    wire        m07_m0_axil_bvalid;
    wire        m07_m0_axil_bready;
    wire [63:0] m07_m0_axil_araddr;
    wire        m07_m0_axil_arvalid;
    wire        m07_m0_axil_arready;
    wire [31:0] m07_m0_axil_rdata;
    wire [1:0]  m07_m0_axil_rresp;
    wire        m07_m0_axil_rvalid;
    wire        m07_m0_axil_rready;

    // M07 slave 1 -> M08 gpgpu_subsystem_wrapper (CSR port)
    wire [63:0] m07_m1_axil_awaddr;
    wire        m07_m1_axil_awvalid;
    wire        m07_m1_axil_awready;
    wire [31:0] m07_m1_axil_wdata;
    wire [3:0]  m07_m1_axil_wstrb;
    wire        m07_m1_axil_wvalid;
    wire        m07_m1_axil_wready;
    wire [1:0]  m07_m1_axil_bresp;
    wire        m07_m1_axil_bvalid;
    wire        m07_m1_axil_bready;
    wire [63:0] m07_m1_axil_araddr;
    wire        m07_m1_axil_arvalid;
    wire        m07_m1_axil_arready;
    wire [31:0] m07_m1_axil_rdata;
    wire [1:0]  m07_m1_axil_rresp;
    wire        m07_m1_axil_rvalid;
    wire        m07_m1_axil_rready;

    // -----------------------------------------------------------------------
    // M08: gpgpu_subsystem_wrapper outputs
    // -----------------------------------------------------------------------
    // M08 AXI4 master -> M09 slave
    wire [7:0]    m08_m_axi_awid;
    wire [63:0]   m08_m_axi_awaddr;
    wire [7:0]    m08_m_axi_awlen;
    wire [2:0]    m08_m_axi_awsize;
    wire [1:0]    m08_m_axi_awburst;
    wire          m08_m_axi_awvalid;
    wire          m08_m_axi_awready;
    wire [1023:0] m08_m_axi_wdata;
    wire [127:0]  m08_m_axi_wstrb;
    wire          m08_m_axi_wlast;
    wire          m08_m_axi_wvalid;
    wire          m08_m_axi_wready;
    wire [7:0]    m08_m_axi_bid;
    wire [1:0]    m08_m_axi_bresp;
    wire          m08_m_axi_bvalid;
    wire          m08_m_axi_bready;
    wire [7:0]    m08_m_axi_arid;
    wire [63:0]   m08_m_axi_araddr;
    wire [7:0]    m08_m_axi_arlen;
    wire [2:0]    m08_m_axi_arsize;
    wire [1:0]    m08_m_axi_arburst;
    wire          m08_m_axi_arvalid;
    wire          m08_m_axi_arready;
    wire [7:0]    m08_m_axi_rid;
    wire [1023:0] m08_m_axi_rdata;
    wire [1:0]    m08_m_axi_rresp;
    wire          m08_m_axi_rlast;
    wire          m08_m_axi_rvalid;
    wire          m08_m_axi_rready;
    wire          m08_ff_valid;
    wire [167:0]  m08_ff_payload;
    wire [63:0]   m08_gpu_inst_cnt;
    wire          m08_gpu_busy;
    wire          m08_icache_invalidate;

    // -----------------------------------------------------------------------
    // M09: gpgpu_mem_cdc_bridge outputs (clk_mem domain)
    // -----------------------------------------------------------------------
    wire [7:0]    m09_m_axi_awid;
    wire [63:0]   m09_m_axi_awaddr;
    wire [7:0]    m09_m_axi_awlen;
    wire [2:0]    m09_m_axi_awsize;
    wire [1:0]    m09_m_axi_awburst;
    wire          m09_m_axi_awvalid;
    wire          m09_m_axi_awready;
    wire [1023:0] m09_m_axi_wdata;
    wire [127:0]  m09_m_axi_wstrb;
    wire          m09_m_axi_wlast;
    wire          m09_m_axi_wvalid;
    wire          m09_m_axi_wready;
    wire [7:0]    m09_m_axi_bid;
    wire [1:0]    m09_m_axi_bresp;
    wire          m09_m_axi_bvalid;
    wire          m09_m_axi_bready;
    wire [7:0]    m09_m_axi_arid;
    wire [63:0]   m09_m_axi_araddr;
    wire [7:0]    m09_m_axi_arlen;
    wire [2:0]    m09_m_axi_arsize;
    wire [1:0]    m09_m_axi_arburst;
    wire          m09_m_axi_arvalid;
    wire          m09_m_axi_arready;
    wire [7:0]    m09_m_axi_rid;
    wire [1023:0] m09_m_axi_rdata;
    wire [1:0]    m09_m_axi_rresp;
    wire          m09_m_axi_rlast;
    wire          m09_m_axi_rvalid;
    wire          m09_m_axi_rready;
    wire [7:0]    m09_epoch_id;

    // -----------------------------------------------------------------------
    // M11: hipi_endpoint outputs
    // -----------------------------------------------------------------------
    // packed AXI4 mem bus to M12 (clk_hipi)
    wire [125:0]  m11_m_axi_mem_aw;
    wire          m11_m_axi_mem_aw_valid;
    wire          m11_m_axi_mem_aw_ready;
    wire [1177:0] m11_m_axi_mem_w;
    wire          m11_m_axi_mem_w_valid;
    wire          m11_m_axi_mem_w_ready;
    wire [34:0]   m11_m_axi_mem_b;
    wire          m11_m_axi_mem_b_valid;
    wire          m11_m_axi_mem_b_ready;
    wire [125:0]  m11_m_axi_mem_ar;
    wire          m11_m_axi_mem_ar_valid;
    wire          m11_m_axi_mem_ar_ready;
    wire [1059:0] m11_m_axi_mem_r;
    wire          m11_m_axi_mem_r_valid;
    wire          m11_m_axi_mem_r_ready;
    // packed AXI4-Lite ctrl bus to M13 (clk_hipi)
    wire [66:0]   m11_m_axil_ctrl_aw;
    wire          m11_m_axil_ctrl_aw_valid;
    wire          m11_m_axil_ctrl_aw_ready;
    wire [35:0]   m11_m_axil_ctrl_w;
    wire          m11_m_axil_ctrl_w_valid;
    wire          m11_m_axil_ctrl_w_ready;
    wire [1:0]    m11_m_axil_ctrl_b;
    wire          m11_m_axil_ctrl_b_valid;
    wire          m11_m_axil_ctrl_b_ready;
    wire [66:0]   m11_m_axil_ctrl_ar;
    wire          m11_m_axil_ctrl_ar_valid;
    wire          m11_m_axil_ctrl_ar_ready;
    wire [33:0]   m11_m_axil_ctrl_r;
    wire          m11_m_axil_ctrl_r_valid;
    wire          m11_m_axil_ctrl_r_ready;
    // M11 first-fault (leg 4: HIPI endpoint, clk_hipi)
    wire [167:0]  m11_ff_payload;
    wire          m11_ff_valid;
    wire          m11_ff_ack;
    wire [3:0]    m11_link_state;
    wire [63:0]   m11_link_status_snapshot;
    wire          m11_fail_closed;

    assign u_hipi_endpoint_link_state = m11_link_state;

    // -----------------------------------------------------------------------
    // M12: hipi_mem_cdc_bridge outputs
    // -----------------------------------------------------------------------
    // packed AXI4 master -> M10 m1 (clk_mem domain)
    wire [125:0]  m12_m_axi_aw;
    wire          m12_m_axi_aw_valid;
    wire          m12_m_axi_aw_ready;
    wire [1177:0] m12_m_axi_w;
    wire          m12_m_axi_w_valid;
    wire          m12_m_axi_w_ready;
    wire [34:0]   m12_m_axi_b;
    wire          m12_m_axi_b_valid;
    wire          m12_m_axi_b_ready;
    wire [125:0]  m12_m_axi_ar;
    wire          m12_m_axi_ar_valid;
    wire          m12_m_axi_ar_ready;
    wire [1059:0] m12_m_axi_r;
    wire          m12_m_axi_r_valid;
    wire          m12_m_axi_r_ready;
    // M12 first-fault (leg 3: HIPI mem CDC, clk_hipi)
    wire [167:0]  m12_ff_payload;
    wire          m12_ff_valid;
    wire          m12_ff_ack;

    // -----------------------------------------------------------------------
    // M13: hipi_ctrl_cdc_bridge first-fault (leg 5: HIPI ctrl CDC, clk_hipi)
    // -----------------------------------------------------------------------
    wire [167:0]  m13_ff_payload;

    // -----------------------------------------------------------------------
    // M10: axi_mem_fabric_2m1s -> M14 slave 0 ports
    // -----------------------------------------------------------------------
    // Unpack M12 packed bus -> M10 m1 flat ports
    // AW packed 126-bit layout (same as M09 packing):
    //   [84:77]=id[7:0], [76:13]=addr[63:0], [12:5]=len[7:0], [4:2]=size[2:0], [1:0]=burst[1:0]
    // W packed 1178-bit: [1177:1153]=25pad, [1152]=last, [1151:1024]=strb[127:0], [1023:0]=data
    // B packed 35-bit:   [34:10]=25pad, [9:2]=id[7:0], [1:0]=resp[1:0]
    // AR: same as AW
    // R packed 1060-bit: [1059:1035]=25pad, [1034]=last, [1033:1032]=resp, [1031:8]=data[1023:0], [7:0]=id
    wire          m10_m1_awvalid;
    wire          m10_m1_awready;
    wire [63:0]   m10_m1_awaddr;
    wire [7:0]    m10_m1_awid;
    wire [3:0]    m10_m1_awlen;    // M10 expects 4-bit; take [3:0] of 8-bit len
    wire [2:0]    m10_m1_awsize;
    wire [1:0]    m10_m1_awburst;
    wire [3:0]    m10_m1_awcache  = 4'b0011; // normal non-cacheable bufferable (HIPI default)
    wire [2:0]    m10_m1_awprot   = 3'b010;  // non-secure, unprivileged, data
    wire          m10_m1_wvalid;
    wire          m10_m1_wready;
    wire [1023:0] m10_m1_wdata;
    wire [127:0]  m10_m1_wstrb;
    wire          m10_m1_wlast;
    wire          m10_m1_bvalid;
    wire          m10_m1_bready;
    wire [7:0]    m10_m1_bid;
    wire [1:0]    m10_m1_bresp;
    wire          m10_m1_arvalid;
    wire          m10_m1_arready;
    wire [63:0]   m10_m1_araddr;
    wire [7:0]    m10_m1_arid;
    wire [3:0]    m10_m1_arlen;
    wire [2:0]    m10_m1_arsize;
    wire [1:0]    m10_m1_arburst;
    wire [3:0]    m10_m1_arcache  = 4'b0011;
    wire [2:0]    m10_m1_arprot   = 3'b010;
    wire          m10_m1_rvalid;
    wire          m10_m1_rready;
    wire [7:0]    m10_m1_rid;
    wire [1023:0] m10_m1_rdata;
    wire [1:0]    m10_m1_rresp;
    wire          m10_m1_rlast;

    // Unpack M12 packed buses into M10 m1 flat ports
    assign m10_m1_awvalid = m12_m_axi_aw_valid;
    assign m12_m_axi_aw_ready = m10_m1_awready;
    assign m10_m1_awid    = m12_m_axi_aw[84:77];
    assign m10_m1_awaddr  = m12_m_axi_aw[76:13];
    assign m10_m1_awlen   = m12_m_axi_aw[12:9];   // [12:5]=len8, take [3:0]=bits[12:9]
    assign m10_m1_awsize  = m12_m_axi_aw[4:2];
    assign m10_m1_awburst = m12_m_axi_aw[1:0];

    assign m10_m1_wvalid  = m12_m_axi_w_valid;
    assign m12_m_axi_w_ready = m10_m1_wready;
    assign m10_m1_wdata   = m12_m_axi_w[1023:0];
    assign m10_m1_wstrb   = m12_m_axi_w[1151:1024];
    assign m10_m1_wlast   = m12_m_axi_w[1152];

    // B: M10 -> M12 (pack M10 m1_b into 35-bit for M12 input)
    assign m12_m_axi_b_valid = m10_m1_bvalid;
    assign m10_m1_bready  = m12_m_axi_b_ready;
    assign m12_m_axi_b    = {{25{1'b0}}, m10_m1_bid, m10_m1_bresp};

    assign m10_m1_arvalid = m12_m_axi_ar_valid;
    assign m12_m_axi_ar_ready = m10_m1_arready;
    assign m10_m1_arid    = m12_m_axi_ar[84:77];
    assign m10_m1_araddr  = m12_m_axi_ar[76:13];
    assign m10_m1_arlen   = m12_m_axi_ar[12:9];
    assign m10_m1_arsize  = m12_m_axi_ar[4:2];
    assign m10_m1_arburst = m12_m_axi_ar[1:0];

    // R: M10 -> M12 (pack M10 m1_r into 1060-bit for M12 input)
    assign m12_m_axi_r_valid = m10_m1_rvalid;
    assign m10_m1_rready  = m12_m_axi_r_ready;
    assign m12_m_axi_r    = {{25{1'b0}}, m10_m1_rlast, m10_m1_rresp, m10_m1_rdata, m10_m1_rid};

    // -----------------------------------------------------------------------
    // M10 -> M14: s0 ports
    // -----------------------------------------------------------------------
    wire          m10_s0_awvalid;
    wire          m10_s0_awready;
    wire [63:0]   m10_s0_awaddr;
    wire [7:0]    m10_s0_awid;
    wire [3:0]    m10_s0_awlen;
    wire [2:0]    m10_s0_awsize;
    wire [1:0]    m10_s0_awburst;
    wire [3:0]    m10_s0_awcache;
    wire [2:0]    m10_s0_awprot;
    wire          m10_s0_wvalid;
    wire          m10_s0_wready;
    wire [1023:0] m10_s0_wdata;
    wire [127:0]  m10_s0_wstrb;
    wire          m10_s0_wlast;
    wire          m10_s0_bvalid;
    wire          m10_s0_bready;
    wire [7:0]    m10_s0_bid;
    wire [1:0]    m10_s0_bresp;
    wire          m10_s0_arvalid;
    wire          m10_s0_arready;
    wire [63:0]   m10_s0_araddr;
    wire [7:0]    m10_s0_arid;
    wire [3:0]    m10_s0_arlen;
    wire [2:0]    m10_s0_arsize;
    wire [1:0]    m10_s0_arburst;
    wire [3:0]    m10_s0_arcache;
    wire [2:0]    m10_s0_arprot;
    wire          m10_s0_rvalid;
    wire          m10_s0_rready;
    wire [7:0]    m10_s0_rid;
    wire [1023:0] m10_s0_rdata;
    wire [1:0]    m10_s0_rresp;
    wire          m10_s0_rlast;

    // -----------------------------------------------------------------------
    // M14: dram_stack_controller outputs
    // -----------------------------------------------------------------------
    // TSV to M15
    wire        m14_tsv_cmd_valid;
    wire        m14_tsv_cmd_ready;
    wire [3:0]  m14_tsv_cmd_op;
    wire [1:0]  m14_tsv_cmd_layer;
    wire        m14_tsv_cmd_group;
    wire [9:0]  m14_tsv_cmd_row;
    wire [9:0]  m14_tsv_cmd_column;
    wire [7:0]  m14_tsv_cmd_bank_en;
    wire [7:0]  m14_tsv_cmd_tag;
    wire [3:0]  m14_tsv_cmd_epoch;
    wire [1023:0] m14_tsv_wdata;
    wire [127:0]  m14_tsv_wmask;
    wire [70:0]   m14_tsv_wcheck;
    // TSV from M15
    wire [1023:0] m14_tsv_rdata;
    wire [70:0]   m14_tsv_rcheck;
    wire          m14_tsv_rvalid;
    wire [7:0]    m14_tsv_rtag;
    wire          m14_tsv_status_valid;
    wire [7:0]    m14_tsv_status;
    // M14 status
    wire          m14_temp_warn;
    wire          m14_temp_crit;
    wire          m14_init_done;
    wire          m14_fault_irq;
    wire [127:0]  m14_ff_snapshot;

    // =========================================================================
    // first_fault_event producer bundles (RTL-C-0023 — 14 producers, 7 legs)
    // Authority: mas/interfaces/first_fault_event.yaml
    // Each producer exposes 7 hold-until-ack ports:
    //   valid_o, code_o[7:0], reqid_o[7:0], addr_o[63:0], syndrome_o[31:0],
    //   event_epoch_o[15:0], ack_i
    // The M01 inline m01_first_fault_aggregator assembles the 168-bit envelope
    // per producer, runs per-leg priority merge in each source clock domain,
    // crosses the 5 cross-domain legs through named cbb_req_ack_sync #(168,2)
    // instances, then runs a 3-tier priority arbiter in clk_sys before
    // stale-epoch-drop, fill-ownership, and the 168->152 strip into M05.
    // =========================================================================
    // LEG_CLK — M02 clock_reset_manager (clk_sys ref->clk_sys via u_ff_sync_clk)
    wire        m02_ff_valid;
    wire [7:0]  m02_ff_code;
    wire [7:0]  m02_ff_reqid;
    wire [63:0] m02_ff_addr;
    wire [31:0] m02_ff_syndrome;
    wire [15:0] m02_ff_event_epoch;
    wire        m02_ff_ack;
    wire [7:0]  m02_reset_cause_o;       // M02 fill_ownership tap (alias of reset_cause)
    // LEG_CTRL — M06 ctrl_ingress_mux (clk_sys same-domain)
    wire        m06_ff_valid;
    wire [7:0]  m06_ff_code;
    wire [7:0]  m06_ff_reqid;
    wire [63:0] m06_ff_addr;
    wire [31:0] m06_ff_syndrome;
    wire [15:0] m06_ff_event_epoch;
    wire        m06_ff_ack;
    // LEG_CTRL — M07 axil_ctrl_fabric_1m2s (clk_sys same-domain)
    wire        m07_ff_valid;
    wire [7:0]  m07_ff_code;
    wire [7:0]  m07_ff_reqid;
    wire [63:0] m07_ff_addr;
    wire [31:0] m07_ff_syndrome;
    wire [15:0] m07_ff_event_epoch;
    wire        m07_ff_ack;
    // LEG_CTRL — M16 jtag_tap_debug_gateway (clk_sys same-domain)
    wire        m16_ff_valid;
    wire [7:0]  m16_ff_code;
    wire [7:0]  m16_ff_reqid;
    wire [63:0] m16_ff_addr;
    wire [31:0] m16_ff_syndrome;
    wire [15:0] m16_ff_event_epoch;
    wire        m16_ff_ack;
    // LEG_GPGPU — M08 gpgpu_subsystem_wrapper (clk_gpgpu via u_ff_cdc_gpgpu)
    wire        m08_ff_ack;              // drives M08.m08_first_fault_evt_ack_i
    wire [31:0] m08_launch_sequence_snapshot;  // M08 self-tap (M01 drives input)
    // LEG_GPGPU — M09 gpgpu-side (clk_gpgpu via u_ff_cdc_gpgpu)
    wire        m09_ff_valid_gpgpu;
    wire [7:0]  m09_ff_code_gpgpu;
    wire [7:0]  m09_ff_reqid_gpgpu;
    wire [63:0] m09_ff_addr_gpgpu;
    wire [31:0] m09_ff_syndrome_gpgpu;
    wire [15:0] m09_ff_event_epoch_gpgpu;
    wire        m09_ff_ack_gpgpu;
    // LEG_MEM — M09 mem-side (clk_mem via u_ff_cdc_mem)
    wire        m09_ff_valid_mem;
    wire [7:0]  m09_ff_code_mem;
    wire [7:0]  m09_ff_reqid_mem;
    wire [63:0] m09_ff_addr_mem;
    wire [31:0] m09_ff_syndrome_mem;
    wire [15:0] m09_ff_event_epoch_mem;
    wire        m09_ff_ack_mem;
    // LEG_MEM — M10 axi_mem_fabric_2m1s (clk_mem via u_ff_cdc_mem)
    wire        m10_ff_valid;
    wire [7:0]  m10_ff_code;
    wire [7:0]  m10_ff_reqid;
    wire [63:0] m10_ff_addr;
    wire [31:0] m10_ff_syndrome;
    wire [15:0] m10_ff_event_epoch;
    wire        m10_ff_ack;
    // LEG_MEM — M14 dram_stack_controller (clk_mem via u_ff_cdc_mem)
    wire        m14_ff_valid;
    wire [7:0]  m14_ff_code;
    wire [7:0]  m14_ff_reqid;
    wire [63:0] m14_ff_addr;
    wire [31:0] m14_ff_syndrome;
    wire [15:0] m14_ff_event_epoch;
    wire        m14_ff_ack;
    // LEG_DFT — M17 dft_scan_mbist_controller (scan_clk_functional via u_ff_cdc_dft)
    wire        m17_ff_valid;
    wire [7:0]  m17_ff_code;
    wire [7:0]  m17_ff_reqid;
    wire [63:0] m17_ff_addr;
    wire [31:0] m17_ff_syndrome;
    wire [15:0] m17_ff_event_epoch;
    wire        m17_ff_ack;
    // LEG_DFT — M18 multidie_stack_test_wrapper (scan_clk_functional via u_ff_cdc_dft)
    wire        m18_ff_valid;
    wire [7:0]  m18_ff_code;
    wire [7:0]  m18_ff_reqid;
    wire [63:0] m18_ff_addr;
    wire [31:0] m18_ff_syndrome;
    wire [15:0] m18_ff_event_epoch;
    wire        m18_ff_ack;
    // Functional scan clock for DFT-first-fault source domain (same as M17.scan_clk = tck
    // per OI-DFT-001; we tap tck directly as scan_clk_functional for the DFT CDC CBBs).
    wire        scan_clk_functional = tck;

    // -----------------------------------------------------------------------
    // M16: jtag_tap_debug_gateway outputs
    // -----------------------------------------------------------------------
    wire        m16_instrument_tdr_out;
    wire        m16_instrument_sel;

    // -----------------------------------------------------------------------
    // M17: dft_scan_mbist_controller outputs
    // -----------------------------------------------------------------------
    wire        m17_instrument_tdr_out;
    wire        m17_instrument_sel;
    wire        m17_test_mode_active;
    wire        m17_functional_clamp;
    wire        m17_occ_clk_sys_bypass;
    wire        m17_occ_clk_gpgpu_bypass;
    wire        m17_occ_clk_mem_bypass;
    wire        m17_occ_clk_hipi_bypass;
    wire [3:0]  m17_occ_capture_pulse;
    wire        m17_quiesce_done;
    wire [7:0]  m17_test_epoch;
    wire        m17_test_fault_sticky;
    // DFT scan/MBIST — localparam-based widths, tie scan chains at 1-in/1-out
    wire [7:0]  m17_scan_out;   // SCAN_OUT_WIDTH=8 (default)
    wire [7:0]  m17_mbist_done;
    wire [7:0]  m17_mbist_fail;
    wire [7:0]  m17_mbist_multiple_fail;
    wire [31:0] m17_mbist_ff_addr;
    wire [7:0]  m17_mbist_ff_data;

    // -----------------------------------------------------------------------
    // M18: multidie_stack_test_wrapper outputs
    // -----------------------------------------------------------------------
    wire        m18_stack_tdo;
    wire        m18_stack_tdo_oe;
    wire        m18_tsv_loopback_result;
    wire        m18_tsv_stuck_at_detected;
    wire        m18_stack_test_active;
    wire [3:0]  m18_stack_test_epoch;

    // -----------------------------------------------------------------------
    // Epoch broadcast sync (clk_hipi domain)
    // -----------------------------------------------------------------------
    // Sync epoch_broadcast[15:0] from clk_sys to clk_hipi (2-FF)
    reg [15:0] epoch_hipi_sync0, epoch_hipi_sync1;
    always_ff @(posedge clk_hipi or negedge rst_hipi_n) begin
        if (!rst_hipi_n) begin
            epoch_hipi_sync0 <= 16'd0;
            epoch_hipi_sync1 <= 16'd0;
        end else begin
            epoch_hipi_sync0 <= epoch_broadcast;
            epoch_hipi_sync1 <= epoch_hipi_sync0;
        end
    end
    wire [15:0] epoch_broadcast_hipi = epoch_hipi_sync1;

    // -----------------------------------------------------------------------
    // M13 AXI4-Lite slave (clk_hipi): unpack M11 packed ctrl bus
    // M11 m_axil_ctrl_aw[66:0]: [66:3]=addr[63:0]+pad3, [2:0]=prot[2:0]
    // (Layout: 67 bits = 64 addr + 3 prot)
    // -----------------------------------------------------------------------
    wire [63:0] m13_s_axil_aw_addr   = m11_m_axil_ctrl_aw[66:3];
    wire [2:0]  m13_s_axil_aw_prot   = m11_m_axil_ctrl_aw[2:0];
    wire        m13_s_axil_aw_valid  = m11_m_axil_ctrl_aw_valid;
    wire        m13_s_axil_aw_ready;
    assign m11_m_axil_ctrl_aw_ready  = m13_s_axil_aw_ready;

    // W: m_axil_ctrl_w[35:0] = data[31:0]+strb[3:0] → [35:4]=data, [3:0]=strb
    wire [31:0] m13_s_axil_w_data    = m11_m_axil_ctrl_w[35:4];
    wire [3:0]  m13_s_axil_w_strb    = m11_m_axil_ctrl_w[3:0];
    wire        m13_s_axil_w_valid   = m11_m_axil_ctrl_w_valid;
    wire        m13_s_axil_w_ready;
    assign m11_m_axil_ctrl_w_ready   = m13_s_axil_w_ready;

    // B: m_axil_ctrl_b[1:0] = resp[1:0]
    wire [1:0]  m13_s_axil_b_resp;
    wire        m13_s_axil_b_valid;
    wire        m13_s_axil_b_ready  = m11_m_axil_ctrl_b_ready;
    assign m11_m_axil_ctrl_b        = m13_s_axil_b_resp;
    assign m11_m_axil_ctrl_b_valid  = m13_s_axil_b_valid;

    // AR: same packing as AW
    wire [63:0] m13_s_axil_ar_addr   = m11_m_axil_ctrl_ar[66:3];
    wire [2:0]  m13_s_axil_ar_prot   = m11_m_axil_ctrl_ar[2:0];
    wire        m13_s_axil_ar_valid  = m11_m_axil_ctrl_ar_valid;
    wire        m13_s_axil_ar_ready;
    assign m11_m_axil_ctrl_ar_ready  = m13_s_axil_ar_ready;

    // R: m_axil_ctrl_r[33:0] = data[31:0]+resp[1:0] → [33:2]=data, [1:0]=resp
    wire [31:0] m13_s_axil_r_data;
    wire [1:0]  m13_s_axil_r_resp;
    wire        m13_s_axil_r_valid;
    wire        m13_s_axil_r_ready  = m11_m_axil_ctrl_r_ready;
    assign m11_m_axil_ctrl_r        = {m13_s_axil_r_data, m13_s_axil_r_resp};
    assign m11_m_axil_ctrl_r_valid  = m13_s_axil_r_valid;

    // -----------------------------------------------------------------------
    // M13 link event / status connections (M13 uses clk_sys outputs)
    // -----------------------------------------------------------------------
    wire [7:0]  m13_link_event_i    = 8'h00;  // no upstream link events from M11 at this time
    wire [7:0]  m13_link_event_o;
    wire [63:0] m13_link_status_snapshot_i = m11_link_status_snapshot;
    wire [63:0] m13_link_status_snapshot_o;

    // -----------------------------------------------------------------------
    // M09 epoch control: gpgpu_scoped_reset from M03 (sync to clk_gpgpu)
    // -----------------------------------------------------------------------
    reg [1:0] epoch_reset_gpgpu_sync;
    always_ff @(posedge clk_gpgpu or negedge rst_gpgpu_n) begin
        if (!rst_gpgpu_n) epoch_reset_gpgpu_sync <= 2'b00;
        else epoch_reset_gpgpu_sync <= {epoch_reset_gpgpu_sync[0], gpgpu_scoped_reset_req};
    end
    wire m09_epoch_reset = epoch_reset_gpgpu_sync[1];

    // -----------------------------------------------------------------------
    // M08 CSR address truncation: M08 s_axil_awaddr is 12-bit
    // M07 m1 output is 64-bit; take [11:0]
    // -----------------------------------------------------------------------
    wire [11:0] m08_s_axil_awaddr = m07_m1_axil_awaddr[11:0];
    wire [11:0] m08_s_axil_araddr = m07_m1_axil_araddr[11:0];

    // -----------------------------------------------------------------------
    // M14 <-> M10: AXI4 s0 port wiring
    // M14 uses "axi_" prefix for its slave port, M10 uses "s0_" prefix
    // -----------------------------------------------------------------------
    // (direct assignment net aliases handled in module instantiations below)

    // =========================================================================
    // Inline m01_first_fault_aggregator (RTL-C-0023 — authoritative rewrite)
    //   Authority: mas/interfaces/first_fault_event.yaml
    //   14 producers, 7 legs, 168-bit envelope, first-event-wins sticky,
    //   hold-until-ack, 3-tier priority (category > leg_tiebreak > member_order),
    //   stale-epoch-drop, fill-ownership (reset_cause<-M02, launch_sequence<-M08),
    //   168->152 strip into M05 mailbox.
    //
    //   Per-leg membership and source clock domain (member_order in parens):
    //     LEG_SEC   (clk_sys):               M04
    //     LEG_CTRL  (clk_sys):               M06 > M07 > M16 > M13
    //     LEG_GPGPU (clk_gpgpu):             M08 > M09_gpgpu
    //     LEG_MEM   (clk_mem):               M14 > M10 > M09_mem > M12_mem
    //     LEG_HIPI  (clk_hipi):              M11 > M12_hipi
    //     LEG_CLK   (ref_clk_i -> clk_sys):  M02
    //     LEG_DFT   (scan_clk_functional):   M17 > M18
    //
    //   Five named CDC CBB instances carry the cross-domain legs into clk_sys:
    //     u_ff_cdc_gpgpu, u_ff_cdc_mem, u_ff_cdc_hipi, u_ff_cdc_dft, u_ff_sync_clk
    //   LEG_SEC and LEG_CTRL are clk_sys-native (no CDC). M03 still sources its
    //   legacy 168-bit m03_ff_payload (epoch-nonzero trigger) into LEG_CTRL as
    //   the lowest-priority LEG_CTRL member (kept for backwards compatibility;
    //   it is NOT in the YAML producer_legs list but remains wired to avoid
    //   orphaning the M03 first-faultEvt_payload_o producer port).
    // =========================================================================

    // -------------------------------------------------------------------------
    // Step 1: Per-producer 168-bit envelope assembly (canonical layout):
    //   { event_epoch[167:152], launch_sequence[151:120],
    //     fault_code[119:112], requester_id[111:104], address[103:40],
    //     syndrome[39:8], reset_cause[7:0] }
    // Launch_sequence + reset_cause left 0 here (M01 fills at aggregation time).
    // -------------------------------------------------------------------------
    // LEG_CLK
    wire [167:0] m02_ff_env = {m02_ff_event_epoch, 32'd0, m02_ff_code,
                               m02_ff_reqid, m02_ff_addr, m02_ff_syndrome, 8'h00};
    // LEG_SEC: M04 provides the full 168-bit bundle directly (see leg_sec_env).
    // LEG_CTRL (clk_sys)
    wire [167:0] m06_ff_env = {m06_ff_event_epoch, 32'd0, m06_ff_code,
                               m06_ff_reqid, m06_ff_addr, m06_ff_syndrome, 8'h00};
    wire [167:0] m07_ff_env = {m07_ff_event_epoch, 32'd0, m07_ff_code,
                               m07_ff_reqid, m07_ff_addr, m07_ff_syndrome, 8'h00};
    wire [167:0] m16_ff_env = {m16_ff_event_epoch, 32'd0, m16_ff_code,
                               m16_ff_reqid, m16_ff_addr, m16_ff_syndrome, 8'h00};
    // LEG_GPGPU (clk_gpgpu)
    wire [167:0] m08_ff_env = m08_ff_payload;       // M08 provides full 168-bit bundle directly
    wire [167:0] m09_ff_env_gpgpu = {m09_ff_event_epoch_gpgpu, 32'd0, m09_ff_code_gpgpu,
                                     m09_ff_reqid_gpgpu, m09_ff_addr_gpgpu,
                                     m09_ff_syndrome_gpgpu, 8'h00};
    // LEG_MEM (clk_mem)
    wire [167:0] m14_ff_env = {m14_ff_event_epoch, 32'd0, m14_ff_code,
                               m14_ff_reqid, m14_ff_addr, m14_ff_syndrome, 8'h00};
    wire [167:0] m10_ff_env = {m10_ff_event_epoch, 32'd0, m10_ff_code,
                               m10_ff_reqid, m10_ff_addr, m10_ff_syndrome, 8'h00};
    wire [167:0] m09_ff_env_mem = {m09_ff_event_epoch_mem, 32'd0, m09_ff_code_mem,
                                   m09_ff_reqid_mem, m09_ff_addr_mem,
                                   m09_ff_syndrome_mem, 8'h00};
    wire [167:0] m12_ff_env_mem = m12_ff_payload;  // M12 mem-side uses its 168-bit payload_o
    // LEG_HIPI (clk_hipi) — M11 and M12_hipi both already provide 168-bit bundles
    // LEG_DFT (scan_clk_functional)
    wire [167:0] m17_ff_env = {m17_ff_event_epoch, 32'd0, m17_ff_code,
                               m17_ff_reqid, m17_ff_addr, m17_ff_syndrome, 8'h00};
    wire [167:0] m18_ff_env = {m18_ff_event_epoch, 32'd0, m18_ff_code,
                               m18_ff_reqid, m18_ff_addr, m18_ff_syndrome, 8'h00};

    // -------------------------------------------------------------------------
    // Step 2: Per-leg N->1 priority-merge sub-aggregators in each SOURCE clock
    // domain. Each sub-aggregator produces one leg-valid + leg-envelope and a
    // per-member ack mux (selected_source_only_ack: only the winner is acked).
    //
    // LEG_SEC: single-member (M04). No merge required.
    // -------------------------------------------------------------------------
    // Per-leg ack wires from the first-fault arbiter (Step 4 below). Declared
    // here as forward declarations because per-leg consumers below reference
    // them under `default_nettype none`; they are assigned in Step 4.
    wire ff_sec_ack;
    wire ff_mem_ack;
    wire ff_gpgpu_ack;
    wire ff_hipi_ack;
    wire ff_ctrl_ack;
    wire ff_clk_ack;
    wire ff_dft_ack;
    wire        leg_sec_valid = m04_ff_valid;
    wire [167:0] leg_sec_env  = m04_ff_payload;  // real 168-bit envelope (like M03's m03_ff_env)
    assign m04_ff_ack = ff_sec_ack;

    // -------------------------------------------------------------------------
    // LEG_CTRL (clk_sys): M06 > M07 > M16 > M13. M13 currently provides only
    // a 168-bit payload with no per-field valid_o; we derive its valid from
    // the epoch-nonzero convention used by the existing M13 first-fault stub.
    // M03 legacy m03_ff_payload is wired as an additional LEG_CTRL source at
    // LOWEST priority to keep M03.first_fault_evt_payload_o consumed.
    // -------------------------------------------------------------------------
    wire m13_ff_valid = (m13_ff_payload[167:152] != 16'd0);
    wire m03_ff_valid = (m03_ff_payload[167:152] != 16'd0);
    wire [167:0] m13_ff_env = m13_ff_payload;
    wire [167:0] m03_ff_env = m03_ff_payload;

    // 5-way priority-encoded selector (member_order: M06>M07>M16>M13>M03legacy)
    wire [2:0] leg_ctrl_sel = m06_ff_valid    ? 3'd0 :
                              m07_ff_valid    ? 3'd1 :
                              m16_ff_valid    ? 3'd2 :
                              m13_ff_valid    ? 3'd3 :
                              m03_ff_valid    ? 3'd4 : 3'd7;
    wire        leg_ctrl_valid = (leg_ctrl_sel != 3'd7);
    wire [167:0] leg_ctrl_env  = (leg_ctrl_sel == 3'd0) ? m06_ff_env :
                                 (leg_ctrl_sel == 3'd1) ? m07_ff_env :
                                 (leg_ctrl_sel == 3'd2) ? m16_ff_env :
                                 (leg_ctrl_sel == 3'd3) ? m13_ff_env :
                                                          m03_ff_env;
    assign m06_ff_ack = (leg_ctrl_sel == 3'd0) ? ff_ctrl_ack : 1'b0;
    assign m07_ff_ack = (leg_ctrl_sel == 3'd1) ? ff_ctrl_ack : 1'b0;
    assign m16_ff_ack = (leg_ctrl_sel == 3'd2) ? ff_ctrl_ack : 1'b0;
    // M13/M03 legacy producers have no ack port (hold-until-ack not modeled);
    // they self-clear via snapshot_request (ff_agg_clear) routing below.

    // -------------------------------------------------------------------------
    // LEG_GPGPU (clk_gpgpu): M08 > M09_gpgpu. Sub-aggregator in clk_gpgpu.
    // -------------------------------------------------------------------------
    wire        leg_gpgpu_src_valid;
    wire [167:0] leg_gpgpu_src_env;
    wire        leg_gpgpu_src_ack_dst;   // dst-side (clk_sys) ack routed back via CDC
    wire        leg_gpgpu_src_ack;       // src-side (clk_gpgpu) ack pulse from CDC
    wire        leg_gpgpu_dst_valid;
    wire [167:0] leg_gpgpu_dst_env;
    wire        leg_gpgpu_dst_ack;       // clk_sys-side ack driven by aggregator
    wire        m08_src_valid = m08_ff_valid;
    wire        m09_src_valid_gpgpu = m09_ff_valid_gpgpu;
    // 2-way priority (M08>M09_gpgpu)
    assign leg_gpgpu_src_valid = m08_src_valid | m09_src_valid_gpgpu;
    assign leg_gpgpu_src_env   = m08_src_valid ? m08_ff_env : m09_ff_env_gpgpu;
    // Per-producer ack in source domain (selected-source-only-ack)
    assign m08_ff_ack         = (m08_src_valid) ? leg_gpgpu_src_ack : 1'b0;
    assign m09_ff_ack_gpgpu   = (!m08_src_valid && m09_src_valid_gpgpu) ? leg_gpgpu_src_ack : 1'b0;
    // dst-side ack goes to CDC; CDC returns src_ack pulse to winner
    assign leg_gpgpu_dst_ack  = ff_gpgpu_ack;

    cbb_req_ack_sync #(.WIDTH(168), .SYNC_STAGES(2)) u_ff_cdc_gpgpu (
        .src_clk   (clk_gpgpu),  .src_rst_n (rst_gpgpu_n),
        .src_valid (leg_gpgpu_src_valid), .src_data (leg_gpgpu_src_env),
        .src_ack   (leg_gpgpu_src_ack),
        .dst_clk   (clk_sys),    .dst_rst_n (rst_sys_n),
        .dst_valid (leg_gpgpu_dst_valid), .dst_data (leg_gpgpu_dst_env),
        .dst_ack   (leg_gpgpu_dst_ack)
    );

    // -------------------------------------------------------------------------
    // LEG_MEM (clk_mem): M14 > M10 > M09_mem > M12_mem. Sub-aggregator in clk_mem.
    // M12 mem-side currently emits through m12_ff_payload/m12_ff_valid (clk_hipi);
    // per first_fault_event.yaml M12 is dual-domain. The mem-side m12 bundle is
    // represented by the same m12_ff_* wires here (M12 currently sources only
    // one bundle; the dual-domain split is a producer-side item — we route the
    // existing bundle through the clk_mem CDC at lowest LEG_MEM priority).
    // -------------------------------------------------------------------------
    wire        leg_mem_src_valid;
    wire [167:0] leg_mem_src_env;
    wire        leg_mem_src_ack;
    wire        leg_mem_dst_valid;
    wire [167:0] leg_mem_dst_env;
    wire        leg_mem_dst_ack;
    wire        m14_src_valid = m14_ff_valid;
    wire        m10_src_valid = m10_ff_valid;
    wire        m09_src_valid_mem = m09_ff_valid_mem;
    wire        m12_src_valid_mem = m12_ff_valid;     // M12 dual-domain mem-side (currently shared bundle)
    // 4-way priority (M14>M10>M09_mem>M12_mem)
    assign leg_mem_src_valid = m14_src_valid | m10_src_valid |
                               m09_src_valid_mem | m12_src_valid_mem;
    assign leg_mem_src_env   = m14_src_valid       ? m14_ff_env :
                               m10_src_valid       ? m10_ff_env :
                               m09_src_valid_mem   ? m09_ff_env_mem :
                                                     m12_ff_env_mem;
    assign m14_ff_ack     = (m14_src_valid)                       ? leg_mem_src_ack : 1'b0;
    assign m10_ff_ack     = (!m14_src_valid && m10_src_valid)     ? leg_mem_src_ack : 1'b0;
    assign m09_ff_ack_mem = (!m14_src_valid && !m10_src_valid && m09_src_valid_mem)
                                                              ? leg_mem_src_ack : 1'b0;
    assign m12_ff_ack     = (!m14_src_valid && !m10_src_valid && !m09_src_valid_mem && m12_src_valid_mem)
                                                              ? leg_mem_src_ack : 1'b0;
    assign leg_mem_dst_ack = ff_mem_ack;

    cbb_req_ack_sync #(.WIDTH(168), .SYNC_STAGES(2)) u_ff_cdc_mem (
        .src_clk   (clk_mem),    .src_rst_n (rst_mem_n),
        .src_valid (leg_mem_src_valid), .src_data (leg_mem_src_env),
        .src_ack   (leg_mem_src_ack),
        .dst_clk   (clk_sys),    .dst_rst_n (rst_sys_n),
        .dst_valid (leg_mem_dst_valid), .dst_data (leg_mem_dst_env),
        .dst_ack   (leg_mem_dst_ack)
    );

    // -------------------------------------------------------------------------
    // LEG_HIPI (clk_hipi): M11 > M12_hipi. Sub-aggregator in clk_hipi.
    // NOTE: this CDC path currently also carries the M12 mem-side bundle (the
    // producer exposes only one 168-bit output). The mem-side M12 priority is
    // therefore duplicated on both LEG_MEM and LEG_HIPI; producer-side split
    // is a finding (F-RTL-C-0023-03) for coordinator re-dispatch.
    // -------------------------------------------------------------------------
    wire        leg_hipi_src_valid;
    wire [167:0] leg_hipi_src_env;
    wire        leg_hipi_src_ack;
    wire        leg_hipi_dst_valid;
    wire [167:0] leg_hipi_dst_env;
    wire        leg_hipi_dst_ack;
    wire        m11_src_valid = m11_ff_valid;
    wire        m12_src_valid_hipi = m12_ff_valid;
    // 2-way priority (M11 > M12_hipi)
    assign leg_hipi_src_valid = m11_src_valid | m12_src_valid_hipi;
    assign leg_hipi_src_env   = m11_src_valid ? m11_ff_payload : m12_ff_payload;
    assign m11_ff_ack = (m11_src_valid) ? leg_hipi_src_ack : 1'b0;
    // NOTE: m12_ff_ack is driven above by the LEG_MEM mux (which wins by virtue
    // of producer-side single-bundle reality); the LEG_HIPI mux leaves m12_ff_ack
    // to LEG_MEM to avoid multi-driver. This is a benign artifact of the producer
    // dual-domain not yet being separated (finding F-RTL-C-0023-03).
    assign leg_hipi_dst_ack = ff_hipi_ack;

    cbb_req_ack_sync #(.WIDTH(168), .SYNC_STAGES(2)) u_ff_cdc_hipi (
        .src_clk   (clk_hipi),   .src_rst_n (rst_hipi_n),
        .src_valid (leg_hipi_src_valid), .src_data (leg_hipi_src_env),
        .src_ack   (leg_hipi_src_ack),
        .dst_clk   (clk_sys),    .dst_rst_n (rst_sys_n),
        .dst_valid (leg_hipi_dst_valid), .dst_data (leg_hipi_dst_env),
        .dst_ack   (leg_hipi_dst_ack)
    );

    // -------------------------------------------------------------------------
    // LEG_DFT (scan_clk_functional): M17 > M18. Sub-aggregator in scan_clk.
    // -------------------------------------------------------------------------
    wire        leg_dft_src_valid;
    wire [167:0] leg_dft_src_env;
    wire        leg_dft_src_ack;
    wire        leg_dft_dst_valid;
    wire [167:0] leg_dft_dst_env;
    wire        leg_dft_dst_ack;
    wire        m17_src_valid = m17_ff_valid;
    wire        m18_src_valid = m18_ff_valid;
    assign leg_dft_src_valid = m17_src_valid | m18_src_valid;
    assign leg_dft_src_env   = m17_src_valid ? m17_ff_env : m18_ff_env;
    assign m17_ff_ack = (m17_src_valid) ? leg_dft_src_ack : 1'b0;
    assign m18_ff_ack = (!m17_src_valid && m18_src_valid) ? leg_dft_src_ack : 1'b0;
    assign leg_dft_dst_ack = ff_dft_ack;

    cbb_req_ack_sync #(.WIDTH(168), .SYNC_STAGES(2)) u_ff_cdc_dft (
        .src_clk   (scan_clk_functional), .src_rst_n (rst_sys_n),
        .src_valid (leg_dft_src_valid), .src_data (leg_dft_src_env),
        .src_ack   (leg_dft_src_ack),
        .dst_clk   (clk_sys),    .dst_rst_n (rst_sys_n),
        .dst_valid (leg_dft_dst_valid), .dst_data (leg_dft_dst_env),
        .dst_ack   (leg_dft_dst_ack)
    );

    // -------------------------------------------------------------------------
    // LEG_CLK (ref_clk_i -> clk_sys): M02 only, single-member.
    // -------------------------------------------------------------------------
    wire        leg_clk_src_valid;
    wire [167:0] leg_clk_src_env;
    wire        leg_clk_src_ack;
    wire        leg_clk_dst_valid;
    wire [167:0] leg_clk_dst_env;
    wire        leg_clk_dst_ack;
    assign leg_clk_src_valid = m02_ff_valid;
    assign leg_clk_src_env   = m02_ff_env;
    assign m02_ff_ack        = leg_clk_src_ack;
    assign leg_clk_dst_ack   = ff_clk_ack;

    cbb_req_ack_sync #(.WIDTH(168), .SYNC_STAGES(2)) u_ff_sync_clk (
        .src_clk   (ref_clk),   .src_rst_n (por_n),
        .src_valid (leg_clk_src_valid), .src_data (leg_clk_src_env),
        .src_ack   (leg_clk_src_ack),
        .dst_clk   (clk_sys),   .dst_rst_n (rst_sys_n),
        .dst_valid (leg_clk_dst_valid), .dst_data (leg_clk_dst_env),
        .dst_ack   (leg_clk_dst_ack)
    );

    // -------------------------------------------------------------------------
    // Step 3: clk_sys post-CDC 3-tier priority arbitration.
    //   Tier 1 — category (high nibble of fault_code): security(0x4_) >
    //            uncorrectable_data(0x1_/0x2_) > protocol(0x3_) >
    //            availability(0x6_) > thermal_power(0x5_) > correctable(0x0_).
    //            (Mapping is symbolic; numeric ranking encoded in `cat_rank`.)
    //   Tier 2 — leg_tiebreak (cross-leg): SEC > MEM > GPGPU > HIPI > CTRL >
    //            CLK > DFT.
    //   Tier 3 — intra-leg member_order (already resolved by per-leg merge).
    //
    // We compute a per-leg rank = (cat_rank << 3) | leg_rank, then pick the
    // minimum (lower = higher priority). cat_rank is taken from the winning
    // envelope's fault_code[119:112] high nibble.
    // -------------------------------------------------------------------------
    function automatic [2:0] cat_rank(input [7:0] code);
        // Lower rank = higher priority.
        case (code[7:4])
            4'h4: cat_rank = 3'd0;   // security (0x40-0x4F)
            4'h1: cat_rank = 3'd1;   // uncorrectable_data (0x10-0x1F)
            4'h2: cat_rank = 3'd1;   // uncorrectable_data alt (0x20-0x2F)
            4'h3: cat_rank = 3'd2;   // protocol (0x30-0x3F)
            4'h6: cat_rank = 3'd3;   // availability (0x60-0x6F)
            4'h5: cat_rank = 3'd4;   // thermal_power (0x50-0x5F)
            default: cat_rank = 3'd5; // correctable / other
        endcase
    endfunction
    // leg_rank: SEC=0, MEM=1, GPGPU=2, HIPI=3, CTRL=4, CLK=5, DFT=6
    localparam [2:0] LR_SEC = 3'd0, LR_MEM = 3'd1, LR_GPGPU = 3'd2,
                     LR_HIPI = 3'd3, LR_CTRL = 3'd4, LR_CLK = 3'd5, LR_DFT = 3'd6;

    wire [167:0] ff_leg_env [0:6];
    wire [7:0]   ff_leg_code [0:6];
    wire [5:0]   ff_leg_present;
    wire [5:0]   ff_leg_rank [0:6];   // 6-bit (3 cat | 3 leg)
    genvar gi;
    generate
        for (gi = 0; gi < 7; gi = gi + 1) begin : g_ff_leg_unpack
            // placeholder — actual assignments below use explicit wires
        end
    endgenerate

    // Explicit leg envelopes + codes (only 7 legs; index by leg_rank order)
    wire [167:0] ff_env_sec   = leg_sec_env;
    wire [167:0] ff_env_mem   = leg_mem_dst_env;
    wire [167:0] ff_env_gpgpu = leg_gpgpu_dst_env;
    wire [167:0] ff_env_hipi  = leg_hipi_dst_env;
    wire [167:0] ff_env_ctrl  = leg_ctrl_env;
    wire [167:0] ff_env_clk   = leg_clk_dst_env;
    wire [167:0] ff_env_dft   = leg_dft_dst_env;
    wire [7:0]   ff_code_sec   = ff_env_sec  [119:112];
    wire [7:0]   ff_code_mem   = ff_env_mem  [119:112];
    wire [7:0]   ff_code_gpgpu = ff_env_gpgpu[119:112];
    wire [7:0]   ff_code_hipi  = ff_env_hipi [119:112];
    wire [7:0]   ff_code_ctrl  = ff_env_ctrl [119:112];
    wire [7:0]   ff_code_clk   = ff_env_clk  [119:112];
    wire [7:0]   ff_code_dft   = ff_env_dft  [119:112];
    wire         ff_valid_sec   = leg_sec_valid;
    wire         ff_valid_mem   = leg_mem_dst_valid;
    wire         ff_valid_gpgpu = leg_gpgpu_dst_valid;
    wire         ff_valid_hipi  = leg_hipi_dst_valid;
    wire         ff_valid_ctrl  = leg_ctrl_valid;
    wire         ff_valid_clk   = leg_clk_dst_valid;
    wire         ff_valid_dft   = leg_dft_dst_valid;

    // Per-leg composite rank = {cat_rank[2:0], leg_rank[2:0]}; lower wins.
    wire [5:0] ff_rank_sec   = {cat_rank(ff_code_sec),   LR_SEC};
    wire [5:0] ff_rank_mem   = {cat_rank(ff_code_mem),   LR_MEM};
    wire [5:0] ff_rank_gpgpu = {cat_rank(ff_code_gpgpu), LR_GPGPU};
    wire [5:0] ff_rank_hipi  = {cat_rank(ff_code_hipi),  LR_HIPI};
    wire [5:0] ff_rank_ctrl  = {cat_rank(ff_code_ctrl),  LR_CTRL};
    wire [5:0] ff_rank_clk   = {cat_rank(ff_code_clk),   LR_CLK};
    wire [5:0] ff_rank_dft   = {cat_rank(ff_code_dft),   LR_DFT};

    // Find the winning leg (lowest rank among present legs). 6-bit ties impossible
    // because leg_rank is unique per leg; a category tie is broken by leg_rank.
    // We compare pair-wise; if no leg is present, ff_winner_valid=0.
    wire [2:0] ff_win_leg;
    wire       ff_win_valid;
    wire [167:0] ff_win_env;
    wire [5:0] ff_win_rank;

    // 7-way priority-encoded minimum
    wire [5:0] ff_ranks [0:6];
    assign ff_ranks[0] = ff_valid_sec   ? ff_rank_sec   : 6'h3F;
    assign ff_ranks[1] = ff_valid_mem   ? ff_rank_mem   : 6'h3F;
    assign ff_ranks[2] = ff_valid_gpgpu ? ff_rank_gpgpu : 6'h3F;
    assign ff_ranks[3] = ff_valid_hipi  ? ff_rank_hipi  : 6'h3F;
    assign ff_ranks[4] = ff_valid_ctrl  ? ff_rank_ctrl  : 6'h3F;
    assign ff_ranks[5] = ff_valid_clk   ? ff_rank_clk   : 6'h3F;
    assign ff_ranks[6] = ff_valid_dft   ? ff_rank_dft   : 6'h3F;

    wire [5:0] ff_min_r01 = (ff_ranks[0] <= ff_ranks[1]) ? ff_ranks[0] : ff_ranks[1];
    wire [5:0] ff_min_r23 = (ff_ranks[2] <= ff_ranks[3]) ? ff_ranks[2] : ff_ranks[3];
    wire [5:0] ff_min_r45 = (ff_ranks[4] <= ff_ranks[5]) ? ff_ranks[4] : ff_ranks[5];
    wire [5:0] ff_min_0123 = (ff_min_r01 <= ff_min_r23) ? ff_min_r01 : ff_min_r23;
    wire [5:0] ff_min_012345 = (ff_min_0123 <= ff_min_r45) ? ff_min_0123 : ff_min_r45;
    wire [5:0] ff_min_all   = (ff_min_012345 <= ff_ranks[6]) ? ff_min_012345 : ff_ranks[6];

    assign ff_win_valid = (ff_min_all != 6'h3F);
    assign ff_win_rank  = ff_min_all;
    assign ff_win_leg   = (ff_win_rank == ff_rank_sec)   ? LR_SEC :
                          (ff_win_rank == ff_rank_mem)   ? LR_MEM :
                          (ff_win_rank == ff_rank_gpgpu) ? LR_GPGPU :
                          (ff_win_rank == ff_rank_hipi)  ? LR_HIPI :
                          (ff_win_rank == ff_rank_ctrl)  ? LR_CTRL :
                          (ff_win_rank == ff_rank_clk)   ? LR_CLK :
                                                           LR_DFT;
    assign ff_win_env   = (ff_win_leg == LR_SEC)   ? ff_env_sec :
                          (ff_win_leg == LR_MEM)   ? ff_env_mem :
                          (ff_win_leg == LR_GPGPU) ? ff_env_gpgpu :
                          (ff_win_leg == LR_HIPI)  ? ff_env_hipi :
                          (ff_win_leg == LR_CTRL)  ? ff_env_ctrl :
                          (ff_win_leg == LR_CLK)   ? ff_env_clk :
                                                     ff_env_dft;

    // -------------------------------------------------------------------------
    // Step 4: Stale-epoch drop.  Before the 168->152 strip and CSR write, we
    // compare the winner envelope[167:152] (event_epoch) against the live
    // clk_sys current_epoch (epoch_broadcast). On mismatch the event is
    // bounded-acked and DROPPED (does NOT populate FIRST_FAULT). On match we
    // forward the event into the sticky register.
    // -------------------------------------------------------------------------
    wire ff_epoch_match = (ff_win_env[167:152] == epoch_broadcast);
    wire ff_event_live  = ff_win_valid && ff_epoch_match;
    wire ff_event_stale = ff_win_valid && !ff_epoch_match;

    // Per-leg ack routing: only the winning leg is acked.
    //   - On a live event that populates FIRST_FAULT, the ack is delivered when
    //     M05 / software clears the sticky record (snapshot_request).
    //   - On a stale event, the ack is delivered immediately (bounded-ack-drop).
    // RTLDEF-M01-010: latched winner-leg id, captured atomically with the
    // sticky payload/epoch (see the ff_agg sticky register below). Used by the
    // onehot0 ACK router so the live-record clear targets the leg that actually
    // populated the record.
    reg  [2:0]  ff_agg_leg_q;
    // RTLDEF-M01-009/010: forward-declared before its first use in ff_live_clear
    // (below) so the sticky-valid flag is visible under `default_nettype none`.
    reg         ff_agg_valid_q;
    wire ff_ack_pulse = snapshot_request;       // software ack of live record
    // RTLDEF-M01-006/007/010: exactly-once ACK (onehot0), unified with the
    // latched sticky record. Two mutually-exclusive ack causes:
    //   (a) live-record clear — software snapshot_request clears the sticky
    //       record; the ack is routed to the LATCHED winner leg (ff_agg_leg_q)
    //       that actually populated the record (not the current combinational
    //       winner), so valid/payload/ack all reference the same captured event.
    //   (b) stale-drop — a winner whose epoch is stale is bounded-acked
    //       immediately, but ONLY when no live-record clear is happening this
    //       cycle (live-clear has priority). Routed to the combinational winner.
    // By construction at most one of the seven ff_*_ack lines is high per cycle
    // (onehot0): live-clear targets ff_agg_leg_q, stale targets ff_win_leg, and
    // the two are gated mutually exclusive. No non-winner leg is ever acked.
    wire       ff_live_clear = ff_agg_valid_q && ff_ack_pulse;
    wire       ff_stale_ack  = ff_event_stale && !ff_live_clear;
    assign ff_sec_ack   = (ff_live_clear && ff_agg_leg_q == LR_SEC)   | (ff_stale_ack && ff_win_leg == LR_SEC);
    assign ff_mem_ack   = (ff_live_clear && ff_agg_leg_q == LR_MEM)   | (ff_stale_ack && ff_win_leg == LR_MEM);
    assign ff_gpgpu_ack = (ff_live_clear && ff_agg_leg_q == LR_GPGPU) | (ff_stale_ack && ff_win_leg == LR_GPGPU);
    assign ff_hipi_ack  = (ff_live_clear && ff_agg_leg_q == LR_HIPI)  | (ff_stale_ack && ff_win_leg == LR_HIPI);
    assign ff_ctrl_ack  = (ff_live_clear && ff_agg_leg_q == LR_CTRL)  | (ff_stale_ack && ff_win_leg == LR_CTRL);
    assign ff_clk_ack   = (ff_live_clear && ff_agg_leg_q == LR_CLK)   | (ff_stale_ack && ff_win_leg == LR_CLK);
    assign ff_dft_ack   = (ff_live_clear && ff_agg_leg_q == LR_DFT)   | (ff_stale_ack && ff_win_leg == LR_DFT);

    // -------------------------------------------------------------------------
    // Step 5: Aggregator sticky register (clk_sys domain). First-event-wins:
    // latch on first live event; clear only via snapshot_request ack.
    // Step 6: Fill-ownership (reset_cause<-M02, launch_sequence<-M08) live at
    // aggregation time (C3H F-09 best-effort; NOT producer-fault-atomic).
    // Step 7: 168->152 strip (drop event_epoch[167:152]) on the way into M05.
    //
    // M05 interface note: M05 (system_csr) currently exposes the legacy
    // first_fault_valid + 168-bit first_fault_snapshot inputs and does NOT
    // carry the YAML-specified first_fault_evt_req_i/ack_o/payload_i[151:0]
    // mailbox. Until M05 is upgraded (finding F-RTL-C-0023-01), the aggregator
    // delivers the full 168-bit envelope on m05_ff_snapshot and the per-event
    // valid on first_fault_valid; M05 already reads the epoch field at
    // first_fault_snapshot[167:152] for its CSR view.
    // -------------------------------------------------------------------------
    wire        ff_agg_clear = snapshot_request;
    reg [167:0] ff_agg_payload_q;

    wire [7:0]  ff_fill_reset_cause = m02_reset_cause_o;             // M02 fill_ownership
    wire [31:0] ff_fill_launch_seq  = m08_launch_sequence_snapshot;  // M08 fill_ownership

    wire [167:0] ff_filled_env = {
        ff_win_env[167:152],          // event_epoch (preserved in 168-bit view)
        ff_fill_launch_seq,           // launch_sequence[151:120] <- M08 live
        ff_win_env[119:112],          // fault_code (producer-atomic)
        ff_win_env[111:104],          // requester_id (producer-atomic)
        ff_win_env[103:40],           // address (producer-atomic)
        ff_win_env[39:8],             // syndrome (producer-atomic)
        ff_fill_reset_cause           // reset_cause[7:0] <- M02 live
    };

    always_ff @(posedge clk_sys or negedge rst_sys_n) begin
        if (!rst_sys_n) begin
            ff_agg_valid_q   <= 1'b0;
            ff_agg_payload_q <= 168'd0;
            ff_agg_leg_q     <= 3'd0;
        end else if (ff_agg_clear) begin
            ff_agg_valid_q   <= 1'b0;
        end else if (!ff_agg_valid_q && ff_event_live) begin
            // RTLDEF-M01-009/010: latch {winner_leg, epoch, payload} together in
            // one atomic capture so valid/payload/leg all reference the same
            // first event (first-event-wins). launch_sequence occupies
            // ff_filled_env[151:120] (M08 fill_ownership), event_epoch occupies
            // [167:152]; both are latched inside ff_agg_payload_q this cycle.
            ff_agg_valid_q   <= 1'b1;
            ff_agg_payload_q <= ff_filled_env;
            ff_agg_leg_q     <= ff_win_leg;
        end
    end

    assign first_fault_valid = ff_agg_valid_q;
    assign m05_ff_snapshot   = ff_agg_payload_q;


    // -----------------------------------------------------------------------
    // M03 supplementary input: M03 expects first_fault_valid in clk_sys
    // -----------------------------------------------------------------------
    // m08_ff_valid is in clk_gpgpu; M03 (gpgpu_fault) is in clk_sys.
    // 2FF synchronizer (clk_gpgpu -> clk_sys).
    wire m08_ff_valid_sys;
    reg  m08_ff_valid_sync0_q;
    reg  m08_ff_valid_sync1_q;
    always_ff @(posedge clk_sys or negedge rst_sys_n) begin
        if (!rst_sys_n) begin
            m08_ff_valid_sync0_q <= 1'b0;
            m08_ff_valid_sync1_q <= 1'b0;
        end else begin
            m08_ff_valid_sync0_q <= m08_ff_valid;
            m08_ff_valid_sync1_q <= m08_ff_valid_sync0_q;
        end
    end
    assign m08_ff_valid_sys = m08_ff_valid_sync1_q;
    assign gpgpu_fault     = m08_ff_valid_sys;
    assign gpgpu_wg_done   = !m08_gpu_busy;
    assign gpgpu_wrapper_ready = m08_gpu_busy || (launch_gate); // ready if launched or busy
    assign dram_init_valid = m14_init_done;
    assign dram_ras_fault  = m14_fault_irq;
    assign hipi_link_ready = (m11_link_state == 4'd6); // ST_READY

    // irq: driven from M05's irq output (M05 computes masked IRQ)
    assign irq = m05_irq;

    // io_host_rsp: driven from the AXI4-Lite read response path.
    // The host read response flows: M06 (ctrl_ingress_mux) master output
    // m06_m_axil_r* carries the muxed response from whichever downstream slave
    // (M07->M05 or M07->M08) completed the transaction.  Capture rdata/rresp
    // on the cycle that rvalid && rready are both asserted (AXI handshake), so
    // that io_host_rsp holds the last completed read result.
    // Req trace: SYS-013
    reg [31:0] io_host_rsp_data_q;
    reg [1:0]  io_host_rsp_resp_q;
    always_ff @(posedge clk_sys or negedge rst_sys_n) begin
        if (!rst_sys_n) begin
            io_host_rsp_data_q <= 32'd0;
            io_host_rsp_resp_q <= 2'b00;
        end else if (m06_m_axil_rvalid && m06_m_axil_rready) begin
            io_host_rsp_data_q <= m06_m_axil_rdata;
            io_host_rsp_resp_q <= m06_m_axil_rresp;
        end
    end
    assign io_host_rsp = {io_host_rsp_resp_q, io_host_rsp_data_q};

    // =========================================================================
    // Module instantiations
    // =========================================================================

    // -----------------------------------------------------------------------
    // M02: clock_reset_manager
    // -----------------------------------------------------------------------
    clock_reset_manager u_clock_reset_manager (
        .clk_sys              (clk_sys),
        .clk_gpgpu            (clk_gpgpu),
        .clk_mem              (clk_mem),
        .clk_hipi             (clk_hipi),
        .ref_clk              (ref_clk),
        .por_n                (por_n),
        .reset_release_req    (reset_release_req),
        .rst_sys_n            (rst_sys_n),
        .rst_gpgpu_n          (rst_gpgpu_n),
        .rst_mem_n            (rst_mem_n),
        .rst_hipi_n           (rst_hipi_n),
        .clk_sys_qualified    (clk_sys_qualified),
        .clk_gpgpu_qualified  (clk_gpgpu_qualified),
        .clk_mem_qualified    (clk_mem_qualified),
        .clk_hipi_qualified   (clk_hipi_qualified),
        .epoch_broadcast      (epoch_broadcast),
        .epoch_broadcast_valid(epoch_broadcast_valid),
        .reset_release_ack    (reset_release_ack),
        .reset_cause          (reset_cause),
        .clock_health_status  (clock_health_status)
    );

    // -----------------------------------------------------------------------
    // M04: security_policy_agent (instantiated before M03 to provide lifecycle)
    // -----------------------------------------------------------------------
    security_policy_agent u_security_policy_agent (
        .clk_sys                  (clk_sys),
        .rst_sys_n                (rst_sys_n),
        .lifecycle_strap          (lifecycle_strap),
        .auth_result_inject       (auth_result_inject),
        .manifest_version_match   (manifest_version_match),
        .manifest_build_match     (manifest_build_match),
        .lifecycle_state          (lifecycle_state),
        .debug_auth_ok            (debug_auth_ok),
        .jtag_bus_grant           (jtag_bus_grant),
        .sysdbg_access_grant      (sysdbg_access_grant),
        .firewall_default_deny    (firewall_default_deny),
        .firewall_aperture_enable (firewall_aperture_enable),
        .dft_enable               (dft_enable),
        .alert_escalation         (alert_escalation),
        .audit_log_valid          (audit_log_valid),
        .audit_log_data           (audit_log_data),
        .first_fault_evt_payload_o(m04_ff_payload)
    );

    // -----------------------------------------------------------------------
    // M03: local_system_controller
    // -----------------------------------------------------------------------
    local_system_controller u_local_system_controller (
        .clk_sys                (clk_sys),
        .rst_sys_n              (rst_sys_n),
        .lifecycle_state        (lifecycle_state),
        .clk_qualified          ({clk_hipi_qualified, clk_mem_qualified,
                                  clk_gpgpu_qualified, clk_sys_qualified}),
        .reset_release_ack      (reset_release_ack),
        .hipi_link_state        ({1'b0, hipi_link_ready, 1'b0, 1'b0}),
        .hipi_profile_match     (hipi_profile_match),
        .hipi_u0_ready          (hipi_u0_ready),
        .compat_pass            (compat_pass),
        .dram_init_valid        (dram_init_valid),
        .dram_ras_fault         (dram_ras_fault),
        .gpgpu_wrapper_ready    (gpgpu_wrapper_ready),
        .gpgpu_wg_done          (gpgpu_wg_done),
        .gpgpu_fault            (gpgpu_fault),
        .first_fault_valid      (first_fault_valid),
        .watchdog_expired       (watchdog_expired),
        .security_alert         (security_alert),
        .recovery_req           (recovery_req),
        .recovery_sequence      (recovery_sequence),
        .reset_release_req      (reset_release_req),
        .compat_mismatch_sticky (compat_mismatch_sticky),
        .activity_state         (activity_state),
        .boot_status            (boot_status),
        .launch_gate            (launch_gate),
        .bulk_gate              (bulk_gate),
        .firewall_enable        (firewall_enable),
        .dram_init_req          (dram_init_req),
        .gpgpu_scoped_reset_req (gpgpu_scoped_reset_req),
        .hipi_retrain_req       (hipi_retrain_req),
        .fatal_latched          (fatal_latched),
        .first_fault_evt_payload_o(m03_ff_payload)
    );

    // -----------------------------------------------------------------------
    // M05: system_csr
    // -----------------------------------------------------------------------
    system_csr u_system_csr (
        .clk_sys                (clk_sys),
        .rst_sys_n              (rst_sys_n),
        // AXI4-Lite slave (from M07 m0 port)
        .s_axil_awaddr          (m07_m0_axil_awaddr),
        .s_axil_awvalid         (m07_m0_axil_awvalid),
        .s_axil_awready         (m07_m0_axil_awready),
        .s_axil_wdata           (m07_m0_axil_wdata),
        .s_axil_wstrb           (m07_m0_axil_wstrb),
        .s_axil_wvalid          (m07_m0_axil_wvalid),
        .s_axil_wready          (m07_m0_axil_wready),
        .s_axil_bresp           (m07_m0_axil_bresp),
        .s_axil_bvalid          (m07_m0_axil_bvalid),
        .s_axil_bready          (m07_m0_axil_bready),
        .s_axil_araddr          (m07_m0_axil_araddr),
        .s_axil_arvalid         (m07_m0_axil_arvalid),
        .s_axil_arready         (m07_m0_axil_arready),
        .s_axil_rdata           (m07_m0_axil_rdata),
        .s_axil_rresp           (m07_m0_axil_rresp),
        .s_axil_rvalid          (m07_m0_axil_rvalid),
        .s_axil_rready          (m07_m0_axil_rready),
        // Status inputs
        .completion_pending     (m05_completion_pending),
        .first_fault_valid      (first_fault_valid),
        .first_fault_snapshot   (m05_ff_snapshot),
        .ras_alert_pending      (fatal_latched),
        .activity_state         (activity_state),
        .lifecycle_state        (lifecycle_state),
        .boot_status            (boot_status),
        .counter_snapshot_data  (counter_snapshot_data),
        .counter_snapshot_valid (counter_snapshot_valid),
        // Outputs
        .irq                    (m05_irq),
        .irq_mask               (irq_mask),
        .snapshot_request       (snapshot_request),
        .snapshot_sequence      (snapshot_sequence)
    );

    // -----------------------------------------------------------------------
    // M06: ctrl_ingress_mux
    // -----------------------------------------------------------------------
    ctrl_ingress_mux u_ctrl_ingress_mux (
        .clk_sys             (clk_sys),
        .rst_sys_n           (rst_sys_n),
        // HIPI ctrl AXI4-Lite slave (from M13 master)
        .hipi_ctrl_awaddr    (m13_m_axil_aw_addr),
        .hipi_ctrl_awvalid   (m13_m_axil_aw_valid),
        .hipi_ctrl_awready   (m13_m_axil_aw_ready),
        .hipi_ctrl_wdata     (m13_m_axil_w_data),
        .hipi_ctrl_wstrb     (m13_m_axil_w_strb),
        .hipi_ctrl_wvalid    (m13_m_axil_w_valid),
        .hipi_ctrl_wready    (m13_m_axil_w_ready),
        .hipi_ctrl_bresp     (m13_m_axil_b_resp),
        .hipi_ctrl_bvalid    (m13_m_axil_b_valid),
        .hipi_ctrl_bready    (m13_m_axil_b_ready),
        .hipi_ctrl_araddr    (m13_m_axil_ar_addr),
        .hipi_ctrl_arvalid   (m13_m_axil_ar_valid),
        .hipi_ctrl_arready   (m13_m_axil_ar_ready),
        .hipi_ctrl_rdata     (m13_m_axil_r_data),
        .hipi_ctrl_rresp     (m13_m_axil_r_resp),
        .hipi_ctrl_rvalid    (m13_m_axil_r_valid),
        .hipi_ctrl_rready    (m13_m_axil_r_ready),
        // SYSDBG AXI4-Lite slave (from M16 JTAG gateway)
        .sysdbg_awaddr       (m16_axi4l_awaddr),
        .sysdbg_awvalid      (m16_axi4l_awvalid),
        .sysdbg_awready      (m16_axi4l_awready),
        .sysdbg_wdata        (m16_axi4l_wdata),
        .sysdbg_wstrb        (m16_axi4l_wstrb),
        .sysdbg_wvalid       (m16_axi4l_wvalid),
        .sysdbg_wready       (m16_axi4l_wready),
        .sysdbg_bresp        (m16_axi4l_bresp),
        .sysdbg_bvalid       (m16_axi4l_bvalid),
        .sysdbg_bready       (m16_axi4l_bready),
        .sysdbg_araddr       (m16_axi4l_araddr),
        .sysdbg_arvalid      (m16_axi4l_arvalid),
        .sysdbg_arready      (m16_axi4l_arready),
        .sysdbg_rdata        (m16_axi4l_rdata),
        .sysdbg_rresp        (m16_axi4l_rresp),
        .sysdbg_rvalid       (m16_axi4l_rvalid),
        .sysdbg_rready       (m16_axi4l_rready),
        // Downstream master to M07
        .m_axil_awaddr       (m06_m_axil_awaddr),
        .m_axil_awvalid      (m06_m_axil_awvalid),
        .m_axil_awready      (m06_m_axil_awready),
        .m_axil_wdata        (m06_m_axil_wdata),
        .m_axil_wstrb        (m06_m_axil_wstrb),
        .m_axil_wvalid       (m06_m_axil_wvalid),
        .m_axil_wready       (m06_m_axil_wready),
        .m_axil_bresp        (m06_m_axil_bresp),
        .m_axil_bvalid       (m06_m_axil_bvalid),
        .m_axil_bready       (m06_m_axil_bready),
        .m_axil_araddr       (m06_m_axil_araddr),
        .m_axil_arvalid      (m06_m_axil_arvalid),
        .m_axil_arready      (m06_m_axil_arready),
        .m_axil_rdata        (m06_m_axil_rdata),
        .m_axil_rresp        (m06_m_axil_rresp),
        .m_axil_rvalid       (m06_m_axil_rvalid),
        .m_axil_rready       (m06_m_axil_rready),
        .owner_select        (m06_owner_select),
        .quiescent           (m06_quiescent),
        .lifecycle_state     (lifecycle_state),
        .sysdbg_access_grant (sysdbg_access_grant)
    );

    // -----------------------------------------------------------------------
    // M07: axil_ctrl_fabric_1m2s
    // 1M->2S AXI4-Lite fabric; slave0=M05(system_csr), slave1=M08(gpgpu_cmd_csr)
    // -----------------------------------------------------------------------
    axil_ctrl_fabric_1m2s u_axil_ctrl_fabric_1m2s (
        .clk_sys         (clk_sys),
        .rst_sys_n       (rst_sys_n),
        // Upstream slave port (from M06)
        .s_axil_awaddr   (m06_m_axil_awaddr),
        .s_axil_awvalid  (m06_m_axil_awvalid),
        .s_axil_awready  (m06_m_axil_awready),
        .s_axil_wdata    (m06_m_axil_wdata),
        .s_axil_wstrb    (m06_m_axil_wstrb),
        .s_axil_wvalid   (m06_m_axil_wvalid),
        .s_axil_wready   (m06_m_axil_wready),
        .s_axil_bresp    (m06_m_axil_bresp),
        .s_axil_bvalid   (m06_m_axil_bvalid),
        .s_axil_bready   (m06_m_axil_bready),
        .s_axil_araddr   (m06_m_axil_araddr),
        .s_axil_arvalid  (m06_m_axil_arvalid),
        .s_axil_arready  (m06_m_axil_arready),
        .s_axil_rdata    (m06_m_axil_rdata),
        .s_axil_rresp    (m06_m_axil_rresp),
        .s_axil_rvalid   (m06_m_axil_rvalid),
        .s_axil_rready   (m06_m_axil_rready),
        // Slave 0 master port -> M05 system_csr
        .m0_axil_awaddr  (m07_m0_axil_awaddr),
        .m0_axil_awvalid (m07_m0_axil_awvalid),
        .m0_axil_awready (m07_m0_axil_awready),
        .m0_axil_wdata   (m07_m0_axil_wdata),
        .m0_axil_wstrb   (m07_m0_axil_wstrb),
        .m0_axil_wvalid  (m07_m0_axil_wvalid),
        .m0_axil_wready  (m07_m0_axil_wready),
        .m0_axil_bresp   (m07_m0_axil_bresp),
        .m0_axil_bvalid  (m07_m0_axil_bvalid),
        .m0_axil_bready  (m07_m0_axil_bready),
        .m0_axil_araddr  (m07_m0_axil_araddr),
        .m0_axil_arvalid (m07_m0_axil_arvalid),
        .m0_axil_arready (m07_m0_axil_arready),
        .m0_axil_rdata   (m07_m0_axil_rdata),
        .m0_axil_rresp   (m07_m0_axil_rresp),
        .m0_axil_rvalid  (m07_m0_axil_rvalid),
        .m0_axil_rready  (m07_m0_axil_rready),
        // Slave 1 master port -> M08 gpgpu_subsystem_wrapper CSR
        .m1_axil_awaddr  (m07_m1_axil_awaddr),
        .m1_axil_awvalid (m07_m1_axil_awvalid),
        .m1_axil_awready (m07_m1_axil_awready),
        .m1_axil_wdata   (m07_m1_axil_wdata),
        .m1_axil_wstrb   (m07_m1_axil_wstrb),
        .m1_axil_wvalid  (m07_m1_axil_wvalid),
        .m1_axil_wready  (m07_m1_axil_wready),
        .m1_axil_bresp   (m07_m1_axil_bresp),
        .m1_axil_bvalid  (m07_m1_axil_bvalid),
        .m1_axil_bready  (m07_m1_axil_bready),
        .m1_axil_araddr  (m07_m1_axil_araddr),
        .m1_axil_arvalid (m07_m1_axil_arvalid),
        .m1_axil_arready (m07_m1_axil_arready),
        .m1_axil_rdata   (m07_m1_axil_rdata),
        .m1_axil_rresp   (m07_m1_axil_rresp),
        .m1_axil_rvalid  (m07_m1_axil_rvalid),
        .m1_axil_rready  (m07_m1_axil_rready)
    );

    // -----------------------------------------------------------------------
    // M08: gpgpu_subsystem_wrapper
    // Wraps frozen GPU.sv; AXI4-Lite CSR slave (12-bit addr), AXI4 master to M09
    // -----------------------------------------------------------------------
    gpgpu_subsystem_wrapper u_gpgpu_subsystem_wrapper (
        .clk_gpgpu               (clk_gpgpu),
        .rst_gpgpu_n             (rst_gpgpu_n),
        .clk_sys                 (clk_sys),
        .rst_sys_n               (rst_sys_n),
        // AXI4-Lite CSR slave (12-bit, from M07 m1 with addr truncation)
        .s_axil_awaddr           (m08_s_axil_awaddr),
        .s_axil_awvalid          (m07_m1_axil_awvalid),
        .s_axil_awready          (m07_m1_axil_awready),
        .s_axil_wdata            (m07_m1_axil_wdata),
        .s_axil_wstrb            (m07_m1_axil_wstrb),
        .s_axil_wvalid           (m07_m1_axil_wvalid),
        .s_axil_wready           (m07_m1_axil_wready),
        .s_axil_bresp            (m07_m1_axil_bresp),
        .s_axil_bvalid           (m07_m1_axil_bvalid),
        .s_axil_bready           (m07_m1_axil_bready),
        .s_axil_araddr           (m08_s_axil_araddr),
        .s_axil_arvalid          (m07_m1_axil_arvalid),
        .s_axil_arready          (m07_m1_axil_arready),
        .s_axil_rdata            (m07_m1_axil_rdata),
        .s_axil_rresp            (m07_m1_axil_rresp),
        .s_axil_rvalid           (m07_m1_axil_rvalid),
        .s_axil_rready           (m07_m1_axil_rready),
        // AXI4 master (clk_gpgpu) -> M09
        .m_axi_awid              (m08_m_axi_awid),
        .m_axi_awaddr            (m08_m_axi_awaddr),
        .m_axi_awlen             (m08_m_axi_awlen),
        .m_axi_awsize            (m08_m_axi_awsize),
        .m_axi_awburst           (m08_m_axi_awburst),
        .m_axi_awvalid           (m08_m_axi_awvalid),
        .m_axi_awready           (m08_m_axi_awready),
        .m_axi_wdata             (m08_m_axi_wdata),
        .m_axi_wstrb             (m08_m_axi_wstrb),
        .m_axi_wlast             (m08_m_axi_wlast),
        .m_axi_wvalid            (m08_m_axi_wvalid),
        .m_axi_wready            (m08_m_axi_wready),
        .m_axi_bid               (m08_m_axi_bid),
        .m_axi_bresp             (m08_m_axi_bresp),
        .m_axi_bvalid            (m08_m_axi_bvalid),
        .m_axi_bready            (m08_m_axi_bready),
        .m_axi_arid              (m08_m_axi_arid),
        .m_axi_araddr            (m08_m_axi_araddr),
        .m_axi_arlen             (m08_m_axi_arlen),
        .m_axi_arsize            (m08_m_axi_arsize),
        .m_axi_arburst           (m08_m_axi_arburst),
        .m_axi_arvalid           (m08_m_axi_arvalid),
        .m_axi_arready           (m08_m_axi_arready),
        .m_axi_rid               (m08_m_axi_rid),
        .m_axi_rdata             (m08_m_axi_rdata),
        .m_axi_rresp             (m08_m_axi_rresp),
        .m_axi_rlast             (m08_m_axi_rlast),
        .m_axi_rvalid            (m08_m_axi_rvalid),
        .m_axi_rready            (m08_m_axi_rready),
        // First-fault event -> M01 aggregator leg 2
        .first_fault_evt_valid   (m08_ff_valid),
        .first_fault_evt_payload (m08_ff_payload),
        // RTLDEF-M08: first-fault hold-until-ack from M01 aggregator (LEG_GPGPU).
        .m08_first_fault_evt_ack_i (m08_ff_ack),
        // CONN-039: epoch broadcast (M02). Sampled by M08 for event_epoch stamp.
        .event_epoch_i           (epoch_broadcast),
        // RTLDEF-M01-009: launch_sequence_snapshot (see tie-off note below).
        .launch_sequence_snapshot_i (m08_launch_sequence_snapshot),
        // CONN-019: launch admission gate from M03 local_system_controller.
        .launch_gate             (launch_gate),
        // Perf/status outputs
        .gpu_inst_cnt            (m08_gpu_inst_cnt),
        .gpu_busy                (m08_gpu_busy),
        // Control input
        .icache_invalidate       (m08_icache_invalidate)
    );

    // m08_icache_invalidate: driven by M05 CSR (stub tie 0 until M05 exposes port)
    assign m08_icache_invalidate = 1'b0;

    // TIE-OFF (documented finding F-RTL-C-0028-01): m08_launch_sequence_snapshot.
    // RTLDEF-M01-009 requires a launch_sequence value latched into the first-fault
    // envelope [151:120] and fed to M08. The canonical ARCH-C-0009 contract does
    // NOT define a launch-sequence generator/owner (no connection-graph edge
    // sources this wire). Fail-closed: tie to 0 (deterministic, no dangling net)
    // and report as a finding for coordinator re-dispatch as an explicit package.
    assign m08_launch_sequence_snapshot = 32'd0;

    // -----------------------------------------------------------------------
    // M09: gpgpu_mem_cdc_bridge
    // AXI4 CDC: clk_gpgpu -> clk_mem; passes first-fault from M08 through
    // -----------------------------------------------------------------------
    gpgpu_mem_cdc_bridge u_gpgpu_mem_cdc_bridge (
        .clk_gpgpu                   (clk_gpgpu),
        .rst_gpgpu_n                 (rst_gpgpu_n),
        .clk_mem                     (clk_mem),
        .rst_mem_n                   (rst_mem_n),
        // AXI4 slave (clk_gpgpu) <- M08
        .s_axi_awid                  (m08_m_axi_awid),
        .s_axi_awaddr                (m08_m_axi_awaddr),
        .s_axi_awlen                 (m08_m_axi_awlen),
        .s_axi_awsize                (m08_m_axi_awsize),
        .s_axi_awburst               (m08_m_axi_awburst),
        .s_axi_awvalid               (m08_m_axi_awvalid),
        .s_axi_awready               (m08_m_axi_awready),
        .s_axi_wdata                 (m08_m_axi_wdata),
        .s_axi_wstrb                 (m08_m_axi_wstrb),
        .s_axi_wlast                 (m08_m_axi_wlast),
        .s_axi_wvalid                (m08_m_axi_wvalid),
        .s_axi_wready                (m08_m_axi_wready),
        .s_axi_bid                   (m08_m_axi_bid),
        .s_axi_bresp                 (m08_m_axi_bresp),
        .s_axi_bvalid                (m08_m_axi_bvalid),
        .s_axi_bready                (m08_m_axi_bready),
        .s_axi_arid                  (m08_m_axi_arid),
        .s_axi_araddr                (m08_m_axi_araddr),
        .s_axi_arlen                 (m08_m_axi_arlen),
        .s_axi_arsize                (m08_m_axi_arsize),
        .s_axi_arburst               (m08_m_axi_arburst),
        .s_axi_arvalid               (m08_m_axi_arvalid),
        .s_axi_arready               (m08_m_axi_arready),
        .s_axi_rid                   (m08_m_axi_rid),
        .s_axi_rdata                 (m08_m_axi_rdata),
        .s_axi_rresp                 (m08_m_axi_rresp),
        .s_axi_rlast                 (m08_m_axi_rlast),
        .s_axi_rvalid                (m08_m_axi_rvalid),
        .s_axi_rready                (m08_m_axi_rready),
        // AXI4 master (clk_mem) -> M10
        .m_axi_awid                  (m09_m_axi_awid),
        .m_axi_awaddr                (m09_m_axi_awaddr),
        .m_axi_awlen                 (m09_m_axi_awlen),
        .m_axi_awsize                (m09_m_axi_awsize),
        .m_axi_awburst               (m09_m_axi_awburst),
        .m_axi_awvalid               (m09_m_axi_awvalid),
        .m_axi_awready               (m09_m_axi_awready),
        .m_axi_wdata                 (m09_m_axi_wdata),
        .m_axi_wstrb                 (m09_m_axi_wstrb),
        .m_axi_wlast                 (m09_m_axi_wlast),
        .m_axi_wvalid                (m09_m_axi_wvalid),
        .m_axi_wready                (m09_m_axi_wready),
        .m_axi_bid                   (m09_m_axi_bid),
        .m_axi_bresp                 (m09_m_axi_bresp),
        .m_axi_bvalid                (m09_m_axi_bvalid),
        .m_axi_bready                (m09_m_axi_bready),
        .m_axi_arid                  (m09_m_axi_arid),
        .m_axi_araddr                (m09_m_axi_araddr),
        .m_axi_arlen                 (m09_m_axi_arlen),
        .m_axi_arsize                (m09_m_axi_arsize),
        .m_axi_arburst               (m09_m_axi_arburst),
        .m_axi_arvalid               (m09_m_axi_arvalid),
        .m_axi_arready               (m09_m_axi_arready),
        .m_axi_rid                   (m09_m_axi_rid),
        .m_axi_rdata                 (m09_m_axi_rdata),
        .m_axi_rresp                 (m09_m_axi_rresp),
        .m_axi_rlast                 (m09_m_axi_rlast),
        .m_axi_rvalid                (m09_m_axi_rvalid),
        .m_axi_rready                (m09_m_axi_rready),
        // First-fault pass-through from M08 (clk_gpgpu domain)
        .first_fault_evt_valid_i     (m08_ff_valid),
        .first_fault_evt_payload_i   (m08_ff_payload),
        // Epoch control (clk_gpgpu)
        .epoch_reset                 (m09_epoch_reset),
        // Epoch output (clk_mem)
        .epoch_id                    (m09_epoch_id)
    );

    // -----------------------------------------------------------------------
    // CDC-20: firewall policy crossing clk_sys -> clk_mem (CONN-071/072).
    // M04 (security_policy_agent, clk_sys) drives firewall_default_deny +
    // firewall_aperture_enable[5:0]; M10 (axi_mem_fabric_2m1s, clk_mem) consumes
    // them. These are quasi-static policy levels, so we carry them across a
    // named cbb_req_ack_sync #(WIDTH=8) (7 payload bits, 1 pad) with src_valid
    // tied high (continuous level-refresh: the sync re-arms every idle cycle and
    // re-samples the current policy). The clk_mem outputs are re-registered into
    // deny-safe (default_deny=1, aperture_enable=0) mem-domain regs so M10 never
    // sees the raw clk_sys nets (no combinational CDC). NO_LINT_VERDICT: the
    // CDC-quality verdict itself belongs to bba-rtl-static; this is structural.
    // -----------------------------------------------------------------------
    wire [7:0] fw_cdc_src_data = {1'b0, firewall_default_deny, firewall_aperture_enable};
    wire [7:0] fw_cdc_dst_data;
    wire       fw_cdc_dst_valid;
    wire       fw_cdc_src_ack;   // observability only
    // Deny-safe mem-domain policy registers (reset: deny-all).
    reg        firewall_default_deny_mem;
    reg [5:0]  firewall_aperture_enable_mem;
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            firewall_default_deny_mem    <= 1'b1;   // POR default-deny
            firewall_aperture_enable_mem <= 6'd0;   // all apertures closed
        end else if (fw_cdc_dst_valid) begin
            firewall_default_deny_mem    <= fw_cdc_dst_data[6];
            firewall_aperture_enable_mem <= fw_cdc_dst_data[5:0];
        end
    end
    // M10 firewall_decision observability (top-level, no graph sink).
    wire       firewall_decision_mem;

    cbb_req_ack_sync #(.WIDTH(8), .SYNC_STAGES(2)) u_firewall_cdc20 (
        .src_clk   (clk_sys),   .src_rst_n (rst_sys_n),
        .src_valid (1'b1),      .src_data  (fw_cdc_src_data),
        .src_ack   (fw_cdc_src_ack),
        .dst_clk   (clk_mem),   .dst_rst_n (rst_mem_n),
        .dst_valid (fw_cdc_dst_valid), .dst_data (fw_cdc_dst_data),
        .dst_ack   (1'b1)
    );

    // -----------------------------------------------------------------------
    // M10: axi_mem_fabric_2m1s
    // 2M->1S AXI4 fabric (clk_mem); M0=M09(GPGPU), M1=M12(HIPI), S0=M14(DRAM)
    // M09 awlen/arlen is 8-bit in M09 port list; M10 m0 expects 4-bit — take [3:0]
    // -----------------------------------------------------------------------
    axi_mem_fabric_2m1s u_axi_mem_fabric_2m1s (
        .clk_mem       (clk_mem),
        .rst_mem_n     (rst_mem_n),
        // Master 0 (GPGPU via M09)
        .m0_awvalid    (m09_m_axi_awvalid),
        .m0_awready    (m09_m_axi_awready),
        .m0_awaddr     (m09_m_axi_awaddr),
        .m0_awid       (m09_m_axi_awid),
        .m0_awlen      (m09_m_axi_awlen[3:0]),
        .m0_awsize     (m09_m_axi_awsize),
        .m0_awburst    (m09_m_axi_awburst),
        .m0_awcache    (4'b0011),   // normal non-cacheable bufferable
        .m0_awprot     (3'b010),    // non-secure unprivileged data
        .m0_wvalid     (m09_m_axi_wvalid),
        .m0_wready     (m09_m_axi_wready),
        .m0_wdata      (m09_m_axi_wdata),
        .m0_wstrb      (m09_m_axi_wstrb),
        .m0_wlast      (m09_m_axi_wlast),
        .m0_bvalid     (m09_m_axi_bvalid),
        .m0_bready     (m09_m_axi_bready),
        .m0_bid        (m09_m_axi_bid),
        .m0_bresp      (m09_m_axi_bresp),
        .m0_arvalid    (m09_m_axi_arvalid),
        .m0_arready    (m09_m_axi_arready),
        .m0_araddr     (m09_m_axi_araddr),
        .m0_arid       (m09_m_axi_arid),
        .m0_arlen      (m09_m_axi_arlen[3:0]),
        .m0_arsize     (m09_m_axi_arsize),
        .m0_arburst    (m09_m_axi_arburst),
        .m0_arcache    (4'b0011),
        .m0_arprot     (3'b010),
        .m0_rvalid     (m09_m_axi_rvalid),
        .m0_rready     (m09_m_axi_rready),
        .m0_rid        (m09_m_axi_rid),
        .m0_rdata      (m09_m_axi_rdata),
        .m0_rresp      (m09_m_axi_rresp),
        .m0_rlast      (m09_m_axi_rlast),
        // Master 1 (HIPI via M12, unpacked from packed bus above)
        .m1_awvalid    (m10_m1_awvalid),
        .m1_awready    (m10_m1_awready),
        .m1_awaddr     (m10_m1_awaddr),
        .m1_awid       (m10_m1_awid),
        .m1_awlen      (m10_m1_awlen),
        .m1_awsize     (m10_m1_awsize),
        .m1_awburst    (m10_m1_awburst),
        .m1_awcache    (m10_m1_awcache),
        .m1_awprot     (m10_m1_awprot),
        .m1_wvalid     (m10_m1_wvalid),
        .m1_wready     (m10_m1_wready),
        .m1_wdata      (m10_m1_wdata),
        .m1_wstrb      (m10_m1_wstrb),
        .m1_wlast      (m10_m1_wlast),
        .m1_bvalid     (m10_m1_bvalid),
        .m1_bready     (m10_m1_bready),
        .m1_bid        (m10_m1_bid),
        .m1_bresp      (m10_m1_bresp),
        .m1_arvalid    (m10_m1_arvalid),
        .m1_arready    (m10_m1_arready),
        .m1_araddr     (m10_m1_araddr),
        .m1_arid       (m10_m1_arid),
        .m1_arlen      (m10_m1_arlen),
        .m1_arsize     (m10_m1_arsize),
        .m1_arburst    (m10_m1_arburst),
        .m1_arcache    (m10_m1_arcache),
        .m1_arprot     (m10_m1_arprot),
        .m1_rvalid     (m10_m1_rvalid),
        .m1_rready     (m10_m1_rready),
        .m1_rid        (m10_m1_rid),
        .m1_rdata      (m10_m1_rdata),
        .m1_rresp      (m10_m1_rresp),
        .m1_rlast      (m10_m1_rlast),
        // Slave 0 (DRAM stack controller M14)
        .s0_awvalid    (m10_s0_awvalid),
        .s0_awready    (m10_s0_awready),
        .s0_awaddr     (m10_s0_awaddr),
        .s0_awid       (m10_s0_awid),
        .s0_awlen      (m10_s0_awlen),
        .s0_awsize     (m10_s0_awsize),
        .s0_awburst    (m10_s0_awburst),
        .s0_awcache    (m10_s0_awcache),
        .s0_awprot     (m10_s0_awprot),
        .s0_wvalid     (m10_s0_wvalid),
        .s0_wready     (m10_s0_wready),
        .s0_wdata      (m10_s0_wdata),
        .s0_wstrb      (m10_s0_wstrb),
        .s0_wlast      (m10_s0_wlast),
        .s0_bvalid     (m10_s0_bvalid),
        .s0_bready     (m10_s0_bready),
        .s0_bid        (m10_s0_bid),
        .s0_bresp      (m10_s0_bresp),
        .s0_arvalid    (m10_s0_arvalid),
        .s0_arready    (m10_s0_arready),
        .s0_araddr     (m10_s0_araddr),
        .s0_arid       (m10_s0_arid),
        .s0_arlen      (m10_s0_arlen),
        .s0_arsize     (m10_s0_arsize),
        .s0_arburst    (m10_s0_arburst),
        .s0_arcache    (m10_s0_arcache),
        .s0_arprot     (m10_s0_arprot),
        .s0_rvalid     (m10_s0_rvalid),
        .s0_rready     (m10_s0_rready),
        .s0_rid        (m10_s0_rid),
        .s0_rdata      (m10_s0_rdata),
        .s0_rresp      (m10_s0_rresp),
        .s0_rlast      (m10_s0_rlast),
        // CONN-071/072: static address firewall policy (clk_mem, via CDC-20).
        .firewall_aperture_enable (firewall_aperture_enable_mem),
        .firewall_default_deny    (firewall_default_deny_mem),
        .firewall_decision        (firewall_decision_mem),
        // CONN-041: epoch broadcast (M02) for M10 event stamping.
        .m10_event_epoch_i        (epoch_broadcast),
        // CONN-028: first-fault producer bundle -> M01 aggregator LEG_MEM (leg3).
        .m10_first_fault_ack_i        (m10_ff_ack),
        .m10_first_fault_valid_o      (m10_ff_valid),
        .m10_first_fault_code_o       (m10_ff_code),
        .m10_first_fault_reqid_o      (m10_ff_reqid),
        .m10_first_fault_addr_o       (m10_ff_addr),
        .m10_first_fault_syndrome_o   (m10_ff_syndrome),
        .m10_first_fault_event_epoch_o(m10_ff_event_epoch)
    );

    // -----------------------------------------------------------------------
    // M11: hipi_endpoint
    // HIPI link lifecycle FSM, CRC9, ARQ, PAIF 768-bit bus (partial impl)
    // -----------------------------------------------------------------------
    hipi_endpoint u_hipi_endpoint (
        .clk_hipi                    (clk_hipi),
        .rst_hipi_n                  (rst_hipi_n),
        // PAIF 768-bit bus (field layout stub; fail-closed)
        .paif_tx_data                (hipi_tx_data),
        .paif_tx_valid               (),              // unconnected: PAIF TX valid stub
        .paif_tx_ready               (1'b1),              // tie ready; PAIF TX stub
        .paif_rx_data                (hipi_rx_data),
        .paif_rx_valid               (1'b1),              // tie valid; PAIF RX stub
        .paif_rx_ready               (),
        // Sideband (stub per OI-HIPI-004)
        .sideband_tx                 (),
        .sideband_rx                 (1'b0),              // no sideband source
        // AXI4 mem to M12 (packed buses, clk_hipi)
        .m_axi_mem_aw                (m11_m_axi_mem_aw),
        .m_axi_mem_aw_valid          (m11_m_axi_mem_aw_valid),
        .m_axi_mem_aw_ready          (m11_m_axi_mem_aw_ready),
        .m_axi_mem_w                 (m11_m_axi_mem_w),
        .m_axi_mem_w_valid           (m11_m_axi_mem_w_valid),
        .m_axi_mem_w_ready           (m11_m_axi_mem_w_ready),
        .m_axi_mem_b                 (m11_m_axi_mem_b),
        .m_axi_mem_b_valid           (m11_m_axi_mem_b_valid),
        .m_axi_mem_b_ready           (m11_m_axi_mem_b_ready),
        .m_axi_mem_ar                (m11_m_axi_mem_ar),
        .m_axi_mem_ar_valid          (m11_m_axi_mem_ar_valid),
        .m_axi_mem_ar_ready          (m11_m_axi_mem_ar_ready),
        .m_axi_mem_r                 (m11_m_axi_mem_r),
        .m_axi_mem_r_valid           (m11_m_axi_mem_r_valid),
        .m_axi_mem_r_ready           (m11_m_axi_mem_r_ready),
        // AXI4-Lite ctrl to M13 (packed buses, clk_hipi)
        .m_axil_ctrl_aw              (m11_m_axil_ctrl_aw),
        .m_axil_ctrl_aw_valid        (m11_m_axil_ctrl_aw_valid),
        .m_axil_ctrl_aw_ready        (m11_m_axil_ctrl_aw_ready),
        .m_axil_ctrl_w               (m11_m_axil_ctrl_w),
        .m_axil_ctrl_w_valid         (m11_m_axil_ctrl_w_valid),
        .m_axil_ctrl_w_ready         (m11_m_axil_ctrl_w_ready),
        .m_axil_ctrl_b               (m11_m_axil_ctrl_b),
        .m_axil_ctrl_b_valid         (m11_m_axil_ctrl_b_valid),
        .m_axil_ctrl_b_ready         (m11_m_axil_ctrl_b_ready),
        .m_axil_ctrl_ar              (m11_m_axil_ctrl_ar),
        .m_axil_ctrl_ar_valid        (m11_m_axil_ctrl_ar_valid),
        .m_axil_ctrl_ar_ready        (m11_m_axil_ctrl_ar_ready),
        .m_axil_ctrl_r               (m11_m_axil_ctrl_r),
        .m_axil_ctrl_r_valid         (m11_m_axil_ctrl_r_valid),
        .m_axil_ctrl_r_ready         (m11_m_axil_ctrl_r_ready),
        // First-fault 168-bit -> M01 aggregator leg 4 (CDC-09)
        .first_fault_evt_payload_o   (m11_ff_payload),
        .first_fault_evt_valid_o     (m11_ff_valid),
        .first_fault_evt_ack_i       (m11_ff_ack),
        // Epoch broadcast (clk_hipi synced)
        .event_epoch_i               (epoch_broadcast_hipi),
        // Status
        .link_state_o                (m11_link_state),
        .link_status_snapshot_o      (m11_link_status_snapshot),
        // Fail-closed indicator (informational; unused at top)
        .fail_closed_paif_field_layout(m11_fail_closed)
    );

    // -----------------------------------------------------------------------
    // M12: hipi_mem_cdc_bridge
    // CDC clk_hipi->clk_mem for HIPI AXI4 bulk traffic (5 async FIFOs)
    // -----------------------------------------------------------------------
    hipi_mem_cdc_bridge u_hipi_mem_cdc_bridge (
        .clk_hipi                    (clk_hipi),
        .rst_hipi_n                  (rst_hipi_n),
        .clk_mem                     (clk_mem),
        .rst_mem_n                   (rst_mem_n),
        // Slave AXI4 (from M11, clk_hipi)
        .s_axi_aw                    (m11_m_axi_mem_aw),
        .s_axi_aw_valid              (m11_m_axi_mem_aw_valid),
        .s_axi_aw_ready              (m11_m_axi_mem_aw_ready),
        .s_axi_w                     (m11_m_axi_mem_w),
        .s_axi_w_valid               (m11_m_axi_mem_w_valid),
        .s_axi_w_ready               (m11_m_axi_mem_w_ready),
        .s_axi_b                     (m11_m_axi_mem_b),
        .s_axi_b_valid               (m11_m_axi_mem_b_valid),
        .s_axi_b_ready               (m11_m_axi_mem_b_ready),
        .s_axi_ar                    (m11_m_axi_mem_ar),
        .s_axi_ar_valid              (m11_m_axi_mem_ar_valid),
        .s_axi_ar_ready              (m11_m_axi_mem_ar_ready),
        .s_axi_r                     (m11_m_axi_mem_r),
        .s_axi_r_valid               (m11_m_axi_mem_r_valid),
        .s_axi_r_ready               (m11_m_axi_mem_r_ready),
        // Master AXI4 (to M10 m1, clk_mem) — packed format
        .m_axi_aw                    (m12_m_axi_aw),
        .m_axi_aw_valid              (m12_m_axi_aw_valid),
        .m_axi_aw_ready              (m12_m_axi_aw_ready),
        .m_axi_w                     (m12_m_axi_w),
        .m_axi_w_valid               (m12_m_axi_w_valid),
        .m_axi_w_ready               (m12_m_axi_w_ready),
        .m_axi_b                     (m12_m_axi_b),
        .m_axi_b_valid               (m12_m_axi_b_valid),
        .m_axi_b_ready               (m12_m_axi_b_ready),
        .m_axi_ar                    (m12_m_axi_ar),
        .m_axi_ar_valid              (m12_m_axi_ar_valid),
        .m_axi_ar_ready              (m12_m_axi_ar_ready),
        .m_axi_r                     (m12_m_axi_r),
        .m_axi_r_valid               (m12_m_axi_r_valid),
        .m_axi_r_ready               (m12_m_axi_r_ready),
        // First-fault -> M01 aggregator leg 5 (CDC-09)
        .first_fault_evt_payload_o   (m12_ff_payload),
        .first_fault_evt_valid_o     (m12_ff_valid),
        .first_fault_evt_ack_i       (m12_ff_ack),
        .event_epoch_i               (epoch_broadcast_hipi),
        .drain_request_i             (1'b0)               // no external drain request
    );

    // -----------------------------------------------------------------------
    // M13: hipi_ctrl_cdc_bridge
    // CDC clk_hipi->clk_sys for HIPI in-band AXI4-Lite control path
    // -----------------------------------------------------------------------
    hipi_ctrl_cdc_bridge u_hipi_ctrl_cdc_bridge (
        .clk_hipi                    (clk_hipi),
        .rst_hipi_n                  (rst_hipi_n),
        .clk_sys                     (clk_sys),
        .rst_sys_n                   (rst_sys_n),
        // AXI4-Lite slave (clk_hipi, from M11 unpacked ctrl bus)
        .s_axil_aw_addr              (m13_s_axil_aw_addr),
        .s_axil_aw_prot              (m13_s_axil_aw_prot),
        .s_axil_aw_valid             (m13_s_axil_aw_valid),
        .s_axil_aw_ready             (m13_s_axil_aw_ready),
        .s_axil_w_data               (m13_s_axil_w_data),
        .s_axil_w_strb               (m13_s_axil_w_strb),
        .s_axil_w_valid              (m13_s_axil_w_valid),
        .s_axil_w_ready              (m13_s_axil_w_ready),
        .s_axil_b_resp               (m13_s_axil_b_resp),
        .s_axil_b_valid              (m13_s_axil_b_valid),
        .s_axil_b_ready              (m13_s_axil_b_ready),
        .s_axil_ar_addr              (m13_s_axil_ar_addr),
        .s_axil_ar_prot              (m13_s_axil_ar_prot),
        .s_axil_ar_valid             (m13_s_axil_ar_valid),
        .s_axil_ar_ready             (m13_s_axil_ar_ready),
        .s_axil_r_data               (m13_s_axil_r_data),
        .s_axil_r_resp               (m13_s_axil_r_resp),
        .s_axil_r_valid              (m13_s_axil_r_valid),
        .s_axil_r_ready              (m13_s_axil_r_ready),
        // AXI4-Lite master (clk_sys) -> M06 ctrl_ingress_mux hipi_ctrl port
        .m_axil_aw_addr              (m13_m_axil_aw_addr),
        .m_axil_aw_prot              (m13_m_axil_aw_prot),
        .m_axil_aw_valid             (m13_m_axil_aw_valid),
        .m_axil_aw_ready             (m13_m_axil_aw_ready),
        .m_axil_w_data               (m13_m_axil_w_data),
        .m_axil_w_strb               (m13_m_axil_w_strb),
        .m_axil_w_valid              (m13_m_axil_w_valid),
        .m_axil_w_ready              (m13_m_axil_w_ready),
        .m_axil_b_resp               (m13_m_axil_b_resp),
        .m_axil_b_valid              (m13_m_axil_b_valid),
        .m_axil_b_ready              (m13_m_axil_b_ready),
        .m_axil_ar_addr              (m13_m_axil_ar_addr),
        .m_axil_ar_prot              (m13_m_axil_ar_prot),
        .m_axil_ar_valid             (m13_m_axil_ar_valid),
        .m_axil_ar_ready             (m13_m_axil_ar_ready),
        .m_axil_r_data               (m13_m_axil_r_data),
        .m_axil_r_resp               (m13_m_axil_r_resp),
        .m_axil_r_valid              (m13_m_axil_r_valid),
        .m_axil_r_ready              (m13_m_axil_r_ready),
        // Link event sideband
        .link_event_i                (m13_link_event_i),
        .link_event_o                (m13_link_event_o),
        // Link status snapshot (clk_hipi -> clk_sys)
        .link_status_snapshot_i      (m13_link_status_snapshot_i),
        .link_status_snapshot_o      (m13_link_status_snapshot_o),
        // Epoch broadcast (clk_hipi)
        .event_epoch_i               (epoch_broadcast_hipi),
        // First-fault event -> M01 aggregator (leg 5 payload; no valid port on M13)
        .first_fault_evt_payload_o   (m13_ff_payload)
    );

    // -----------------------------------------------------------------------
    // M14: dram_stack_controller
    // AXI4 slave from M10 s0; TSV master to M15; status/fault outputs
    // M10 s0 uses 4-bit awlen/arlen; M14 expects 4-bit len too
    // m15_tsv_wcheck_in [71:0]: driven by M14 tsv_wcheck output directly.
    // m14_tsv_rcheck declared [70:0]; M15 rcheck output is [71:0]; take [70:0].
    // -----------------------------------------------------------------------
    wire [71:0] m15_tsv_wcheck_in;   // driven by M14 .tsv_wcheck output
    wire [71:0] m15_tsv_rcheck_out;
    dram_stack_controller u_dram_stack_controller (
        .clk_mem              (clk_mem),
        .rst_mem_n            (rst_mem_n),
        // AXI4 slave (from M10 s0)
        .axi_awvalid          (m10_s0_awvalid),
        .axi_awready          (m10_s0_awready),
        .axi_awaddr           (m10_s0_awaddr),
        .axi_awid             (m10_s0_awid),
        .axi_awlen            (m10_s0_awlen),
        .axi_awsize           (m10_s0_awsize),
        .axi_awburst          (m10_s0_awburst),
        .axi_awcache          (m10_s0_awcache),
        .axi_awprot           (m10_s0_awprot),
        .axi_wvalid           (m10_s0_wvalid),
        .axi_wready           (m10_s0_wready),
        .axi_wdata            (m10_s0_wdata),
        .axi_wstrb            (m10_s0_wstrb),
        .axi_wlast            (m10_s0_wlast),
        .axi_bvalid           (m10_s0_bvalid),
        .axi_bready           (m10_s0_bready),
        .axi_bid              (m10_s0_bid),
        .axi_bresp            (m10_s0_bresp),
        .axi_arvalid          (m10_s0_arvalid),
        .axi_arready          (m10_s0_arready),
        .axi_araddr           (m10_s0_araddr),
        .axi_arid             (m10_s0_arid),
        .axi_arlen            (m10_s0_arlen),
        .axi_arsize           (m10_s0_arsize),
        .axi_arburst          (m10_s0_arburst),
        .axi_arcache          (m10_s0_arcache),
        .axi_arprot           (m10_s0_arprot),
        .axi_rvalid           (m10_s0_rvalid),
        .axi_rready           (m10_s0_rready),
        .axi_rid              (m10_s0_rid),
        .axi_rdata            (m10_s0_rdata),
        .axi_rresp            (m10_s0_rresp),
        .axi_rlast            (m10_s0_rlast),
        // TSV command to M15
        .tsv_cmd_valid        (m14_tsv_cmd_valid),
        .tsv_cmd_ready        (m14_tsv_cmd_ready),
        .tsv_cmd_op           (m14_tsv_cmd_op),
        .tsv_cmd_layer        (m14_tsv_cmd_layer),
        .tsv_cmd_group        (m14_tsv_cmd_group),
        .tsv_cmd_row          (m14_tsv_cmd_row),
        .tsv_cmd_column       (m14_tsv_cmd_column),
        .tsv_cmd_bank_en      (m14_tsv_cmd_bank_en),
        .tsv_cmd_tag          (m14_tsv_cmd_tag),
        .tsv_cmd_epoch        (m14_tsv_cmd_epoch),
        .tsv_wdata            (m14_tsv_wdata),
        .tsv_wmask            (m14_tsv_wmask),
        .tsv_wcheck           (m15_tsv_wcheck_in),    // OUTPUT from M14 [71:0]; feeds M15 directly
        // TSV response from M15
        .tsv_rdata            (m14_tsv_rdata),
        .tsv_rcheck           (m15_tsv_rcheck_out[70:0]),  // M15 rcheck 72-bit; take [70:0]
        .tsv_rvalid           (m14_tsv_rvalid),
        .tsv_rtag             (m14_tsv_rtag),
        .tsv_status_valid     (m14_tsv_status_valid),
        .tsv_status           (m14_tsv_status),
        // Thermal inputs from M15
        .temp_warn            (m14_temp_warn),
        .temp_crit            (m14_temp_crit),
        // Status outputs
        .init_done            (m14_init_done),
        .fault_irq            (m14_fault_irq),
        .first_fault_snapshot (m14_ff_snapshot)
    );

    // -----------------------------------------------------------------------
    // M15: dram_stack_blackbox
    // Behavioral DRAM model (MEM1G_4H sparse storage, DRAM_MODEL_V0_COMPAT)
    // TSV interface wired to M14.
    // m15_tsv_wcheck_in [71:0]: driven by M14 tsv_wcheck output directly.
    // m14_tsv_rcheck declared [70:0]; M15 rcheck output is [71:0]; take [70:0].
    // -----------------------------------------------------------------------
    assign m14_tsv_rcheck = m15_tsv_rcheck_out[70:0];   // drop MSB (ECC bit not in top wire)

    dram_stack_blackbox u_dram_stack_blackbox (
        .clk_mem              (clk_mem),
        .rst_mem_n            (rst_mem_n),
        // TSV command from M14
        .cmd_valid            (m14_tsv_cmd_valid),
        .cmd_ready            (m14_tsv_cmd_ready),
        .cmd_op               (m14_tsv_cmd_op),
        .cmd_layer            (m14_tsv_cmd_layer),
        .cmd_group            (m14_tsv_cmd_group),
        .cmd_row              (m14_tsv_cmd_row),
        .cmd_column           (m14_tsv_cmd_column),
        .cmd_bank_en          (m14_tsv_cmd_bank_en),
        .cmd_tag              (m14_tsv_cmd_tag),
        .cmd_epoch            (m14_tsv_cmd_epoch),
        // Write data
        .wdata                (m14_tsv_wdata),
        .wmask                (m14_tsv_wmask),
        .wcheck               (m15_tsv_wcheck_in),
        // Read data
        .rdata                (m14_tsv_rdata),
        .rcheck               (m15_tsv_rcheck_out),
        .rvalid               (m14_tsv_rvalid),
        .rtag                 (m14_tsv_rtag),
        // Status/alert
        .status_valid         (m14_tsv_status_valid),
        .status               (m14_tsv_status),
        // Thermal outputs to M14
        .temp_warn            (m14_temp_warn),
        .temp_crit            (m14_temp_crit)
    );

    // -----------------------------------------------------------------------
    // M16: jtag_tap_debug_gateway
    // IEEE 1149.1 TAP; AXI4-Lite master debug access (TCK->clk_sys CDC)
    // -----------------------------------------------------------------------
    jtag_tap_debug_gateway u_jtag_tap_debug_gateway (
        // JTAG interface (TCK domain)
        .TCK                   (tck),
        .TMS                   (tms),
        .TDI                   (tdi),
        .TDO                   (tdo),
        .tdo_oe                (tdo_oe),
        .TRST_n                (1'b1),          // tie high (OI-DFT-004: optional)
        // System interface (clk_sys)
        .clk_sys               (clk_sys),
        .rst_sys_n             (rst_sys_n),
        // AXI4-Lite master -> M06 sysdbg port
        .axi4l_m_awaddr        (m16_axi4l_awaddr),
        .axi4l_m_awvalid       (m16_axi4l_awvalid),
        .axi4l_m_awready       (m16_axi4l_awready),
        .axi4l_m_wdata         (m16_axi4l_wdata),
        .axi4l_m_wstrb         (m16_axi4l_wstrb),
        .axi4l_m_wvalid        (m16_axi4l_wvalid),
        .axi4l_m_wready        (m16_axi4l_wready),
        .axi4l_m_bresp         (m16_axi4l_bresp),
        .axi4l_m_bvalid        (m16_axi4l_bvalid),
        .axi4l_m_bready        (m16_axi4l_bready),
        .axi4l_m_araddr        (m16_axi4l_araddr),
        .axi4l_m_arvalid       (m16_axi4l_arvalid),
        .axi4l_m_arready       (m16_axi4l_arready),
        .axi4l_m_rdata         (m16_axi4l_rdata),
        .axi4l_m_rresp         (m16_axi4l_rresp),
        .axi4l_m_rvalid        (m16_axi4l_rvalid),
        .axi4l_m_rready        (m16_axi4l_rready),
        // Control interface
        .lifecycle_state       (lifecycle_state),
        .auth_result           (debug_auth_ok),
        .ingress_owner_jtag    (/* informational; M06 uses sysdbg_access_grant from M04 */),
        .por_n                 (por_n),
        // Instrument interface -> M17
        .instrument_tdr_out    (m16_instrument_tdr_out),
        .instrument_tdr_in     (m17_instrument_tdr_out),
        .instrument_sel        (m16_instrument_sel)
    );

    // -----------------------------------------------------------------------
    // M17: dft_scan_mbist_controller
    // DFT scan insertion control, OCC, MBIST arbitration
    // -----------------------------------------------------------------------
    dft_scan_mbist_controller u_dft_scan_mbist_controller (
        .clk                   (clk_sys),
        .rst_n                 (rst_sys_n),
        .scan_clk              (tck),           // ATE scan clock via TCK (OI-DFT-001)
        .scan_rst_n            (rst_sys_n),     // scan reset tied to sys reset (stub)
        // Scan interface (1-wide stubs; widths TBD per OI-DFT-001)
        .scan_enable           (/* unconnected: internal DFT control */),
        .scan_in               (1'b0),
        .scan_out              (/* unconnected */),
        // OCC bypass outputs (connect to clock bypass infrastructure — stub tie unused)
        .occ_clk_sys_bypass    (m17_occ_clk_sys_bypass),
        .occ_clk_gpgpu_bypass  (m17_occ_clk_gpgpu_bypass),
        .occ_clk_mem_bypass    (m17_occ_clk_mem_bypass),
        .occ_clk_hipi_bypass   (m17_occ_clk_hipi_bypass),
        .occ_capture_pulse     (m17_occ_capture_pulse),
        // MBIST interface (1-wide stubs)
        .mbist_start           (/* unconnected */),
        .mbist_done            (1'b0),
        .mbist_fail            (1'b0),
        .mbist_first_fail_addr (1'b0),
        .mbist_first_fail_data (1'b0),
        .mbist_multiple_fail   (1'b0),
        // Mode control
        .test_mode             (3'b001),        // default MISSION mode
        .test_mode_active      (m17_test_mode_active),
        .functional_clamp      (m17_functional_clamp),
        // Instrument access chain (from M16)
        .instrument_tdr_in     (m16_instrument_tdr_out),
        .instrument_tdr_out    (m17_instrument_tdr_out),
        .instrument_sel        (m16_instrument_sel),
        // System control
        .lifecycle_state       (lifecycle_state),
        .quiesce_done          (m06_quiescent),
        .test_epoch            (m17_test_epoch),
        .test_fault_sticky     (m17_test_fault_sticky)
    );

    // -----------------------------------------------------------------------
    // M18: multidie_stack_test_wrapper
    // IEEE 1838 multi-die stack test access (topology-gated stubs)
    // -----------------------------------------------------------------------
    multidie_stack_test_wrapper u_multidie_stack_test_wrapper (
        .clk                          (clk_mem),
        .rst_n                        (rst_mem_n),
        // Serial access
        .stack_tdi                    (m17_instrument_tdr_out),  // chain from M17
        .stack_tdo                    (m18_stack_tdo),
        .stack_tdo_oe                 (m18_stack_tdo_oe),
        // FPP interface (stub, width=1 TBD)
        .fpp_tx                       (/* unconnected */),
        .fpp_rx                       (1'b0),
        .fpp_clk                      (/* unconnected */),
        // TSV test interface
        .tsv_payload_loopback_en      (/* unconnected: DFT internal */),
        .tsv_mask_loopback_en         (/* unconnected */),
        .tsv_check_loopback_en        (/* unconnected */),
        .tsv_ctrl_loopback_en         (/* unconnected */),
        .tsv_loopback_result          (m18_tsv_loopback_result),
        .tsv_stuck_at_detected        (m18_tsv_stuck_at_detected),
        // Wrapper control
        .wrapper_bypass               (/* unconnected */),
        .wrapper_sel                  (/* unconnected */),
        .wrapper_shift_en             (/* unconnected */),
        .assembly_topology_id         (8'h06),    // 6-die stack (stub)
        .present_die_bitmap           (6'b111111), // all dies present (stub)
        // Instrument access (from M17)
        .instrument_tdr_in            (m17_instrument_tdr_out),
        .instrument_tdr_out           (/* final TDO chain terminus; unused at top */),
        .instrument_sel               (m16_instrument_sel),
        // System control
        .lifecycle_state              (lifecycle_state),
        .stack_test_active            (m18_stack_test_active),
        .stack_test_epoch             (m18_stack_test_epoch)
    );

    // =========================================================================
    // m01_first_fault_aggregator — inline logic block
    // 14 producers, 7 legs, 168-bit envelope, first-event-wins, hold-until-ack
    // Already implemented above (lines 709-825 of original file).
    // Leg mapping:
    //   Leg 0: M03 (m03_ff_payload epoch-nonzero)
    //   Leg 1: M04 (m04_ff_payload epoch-nonzero)
    //   Leg 2: M08 (m08_ff_valid_sys, clk_gpgpu->clk_sys 2FF)
    //   Leg 3: M12 (m12_ff_valid_sys, clk_hipi->clk_sys 2FF)
    //   Leg 4: M11 (m11_ff_valid_sys, clk_hipi->clk_sys 2FF)
    //   Leg 5: M13 (m13_ff_valid_sys, epoch-nonzero trigger)
    //   Leg 6: M14 (m14_fault_irq_sys, clk_mem->clk_sys 2FF)
    // Output: first_fault_valid, m05_ff_snapshot[167:0]
    // (implemented inline above — no additional block needed here)
    // =========================================================================

    // -----------------------------------------------------------------------
    // Derived top-level connections (assignments already declared above at
    // lines 830-838 in the original file; reproduced here as a cross-check
    // comment only — do not re-assign)
    // -----------------------------------------------------------------------
    // assign gpgpu_wrapper_ready = ... (line 832)
    // assign gpgpu_wg_done       = ... (line 831)
    // assign gpgpu_fault         = ... (line 830)
    // assign dram_init_valid     = ... (line 833)
    // assign dram_ras_fault      = ... (line 834)
    // assign hipi_link_ready     = ... (line 835)
    // assign irq                 = ... (line 838)

endmodule
// `default_nettype wire  // intentionally omitted
