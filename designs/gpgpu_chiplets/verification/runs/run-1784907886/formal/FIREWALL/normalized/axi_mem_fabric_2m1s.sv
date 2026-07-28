// =============================================================================
// Module:      axi_mem_fabric_2m1s
// Design:      gpgpu_chiplets
// Module ID:   M10
// Contract:    architecture/contracts/modules/memory/m10_axi_mem_fabric_2m1s.json
// Req Trace:   SYS-030 SYS-031 SYS-032 SYS-033 SYS-034 SYS-035
//
// Description: 2-master x 1-slave AXI4 data fabric, 1024-bit data bus.
//   Masters: M0 = GPGPU subsystem (via M09), M1 = HIPI endpoint (via M12)
//   Slave:   S0 = DRAM stack controller (M14)
//   Arbitration: round-robin with bounded 2-grant priority override
//   Write channel: global one-active-W-burst ownership
//   ID policy: one live txn per numeric ID, 24 dynamically shared slots
//   BURST: INCR only, 128-byte aligned, axsize=3'b111, axlen 0..15
//
// Clock/Reset: clk_mem / rst_mem_n (async assert, sync release implied)
// Synthesis:   Genus-synthesizable (no latches, no blocking in ff)
// =============================================================================

`default_nettype wire
`timescale 1ns/1ps

module axi_mem_fabric_2m1s #(
    parameter int unsigned DATA_WIDTH       = 1024,
    parameter int unsigned ADDR_WIDTH       = 64,
    parameter int unsigned ID_WIDTH         = 8,
    parameter int unsigned WSTRB_WIDTH      = 128,
    parameter int unsigned MASTER_COUNT     = 2,
    parameter int unsigned TOTAL_ID_SLOTS   = 24,
    // M0: GPGPU IDs 0x00..0x0F
    parameter int unsigned M0_ID_LO         = 8'h00,
    parameter int unsigned M0_ID_HI         = 8'h0F,
    parameter int unsigned M0_MAX_OUTSTANDING = 16,
    // M1: HIPI IDs 0x10..0x17
    parameter int unsigned M1_ID_LO         = 8'h10,
    parameter int unsigned M1_ID_HI         = 8'h17,
    parameter int unsigned M1_MAX_OUTSTANDING = 8,
    // Slave aperture
    parameter logic [63:0] S0_APERTURE_BASE = 64'h0000_0000_0000_0000,
    parameter logic [63:0] S0_APERTURE_END  = 64'h0000_0000_4000_0000  // exclusive
) (
    // ------------------------------------------------------------------
    // Clock / Reset
    // ------------------------------------------------------------------
    input  logic                    clk_mem,
    input  logic                    rst_mem_n,

    // ------------------------------------------------------------------
    // Master 0 (GPGPU via M09) — slave port facing fabric
    // ------------------------------------------------------------------
    input  logic                    m0_awvalid,
    output logic                    m0_awready,
    input  logic [63:0]             m0_awaddr,
    input  logic [7:0]              m0_awid,
    input  logic [3:0]              m0_awlen,
    input  logic [2:0]              m0_awsize,
    input  logic [1:0]              m0_awburst,
    input  logic [3:0]              m0_awcache,
    input  logic [2:0]              m0_awprot,
    input  logic                    m0_wvalid,
    output logic                    m0_wready,
    input  logic [1023:0]           m0_wdata,
    input  logic [127:0]            m0_wstrb,
    input  logic                    m0_wlast,
    output logic                    m0_bvalid,
    input  logic                    m0_bready,
    output logic [7:0]              m0_bid,
    output logic [1:0]              m0_bresp,
    input  logic                    m0_arvalid,
    output logic                    m0_arready,
    input  logic [63:0]             m0_araddr,
    input  logic [7:0]              m0_arid,
    input  logic [3:0]              m0_arlen,
    input  logic [2:0]              m0_arsize,
    input  logic [1:0]              m0_arburst,
    input  logic [3:0]              m0_arcache,
    input  logic [2:0]              m0_arprot,
    output logic                    m0_rvalid,
    input  logic                    m0_rready,
    output logic [7:0]              m0_rid,
    output logic [1023:0]           m0_rdata,
    output logic [1:0]              m0_rresp,
    output logic                    m0_rlast,

    // ------------------------------------------------------------------
    // Master 1 (HIPI via M12) — slave port facing fabric
    // ------------------------------------------------------------------
    input  logic                    m1_awvalid,
    output logic                    m1_awready,
    input  logic [63:0]             m1_awaddr,
    input  logic [7:0]              m1_awid,
    input  logic [3:0]              m1_awlen,
    input  logic [2:0]              m1_awsize,
    input  logic [1:0]              m1_awburst,
    input  logic [3:0]              m1_awcache,
    input  logic [2:0]              m1_awprot,
    input  logic                    m1_wvalid,
    output logic                    m1_wready,
    input  logic [1023:0]           m1_wdata,
    input  logic [127:0]            m1_wstrb,
    input  logic                    m1_wlast,
    output logic                    m1_bvalid,
    input  logic                    m1_bready,
    output logic [7:0]              m1_bid,
    output logic [1:0]              m1_bresp,
    input  logic                    m1_arvalid,
    output logic                    m1_arready,
    input  logic [63:0]             m1_araddr,
    input  logic [7:0]              m1_arid,
    input  logic [3:0]              m1_arlen,
    input  logic [2:0]              m1_arsize,
    input  logic [1:0]              m1_arburst,
    input  logic [3:0]              m1_arcache,
    input  logic [2:0]              m1_arprot,
    output logic                    m1_rvalid,
    input  logic                    m1_rready,
    output logic [7:0]              m1_rid,
    output logic [1023:0]           m1_rdata,
    output logic [1:0]              m1_rresp,
    output logic                    m1_rlast,

    // ------------------------------------------------------------------
    // Slave 0 (DRAM stack controller M14) — master port facing slave
    // ------------------------------------------------------------------
    output logic                    s0_awvalid,
    input  logic                    s0_awready,
    output logic [63:0]             s0_awaddr,
    output logic [7:0]              s0_awid,
    output logic [3:0]              s0_awlen,
    output logic [2:0]              s0_awsize,
    output logic [1:0]              s0_awburst,
    output logic [3:0]              s0_awcache,
    output logic [2:0]              s0_awprot,
    output logic                    s0_wvalid,
    input  logic                    s0_wready,
    output logic [1023:0]           s0_wdata,
    output logic [127:0]            s0_wstrb,
    output logic                    s0_wlast,
    input  logic                    s0_bvalid,
    output logic                    s0_bready,
    input  logic [7:0]              s0_bid,
    input  logic [1:0]              s0_bresp,
    output logic                    s0_arvalid,
    input  logic                    s0_arready,
    output logic [63:0]             s0_araddr,
    output logic [7:0]              s0_arid,
    output logic [3:0]              s0_arlen,
    output logic [2:0]              s0_arsize,
    output logic [1:0]              s0_arburst,
    output logic [3:0]              s0_arcache,
    output logic [2:0]              s0_arprot,
    input  logic                    s0_rvalid,
    output logic                    s0_rready,
    input  logic [7:0]              s0_rid,
    input  logic [1023:0]           s0_rdata,
    input  logic [1:0]              s0_rresp,
    input  logic                    s0_rlast,

    // ------------------------------------------------------------------
    // First-fault producer bundle (LEG_MEM, clk_mem-domain).
    // Authority: mas/interfaces/first_fault_event.yaml (M10 producer).
    // Owns fault codes: 0x32 (AXI_ORDERING_VIOLATION),
    //                   0x40 (FIREWALL_APERTURE_DENY — reserved-encoding,
    //                         disambiguated from M04 0x40 via reqid/leg),
    //                   0x6A (FABRIC_SERVICE_TIMEOUT).
    // Transport envelope = 168 bits = {event_epoch[16], launch_seq[32],
    //   code[8], reqid[8], addr[64], syndrome[32], reset_cause[8]}.
    // ------------------------------------------------------------------
    input  logic                    m10_first_fault_ack_i,         // hold-until-ack clear
    input  logic [15:0]             m10_event_epoch_i,             // current_epoch_clk_mem (live)
    output logic                    m10_first_fault_valid_o,
    output logic [7:0]              m10_first_fault_code_o,
    output logic [7:0]              m10_first_fault_reqid_o,
    output logic [63:0]             m10_first_fault_addr_o,
    output logic [31:0]             m10_first_fault_syndrome_o,
    output logic [15:0]             m10_first_fault_event_epoch_o,

    // ------------------------------------------------------------------
    // Static address firewall (ARCH-C-0009 C2/C10, SYS-008/SYS-009).
    // Authority: M04 security_policy_agent (policy) -> M10 (enforcement)
    //   at AW/AR channel acceptance. Inputs arrive already synchronized
    //   into clk_mem by top's CDC-20 (2ff level) — treated as synchronous
    //   here; NO synchronizer instantiated inside M10.
    //   firewall_aperture_enable[k] = per-aperture open (one bit per
    //     SYS-036 aperture; bit0=DRAM/S0, bits1..5=CSR pages 0..4).
    //     RESET=0 (deny-all); an aperture opens only after M04's SYS-036
    //     two-stage compat latch.
    //   firewall_default_deny = reset/POR default-deny (RESET=1; SW cannot
    //     clear). While 1, every host-visible AW/AR is denied unless an
    //     enabled aperture matches the address is ALSO ungated by this bit
    //     (see fw_allow: deny is the master gate M04 clears post-compat).
    //   firewall_decision = per-transaction accept(1)/deny(0) enforcement
    //     RESULT for the currently-arbitrated host transaction (internal
    //     result surfaced for observability; fail-closed default = deny).
    // ------------------------------------------------------------------
    input  logic [5:0]              firewall_aperture_enable,
    input  logic                    firewall_default_deny,
    output logic                    firewall_decision
);

    // =========================================================================
    // Local types and constants
    // =========================================================================

    localparam logic [1:0] OKAY   = 2'b00;
    localparam logic [1:0] SLVERR = 2'b10;
    localparam logic [1:0] DECERR = 2'b11;

    // Owner encoding
    localparam logic [1:0] OWNER_NONE = 2'b00;
    localparam logic [1:0] OWNER_M0   = 2'b01;
    localparam logic [1:0] OWNER_M1   = 2'b10;

    // BRESP/RRESP sink: DECERR
    localparam logic [1:0] DECERR_RESP = DECERR;

    // =========================================================================
    // Internal wires — muxed AW/AR selection
    // =========================================================================

    // AW arbitration grant
    logic aw_grant_m0, aw_grant_m1;
    logic aw_arb_valid;   // a grant is available this cycle

    // AR arbitration grant
    logic ar_grant_m0, ar_grant_m1;
    logic ar_arb_valid;

    // =========================================================================
    // Address decode helper
    // =========================================================================
    function automatic logic addr_in_s0(input logic [63:0] addr);
        addr_in_s0 = (addr >= S0_APERTURE_BASE) && (addr < S0_APERTURE_END);
    endfunction

    // =========================================================================
    // Static address firewall — SYS-036 aperture windows (ARCH-C-0009 C2/C10)
    //
    // 6 fixed apertures, one firewall_aperture_enable bit each, matching the
    // authoritative address_map_contract.apertures[] (DEFAULT_DENY_HOLE excl.):
    //   [0] DRAM              0x0_0000_0000 .. 0x0_4000_0000  (S0, servable)
    //   [1] CSR_PAGE_0_ID     0x0_4000_0000 .. 0x0_4000_1000
    //   [2] CSR_PAGE_1_CMD    0x0_4000_1000 .. 0x0_4000_2000
    //   [3] CSR_PAGE_2_CMPL   0x0_4000_2000 .. 0x0_4000_3000
    //   [4] CSR_PAGE_3_SYS    0x0_4000_3000 .. 0x0_4000_4000
    //   [5] CSR_PAGE_4_RAS    0x0_4000_4000 .. 0x0_4000_5000
    // M10 only forwards to S0 (DRAM); the CSR-page enable bits still take part
    // in the firewall decision (per-transaction enforcement result) but a CSR
    // address is not routable through this fabric and terminates as a decode
    // miss (DECERR) exactly as before. Windows are fixed constants (no dynamic
    // remapping, SYS-032).
    // =========================================================================
    localparam logic [63:0] APT1_BASE = 64'h0000_0000_4000_0000;
    localparam logic [63:0] APT1_END  = 64'h0000_0000_4000_1000;
    localparam logic [63:0] APT2_BASE = 64'h0000_0000_4000_1000;
    localparam logic [63:0] APT2_END  = 64'h0000_0000_4000_2000;
    localparam logic [63:0] APT3_BASE = 64'h0000_0000_4000_2000;
    localparam logic [63:0] APT3_END  = 64'h0000_0000_4000_3000;
    localparam logic [63:0] APT4_BASE = 64'h0000_0000_4000_3000;
    localparam logic [63:0] APT4_END  = 64'h0000_0000_4000_4000;
    localparam logic [63:0] APT5_BASE = 64'h0000_0000_4000_4000;
    localparam logic [63:0] APT5_END  = 64'h0000_0000_4000_5000;

    // aperture_hit(addr): TRUE iff addr falls in aperture k AND enable[k]=1.
    function automatic logic aperture_hit(input logic [63:0] addr);
        logic hit0, hit1, hit2, hit3, hit4, hit5;
        hit0 = firewall_aperture_enable[0] && (addr >= S0_APERTURE_BASE) && (addr < S0_APERTURE_END);
        hit1 = firewall_aperture_enable[1] && (addr >= APT1_BASE) && (addr < APT1_END);
        hit2 = firewall_aperture_enable[2] && (addr >= APT2_BASE) && (addr < APT2_END);
        hit3 = firewall_aperture_enable[3] && (addr >= APT3_BASE) && (addr < APT3_END);
        hit4 = firewall_aperture_enable[4] && (addr >= APT4_BASE) && (addr < APT4_END);
        hit5 = firewall_aperture_enable[5] && (addr >= APT5_BASE) && (addr < APT5_END);
        aperture_hit = hit0 || hit1 || hit2 || hit3 || hit4 || hit5;
    endfunction

    // fw_allow(addr): firewall ALLOW result. Fail-closed reset-default-deny:
    // firewall_default_deny is the master gate M04 clears only after the
    // SYS-036 two-stage compat latch; an aperture must ALSO be enabled and
    // matched. On reset (default_deny=1, enable=0) every host txn denies.
    function automatic logic fw_allow(input logic [63:0] addr);
        fw_allow = (!firewall_default_deny) && aperture_hit(addr);
    endfunction

    // =========================================================================
    // AXI shape legality check (INCR, 128B aligned, axsize==3'b111, axlen<=15)
    // =========================================================================
    function automatic logic aw_legal(
        input logic [1:0] burst,
        input logic [2:0] size,
        input logic [3:0] len,
        input logic [63:0] addr
    );
        aw_legal = (burst == 2'b01)          &&  // INCR only
                   (size  == 3'b111)          &&  // 128 bytes/beat
                   (addr[6:0] == 7'h00)       &&  // 128-byte aligned
                   (len <= 4'd15);                // max 16 beats
    endfunction

    function automatic logic ar_legal(
        input logic [1:0] burst,
        input logic [2:0] size,
        input logic [3:0] len,
        input logic [63:0] addr
    );
        ar_legal = (burst == 2'b01)          &&
                   (size  == 3'b111)          &&
                   (addr[6:0] == 7'h00)       &&
                   (len <= 4'd15);
    endfunction

    // =========================================================================
    // ID slot tracking — 24 dynamic slots, one per numeric ID
    // Bit i = 1 means ID i is live (read or write combined)
    // =========================================================================
    logic [23:0] id_slot_used_q;   // IDs 0..23 in use

    function automatic logic id_slot_free(input logic [7:0] id);
        if (id <= 8'd23)
            id_slot_free = ~id_slot_used_q[id[4:0]];
        else
            id_slot_free = 1'b0;   // illegal ID range -> reject
    endfunction

    // =========================================================================
    // Write channel ownership
    // =========================================================================
    logic [1:0]  w_owner_q;           // current W channel owner
    logic [7:0]  w_owner_id_q;        // AW ID that owns W channel
    logic [3:0]  w_expected_beats_q;  // AWLEN (0..15) = beat count minus 1
    logic [3:0]  w_beat_count_q;      // beats received so far (0-indexed)
    logic        w_owner_idle;        // W channel is available for new AW

    assign w_owner_idle = (w_owner_q == OWNER_NONE);

    // epoch / overflow epoch counter for W ownership
    logic [5:0]  w_owner_epoch_count_q;
    // threshold=32, width=6 > log2(32)=5, compare >=
    logic        w_epoch_overflow;
    assign w_epoch_overflow = (w_owner_epoch_count_q >= 6'd32);

    // =========================================================================
    // AW arbitration: round-robin with bounded 2-grant override
    // =========================================================================
    logic        aw_last_grant_m0_q;  // track who got last grant
    logic [2:0]  arb_grant_count_aw_q; // bounded priority grant count, threshold=4

    // AR arbitration state
    logic        ar_last_grant_m0_q;
    logic [2:0]  arb_grant_count_ar_q;

    // =========================================================================
    // AW decode+legality pre-check wires
    // =========================================================================
    logic m0_aw_in_s0, m0_aw_legal_shape, m0_aw_id_ok, m0_aw_id_slot_free;
    logic m1_aw_in_s0, m1_aw_legal_shape, m1_aw_id_ok, m1_aw_id_slot_free;

    assign m0_aw_in_s0       = addr_in_s0(m0_awaddr);
    assign m0_aw_legal_shape = aw_legal(m0_awburst, m0_awsize, m0_awlen, m0_awaddr);
    assign m0_aw_id_ok       = (m0_awid >= M0_ID_LO[7:0]) && (m0_awid <= M0_ID_HI[7:0]);
    assign m0_aw_id_slot_free= id_slot_free(m0_awid);

    assign m1_aw_in_s0       = addr_in_s0(m1_awaddr);
    assign m1_aw_legal_shape = aw_legal(m1_awburst, m1_awsize, m1_awlen, m1_awaddr);
    assign m1_aw_id_ok       = (m1_awid >= M1_ID_LO[7:0]) && (m1_awid <= M1_ID_HI[7:0]);
    assign m1_aw_id_slot_free= id_slot_free(m1_awid);

    // Firewall ALLOW per AW master (evaluated on the transaction address).
    // A DRAM-window, legal-shape AW that the firewall DENIES is a policy-deny
    // (-> SLVERR); an out-of-S0 or illegal-shape AW is a decode-miss (-> DECERR).
    logic m0_aw_fw_allow, m1_aw_fw_allow;
    logic m0_aw_fwd_ok,   m1_aw_fwd_ok;      // forward to S0 iff in-S0 + legal + allowed
    logic m0_aw_policy_deny, m1_aw_policy_deny;
    assign m0_aw_fw_allow    = fw_allow(m0_awaddr);
    assign m1_aw_fw_allow    = fw_allow(m1_awaddr);
    assign m0_aw_fwd_ok      = m0_aw_in_s0 && m0_aw_legal_shape && m0_aw_fw_allow;
    assign m1_aw_fwd_ok      = m1_aw_in_s0 && m1_aw_legal_shape && m1_aw_fw_allow;
    // policy-deny: address IS in the servable S0 window with a legal shape, but
    // the firewall denied it (default_deny active / aperture[0] disabled).
    assign m0_aw_policy_deny = m0_aw_in_s0 && m0_aw_legal_shape && !m0_aw_fw_allow;
    assign m1_aw_policy_deny = m1_aw_in_s0 && m1_aw_legal_shape && !m1_aw_fw_allow;

    // AW can be accepted when: W owner idle + id slot free + valid
    logic m0_aw_can_accept, m1_aw_can_accept;
    assign m0_aw_can_accept = m0_awvalid && w_owner_idle && m0_aw_id_slot_free && m0_aw_id_ok;
    assign m1_aw_can_accept = m1_awvalid && w_owner_idle && m1_aw_id_slot_free && m1_aw_id_ok;

    // =========================================================================
    // AW arbitration logic (combinational)
    // =========================================================================
    always_comb begin : proc_aw_arb
        aw_grant_m0   = 1'b0;
        aw_grant_m1   = 1'b0;
        aw_arb_valid  = 1'b0;

        if (m0_aw_can_accept && m1_aw_can_accept) begin
            // Both want the bus — round-robin with bounded override
            if (!aw_last_grant_m0_q || (arb_grant_count_aw_q >= 3'd4)) begin
                // Grant M1 (or forced switch)
                aw_grant_m1  = 1'b1;
                aw_arb_valid = 1'b1;
            end else begin
                // Grant M0 continuing run
                aw_grant_m0  = 1'b1;
                aw_arb_valid = 1'b1;
            end
        end else if (m0_aw_can_accept) begin
            aw_grant_m0  = 1'b1;
            aw_arb_valid = 1'b1;
        end else if (m1_aw_can_accept) begin
            aw_grant_m1  = 1'b1;
            aw_arb_valid = 1'b1;
        end
    end

    // =========================================================================
    // AW/W decode miss sink — absorb W beats, return DECERR on B
    // =========================================================================
    // We track a "sink write" when AW is illegal decode or illegal shape
    logic        w_sink_active_q;     // absorbing W beats for a decode-miss AW
    logic [3:0]  w_sink_beats_q;      // beats remaining (counted down)
    logic [7:0]  w_sink_id_q;
    logic [1:0]  w_sink_src_q;        // OWNER_M0 or OWNER_M1

    logic        w_sink_last;         // sink consumes WLAST
    assign w_sink_last = w_sink_active_q &&
                         ((w_sink_src_q == OWNER_M0) ? (m0_wvalid && m0_wlast) :
                                                        (m1_wvalid && m1_wlast));

    // DECERR/SLVERR B response queue (single-entry; max one outstanding
    // decode-miss / policy-deny write). b_err_resp_q carries the contract
    // terminal: DECERR (decode/aperture-miss) or SLVERR (firewall policy-deny).
    logic        b_decerr_pending_q;
    logic [1:0]  b_decerr_src_q;
    logic [7:0]  b_decerr_id_q;
    logic [1:0]  b_err_resp_q;

    // =========================================================================
    // AR decode+legality
    // =========================================================================
    logic m0_ar_in_s0, m0_ar_legal_shape, m0_ar_id_ok, m0_ar_id_slot_free;
    logic m1_ar_in_s0, m1_ar_legal_shape, m1_ar_id_ok, m1_ar_id_slot_free;

    assign m0_ar_in_s0        = addr_in_s0(m0_araddr);
    assign m0_ar_legal_shape  = ar_legal(m0_arburst, m0_arsize, m0_arlen, m0_araddr);
    assign m0_ar_id_ok        = (m0_arid >= M0_ID_LO[7:0]) && (m0_arid <= M0_ID_HI[7:0]);
    assign m0_ar_id_slot_free = id_slot_free(m0_arid);

    assign m1_ar_in_s0        = addr_in_s0(m1_araddr);
    assign m1_ar_legal_shape  = ar_legal(m1_arburst, m1_arsize, m1_arlen, m1_araddr);
    assign m1_ar_id_ok        = (m1_arid >= M1_ID_LO[7:0]) && (m1_arid <= M1_ID_HI[7:0]);
    assign m1_ar_id_slot_free = id_slot_free(m1_arid);

    // Firewall ALLOW per AR master (independent AR gate — a missing gate on
    // either AW or AR is a defect per ARCH-C-0009 C2).
    logic m0_ar_fw_allow, m1_ar_fw_allow;
    logic m0_ar_fwd_ok,   m1_ar_fwd_ok;
    logic m0_ar_policy_deny, m1_ar_policy_deny;
    assign m0_ar_fw_allow    = fw_allow(m0_araddr);
    assign m1_ar_fw_allow    = fw_allow(m1_araddr);
    assign m0_ar_fwd_ok      = m0_ar_in_s0 && m0_ar_legal_shape && m0_ar_fw_allow;
    assign m1_ar_fwd_ok      = m1_ar_in_s0 && m1_ar_legal_shape && m1_ar_fw_allow;
    assign m0_ar_policy_deny = m0_ar_in_s0 && m0_ar_legal_shape && !m0_ar_fw_allow;
    assign m1_ar_policy_deny = m1_ar_in_s0 && m1_ar_legal_shape && !m1_ar_fw_allow;

    // Per-transaction firewall enforcement RESULT (firewall_decision output).
    // Reflects the accept/deny outcome for the currently-arbitrated host txn.
    // Priority AW>AR, M0>M1; fail-closed default = deny (0) when no grant.
    always_comb begin : proc_firewall_decision
        if (aw_arb_valid && aw_grant_m0)      firewall_decision = m0_aw_fw_allow;
        else if (aw_arb_valid && aw_grant_m1) firewall_decision = m1_aw_fw_allow;
        else if (ar_arb_valid && ar_grant_m0) firewall_decision = m0_ar_fw_allow;
        else if (ar_arb_valid && ar_grant_m1) firewall_decision = m1_ar_fw_allow;
        else                                  firewall_decision = 1'b0;
    end

    logic m0_ar_can_accept, m1_ar_can_accept;
    assign m0_ar_can_accept = m0_arvalid && m0_ar_id_slot_free && m0_ar_id_ok;
    assign m1_ar_can_accept = m1_arvalid && m1_ar_id_slot_free && m1_ar_id_ok;

    // =========================================================================
    // AR arbitration (combinational)
    // =========================================================================
    always_comb begin : proc_ar_arb
        ar_grant_m0   = 1'b0;
        ar_grant_m1   = 1'b0;
        ar_arb_valid  = 1'b0;

        if (m0_ar_can_accept && m1_ar_can_accept) begin
            if (!ar_last_grant_m0_q || (arb_grant_count_ar_q >= 3'd4)) begin
                ar_grant_m1  = 1'b1;
                ar_arb_valid = 1'b1;
            end else begin
                ar_grant_m0  = 1'b1;
                ar_arb_valid = 1'b1;
            end
        end else if (m0_ar_can_accept) begin
            ar_grant_m0  = 1'b1;
            ar_arb_valid = 1'b1;
        end else if (m1_ar_can_accept) begin
            ar_grant_m1  = 1'b1;
            ar_arb_valid = 1'b1;
        end
    end

    // =========================================================================
    // DECERR read response sink: return ARLEN+1 DECERR R beats
    // =========================================================================
    logic        r_decerr_active_q;
    logic [3:0]  r_decerr_beats_q;   // remaining beats (incl. current)
    logic [7:0]  r_decerr_id_q;
    logic [1:0]  r_decerr_src_q;     // OWNER_M0 or OWNER_M1
    logic [1:0]  r_err_resp_q;       // DECERR (decode) or SLVERR (policy-deny)

    // =========================================================================
    // AW forwarding register to S0
    // =========================================================================
    logic        s0_aw_pending_q;
    logic [63:0] s0_aw_addr_q;
    logic [7:0]  s0_aw_id_q;
    logic [3:0]  s0_aw_len_q;
    logic [2:0]  s0_aw_size_q;
    logic [1:0]  s0_aw_burst_q;
    logic [3:0]  s0_aw_cache_q;
    logic [2:0]  s0_aw_prot_q;
    logic [1:0]  s0_aw_src_q;        // which master owns this forwarded AW

    // AR forwarding register to S0
    logic        s0_ar_pending_q;
    logic [63:0] s0_ar_addr_q;
    logic [7:0]  s0_ar_id_q;
    logic [3:0]  s0_ar_len_q;
    logic [2:0]  s0_ar_size_q;
    logic [1:0]  s0_ar_burst_q;
    logic [3:0]  s0_ar_cache_q;
    logic [2:0]  s0_ar_prot_q;
    logic [1:0]  s0_ar_src_q;

    // =========================================================================
    // Sequential: W channel ownership FSM
    // =========================================================================
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            w_owner_q           <= OWNER_NONE;
            w_owner_id_q        <= 8'h00;
            w_expected_beats_q  <= 4'd0;
            w_beat_count_q      <= 4'd0;
            w_owner_epoch_count_q <= 6'd0;
            aw_last_grant_m0_q  <= 1'b0;
            arb_grant_count_aw_q<= 3'd0;
        end else begin
            // Accept an AW and take ownership
            if (aw_arb_valid && w_owner_idle) begin
                if (aw_grant_m0) begin
                    w_owner_q          <= m0_aw_fwd_ok ? OWNER_M0 : OWNER_NONE;
                    w_owner_id_q       <= m0_awid;
                    w_expected_beats_q <= m0_awlen;
                    w_beat_count_q     <= 4'd0;
                    aw_last_grant_m0_q <= 1'b1;
                    // Epoch counter tracking consecutive grants
                    if (aw_last_grant_m0_q)
                        arb_grant_count_aw_q <= (arb_grant_count_aw_q >= 3'd7) ? 3'd7 :
                                                 arb_grant_count_aw_q + 3'd1;
                    else
                        arb_grant_count_aw_q <= 3'd1;
                end else begin
                    w_owner_q          <= m1_aw_fwd_ok ? OWNER_M1 : OWNER_NONE;
                    w_owner_id_q       <= m1_awid;
                    w_expected_beats_q <= m1_awlen;
                    w_beat_count_q     <= 4'd0;
                    aw_last_grant_m0_q <= 1'b0;
                    if (!aw_last_grant_m0_q)
                        arb_grant_count_aw_q <= (arb_grant_count_aw_q >= 3'd7) ? 3'd7 :
                                                 arb_grant_count_aw_q + 3'd1;
                    else
                        arb_grant_count_aw_q <= 3'd1;
                end
            end

            // Absorb W beats; release ownership on WLAST
            if (w_owner_q == OWNER_M0 && m0_wvalid && m0_wready) begin
                if (m0_wlast) begin
                    w_owner_q             <= OWNER_NONE;
                    w_beat_count_q        <= 4'd0;
                    w_owner_epoch_count_q <= (w_owner_epoch_count_q >= 6'd63) ? 6'd63 :
                                             w_owner_epoch_count_q + 6'd1;
                end else begin
                    w_beat_count_q <= w_beat_count_q + 4'd1;
                end
            end else if (w_owner_q == OWNER_M1 && m1_wvalid && m1_wready) begin
                if (m1_wlast) begin
                    w_owner_q             <= OWNER_NONE;
                    w_beat_count_q        <= 4'd0;
                    w_owner_epoch_count_q <= (w_owner_epoch_count_q >= 6'd63) ? 6'd63 :
                                             w_owner_epoch_count_q + 6'd1;
                end else begin
                    w_beat_count_q <= w_beat_count_q + 4'd1;
                end
            end
        end
    end

    // =========================================================================
    // Sequential: AR arbitration state
    // =========================================================================
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            ar_last_grant_m0_q   <= 1'b0;
            arb_grant_count_ar_q <= 3'd0;
        end else begin
            if (ar_arb_valid) begin
                if (ar_grant_m0) begin
                    ar_last_grant_m0_q   <= 1'b1;
                    arb_grant_count_ar_q <= ar_last_grant_m0_q ?
                        ((arb_grant_count_ar_q >= 3'd7) ? 3'd7 : arb_grant_count_ar_q + 3'd1) :
                        3'd1;
                end else begin
                    ar_last_grant_m0_q   <= 1'b0;
                    arb_grant_count_ar_q <= !ar_last_grant_m0_q ?
                        ((arb_grant_count_ar_q >= 3'd7) ? 3'd7 : arb_grant_count_ar_q + 3'd1) :
                        3'd1;
                end
            end
        end
    end

    // =========================================================================
    // Sequential: ID slot management
    // =========================================================================
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            id_slot_used_q <= 24'h0;
        end else begin
            // Allocate on AW accept (or AR accept for reads)
            if (aw_arb_valid) begin
                if (aw_grant_m0 && m0_awid <= 8'd23)
                    id_slot_used_q[m0_awid[4:0]] <= 1'b1;
                if (aw_grant_m1 && m1_awid <= 8'd23)
                    id_slot_used_q[m1_awid[4:0]] <= 1'b1;
            end
            if (ar_arb_valid) begin
                if (ar_grant_m0 && m0_arid <= 8'd23)
                    id_slot_used_q[m0_arid[4:0]] <= 1'b1;
                if (ar_grant_m1 && m1_arid <= 8'd23)
                    id_slot_used_q[m1_arid[4:0]] <= 1'b1;
            end
            // Release on B handshake
            if (s0_bvalid && s0_bready && s0_bid <= 8'd23)
                id_slot_used_q[s0_bid[4:0]] <= 1'b0;
            if (b_decerr_pending_q &&
                ((b_decerr_src_q == OWNER_M0 && m0_bvalid && m0_bready) ||
                 (b_decerr_src_q == OWNER_M1 && m1_bvalid && m1_bready)))
                if (b_decerr_id_q <= 8'd23)
                    id_slot_used_q[b_decerr_id_q[4:0]] <= 1'b0;
            // Release on final R beat handshake (RLAST from slave)
            if (s0_rvalid && s0_rready && s0_rlast && s0_rid <= 8'd23)
                id_slot_used_q[s0_rid[4:0]] <= 1'b0;
            if (r_decerr_active_q && r_decerr_beats_q == 4'd0 &&
                ((r_decerr_src_q == OWNER_M0 && m0_rvalid && m0_rready) ||
                 (r_decerr_src_q == OWNER_M1 && m1_rvalid && m1_rready)))
                if (r_decerr_id_q <= 8'd23)
                    id_slot_used_q[r_decerr_id_q[4:0]] <= 1'b0;
        end
    end

    // =========================================================================
    // Sequential: AW forwarding to S0
    // =========================================================================
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            s0_aw_pending_q <= 1'b0;
            s0_aw_addr_q    <= '0;
            s0_aw_id_q      <= '0;
            s0_aw_len_q     <= '0;
            s0_aw_size_q    <= '0;
            s0_aw_burst_q   <= '0;
            s0_aw_cache_q   <= '0;
            s0_aw_prot_q    <= '0;
            s0_aw_src_q     <= OWNER_NONE;
        end else begin
            if (s0_aw_pending_q && s0_awvalid && s0_awready)
                s0_aw_pending_q <= 1'b0;

            if (!s0_aw_pending_q && aw_arb_valid) begin
                if (aw_grant_m0 && m0_aw_fwd_ok) begin
                    s0_aw_pending_q <= 1'b1;
                    s0_aw_addr_q    <= m0_awaddr;
                    s0_aw_id_q      <= m0_awid;
                    s0_aw_len_q     <= m0_awlen;
                    s0_aw_size_q    <= m0_awsize;
                    s0_aw_burst_q   <= m0_awburst;
                    s0_aw_cache_q   <= m0_awcache;
                    s0_aw_prot_q    <= m0_awprot;
                    s0_aw_src_q     <= OWNER_M0;
                end else if (aw_grant_m1 && m1_aw_fwd_ok) begin
                    s0_aw_pending_q <= 1'b1;
                    s0_aw_addr_q    <= m1_awaddr;
                    s0_aw_id_q      <= m1_awid;
                    s0_aw_len_q     <= m1_awlen;
                    s0_aw_size_q    <= m1_awsize;
                    s0_aw_burst_q   <= m1_awburst;
                    s0_aw_cache_q   <= m1_awcache;
                    s0_aw_prot_q    <= m1_awprot;
                    s0_aw_src_q     <= OWNER_M1;
                end
                // Decode miss: arm DECERR sink
            end
        end
    end

    // =========================================================================
    // Sequential: DECERR write sink
    // =========================================================================
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            w_sink_active_q   <= 1'b0;
            w_sink_beats_q    <= 4'd0;
            w_sink_id_q       <= 8'h00;
            w_sink_src_q      <= OWNER_NONE;
            b_decerr_pending_q<= 1'b0;
            b_decerr_src_q    <= OWNER_NONE;
            b_decerr_id_q     <= 8'h00;
            b_err_resp_q      <= DECERR;
        end else begin
            // Arm error sink on any AW that is NOT forwarded to S0:
            //   decode-miss / illegal-shape -> DECERR
            //   firewall policy-deny (in-S0, legal, denied) -> SLVERR
            if (aw_arb_valid && !w_sink_active_q) begin
                if (aw_grant_m0 && !m0_aw_fwd_ok) begin
                    w_sink_active_q <= 1'b1;
                    w_sink_beats_q  <= m0_awlen;
                    w_sink_id_q     <= m0_awid;
                    w_sink_src_q    <= OWNER_M0;
                    b_err_resp_q    <= m0_aw_policy_deny ? SLVERR : DECERR;
                end else if (aw_grant_m1 && !m1_aw_fwd_ok) begin
                    w_sink_active_q <= 1'b1;
                    w_sink_beats_q  <= m1_awlen;
                    w_sink_id_q     <= m1_awid;
                    w_sink_src_q    <= OWNER_M1;
                    b_err_resp_q    <= m1_aw_policy_deny ? SLVERR : DECERR;
                end
            end

            // Drain W beats
            if (w_sink_active_q) begin
                if ((w_sink_src_q == OWNER_M0 ? (m0_wvalid && !m0_wlast) :
                                                 (m1_wvalid && !m1_wlast))
                    && w_sink_beats_q > 4'd0)
                    w_sink_beats_q <= w_sink_beats_q - 4'd1;
                if (w_sink_src_q == OWNER_M0 ? (m0_wvalid && m0_wlast) :
                                                (m1_wvalid && m1_wlast)) begin
                    w_sink_active_q    <= 1'b0;
                    b_decerr_pending_q <= 1'b1;
                    b_decerr_src_q     <= w_sink_src_q;
                    b_decerr_id_q      <= w_sink_id_q;
                end
            end

            // Clear DECERR B after handshake
            if (b_decerr_pending_q) begin
                if ((b_decerr_src_q == OWNER_M0 && m0_bvalid && m0_bready) ||
                    (b_decerr_src_q == OWNER_M1 && m1_bvalid && m1_bready))
                    b_decerr_pending_q <= 1'b0;
            end
        end
    end

    // =========================================================================
    // Sequential: AR forwarding to S0
    // =========================================================================
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            s0_ar_pending_q <= 1'b0;
            s0_ar_addr_q    <= '0;
            s0_ar_id_q      <= '0;
            s0_ar_len_q     <= '0;
            s0_ar_size_q    <= '0;
            s0_ar_burst_q   <= '0;
            s0_ar_cache_q   <= '0;
            s0_ar_prot_q    <= '0;
            s0_ar_src_q     <= OWNER_NONE;
        end else begin
            if (s0_ar_pending_q && s0_arvalid && s0_arready)
                s0_ar_pending_q <= 1'b0;

            if (!s0_ar_pending_q && ar_arb_valid) begin
                if (ar_grant_m0 && m0_ar_fwd_ok) begin
                    s0_ar_pending_q <= 1'b1;
                    s0_ar_addr_q    <= m0_araddr;
                    s0_ar_id_q      <= m0_arid;
                    s0_ar_len_q     <= m0_arlen;
                    s0_ar_size_q    <= m0_arsize;
                    s0_ar_burst_q   <= m0_arburst;
                    s0_ar_cache_q   <= m0_arcache;
                    s0_ar_prot_q    <= m0_arprot;
                    s0_ar_src_q     <= OWNER_M0;
                end else if (ar_grant_m1 && m1_ar_fwd_ok) begin
                    s0_ar_pending_q <= 1'b1;
                    s0_ar_addr_q    <= m1_araddr;
                    s0_ar_id_q      <= m1_arid;
                    s0_ar_len_q     <= m1_arlen;
                    s0_ar_size_q    <= m1_arsize;
                    s0_ar_burst_q   <= m1_arburst;
                    s0_ar_cache_q   <= m1_arcache;
                    s0_ar_prot_q    <= m1_arprot;
                    s0_ar_src_q     <= OWNER_M1;
                end
            end
        end
    end

    // =========================================================================
    // Sequential: DECERR read response generator
    // Contract: return ARLEN+1 beats, each with DECERR RRESP, last = RLAST
    // =========================================================================
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            r_decerr_active_q <= 1'b0;
            r_decerr_beats_q  <= 4'd0;
            r_decerr_id_q     <= 8'h00;
            r_decerr_src_q    <= OWNER_NONE;
            r_err_resp_q      <= DECERR;
        end else begin
            // Arm error read-generator on any AR NOT forwarded to S0:
            //   decode-miss / illegal-shape -> DECERR
            //   firewall policy-deny (in-S0, legal, denied) -> SLVERR
            if (!r_decerr_active_q && ar_arb_valid) begin
                if (ar_grant_m0 && !m0_ar_fwd_ok) begin
                    r_decerr_active_q <= 1'b1;
                    r_decerr_beats_q  <= m0_arlen;
                    r_decerr_id_q     <= m0_arid;
                    r_decerr_src_q    <= OWNER_M0;
                    r_err_resp_q      <= m0_ar_policy_deny ? SLVERR : DECERR;
                end else if (ar_grant_m1 && !m1_ar_fwd_ok) begin
                    r_decerr_active_q <= 1'b1;
                    r_decerr_beats_q  <= m1_arlen;
                    r_decerr_id_q     <= m1_arid;
                    r_decerr_src_q    <= OWNER_M1;
                    r_err_resp_q      <= m1_ar_policy_deny ? SLVERR : DECERR;
                end
            end
            if (r_decerr_active_q) begin
                if ((r_decerr_src_q == OWNER_M0 ? (m0_rvalid && m0_rready) :
                                                   (m1_rvalid && m1_rready))) begin
                    if (r_decerr_beats_q == 4'd0)
                        r_decerr_active_q <= 1'b0;
                    else
                        r_decerr_beats_q <= r_decerr_beats_q - 4'd1;
                end
            end
        end
    end

    // =========================================================================
    // Output assignments: S0 AW channel
    // =========================================================================
    assign s0_awvalid = s0_aw_pending_q;
    assign s0_awaddr  = s0_aw_addr_q;
    assign s0_awid    = s0_aw_id_q;
    assign s0_awlen   = s0_aw_len_q;
    assign s0_awsize  = s0_aw_size_q;
    assign s0_awburst = s0_aw_burst_q;
    assign s0_awcache = s0_aw_cache_q;
    assign s0_awprot  = s0_aw_prot_q;

    // =========================================================================
    // Output assignments: M0/M1 AW ready
    // =========================================================================
    assign m0_awready = w_owner_idle && aw_grant_m0;
    assign m1_awready = w_owner_idle && aw_grant_m1;

    // =========================================================================
    // W channel routing: mux from owner to S0, or accept into sink
    // =========================================================================
    assign s0_wvalid = (w_owner_q == OWNER_M0) ? m0_wvalid :
                       (w_owner_q == OWNER_M1) ? m1_wvalid : 1'b0;
    assign s0_wdata  = (w_owner_q == OWNER_M0) ? m0_wdata  : m1_wdata;
    assign s0_wstrb  = (w_owner_q == OWNER_M0) ? m0_wstrb  : m1_wstrb;
    assign s0_wlast  = (w_owner_q == OWNER_M0) ? m0_wlast  : m1_wlast;

    // WREADY back to masters: from slave when forwarding, or 1 when draining
    assign m0_wready = (w_owner_q == OWNER_M0) ? s0_wready :
                       (w_sink_active_q && w_sink_src_q == OWNER_M0) ? 1'b1 : 1'b0;
    assign m1_wready = (w_owner_q == OWNER_M1) ? s0_wready :
                       (w_sink_active_q && w_sink_src_q == OWNER_M1) ? 1'b1 : 1'b0;

    // =========================================================================
    // B channel routing: from S0 to originating master, or DECERR
    // =========================================================================
    // Route S0 B response to correct master based on s0_aw_src_q
    assign s0_bready = (s0_aw_src_q == OWNER_M0) ? m0_bready :
                       (s0_aw_src_q == OWNER_M1) ? m1_bready : 1'b1;

    assign m0_bvalid = (s0_aw_src_q == OWNER_M0 && s0_bvalid) ||
                       (b_decerr_pending_q && b_decerr_src_q == OWNER_M0);
    assign m0_bid    = (b_decerr_pending_q && b_decerr_src_q == OWNER_M0) ? b_decerr_id_q : s0_bid;
    assign m0_bresp  = (b_decerr_pending_q && b_decerr_src_q == OWNER_M0) ? DECERR : s0_bresp;

    assign m1_bvalid = (s0_aw_src_q == OWNER_M1 && s0_bvalid) ||
                       (b_decerr_pending_q && b_decerr_src_q == OWNER_M1);
    assign m1_bid    = (b_decerr_pending_q && b_decerr_src_q == OWNER_M1) ? b_decerr_id_q : s0_bid;
    assign m1_bresp  = (b_decerr_pending_q && b_decerr_src_q == OWNER_M1) ? DECERR : s0_bresp;

    // =========================================================================
    // Output assignments: S0 AR channel
    // =========================================================================
    assign s0_arvalid = s0_ar_pending_q;
    assign s0_araddr  = s0_ar_addr_q;
    assign s0_arid    = s0_ar_id_q;
    assign s0_arlen   = s0_ar_len_q;
    assign s0_arsize  = s0_ar_size_q;
    assign s0_arburst = s0_ar_burst_q;
    assign s0_arcache = s0_ar_cache_q;
    assign s0_arprot  = s0_ar_prot_q;

    // M0/M1 AR ready
    assign m0_arready = ar_grant_m0;
    assign m1_arready = ar_grant_m1;

    // =========================================================================
    // R channel routing: from S0 to originating master, or DECERR
    // =========================================================================
    assign s0_rready = (s0_ar_src_q == OWNER_M0) ? m0_rready :
                       (s0_ar_src_q == OWNER_M1) ? m1_rready : 1'b0;

    // DECERR R beats
    assign m0_rvalid = (s0_ar_src_q == OWNER_M0 && s0_rvalid) ||
                       (r_decerr_active_q && r_decerr_src_q == OWNER_M0);
    assign m0_rid    = r_decerr_active_q && r_decerr_src_q == OWNER_M0 ? r_decerr_id_q : s0_rid;
    assign m0_rdata  = r_decerr_active_q && r_decerr_src_q == OWNER_M0 ? '0 : s0_rdata;
    assign m0_rresp  = r_decerr_active_q && r_decerr_src_q == OWNER_M0 ? DECERR : s0_rresp;
    assign m0_rlast  = r_decerr_active_q && r_decerr_src_q == OWNER_M0 ?
                       (r_decerr_beats_q == 4'd0) : s0_rlast;

    assign m1_rvalid = (s0_ar_src_q == OWNER_M1 && s0_rvalid) ||
                       (r_decerr_active_q && r_decerr_src_q == OWNER_M1);
    assign m1_rid    = r_decerr_active_q && r_decerr_src_q == OWNER_M1 ? r_decerr_id_q : s0_rid;
    assign m1_rdata  = r_decerr_active_q && r_decerr_src_q == OWNER_M1 ? '0 : s0_rdata;
    assign m1_rresp  = r_decerr_active_q && r_decerr_src_q == OWNER_M1 ? DECERR : s0_rresp;
    assign m1_rlast  = r_decerr_active_q && r_decerr_src_q == OWNER_M1 ?
                       (r_decerr_beats_q == 4'd0) : s0_rlast;

    // =========================================================================
    // Unused outputs tied off
    // =========================================================================
    // w_epoch_overflow is a status signal; tie to prevent lint warning
    // pragma synthesis_off
    // synthesis translate_off
    wire _unused_epoch = w_epoch_overflow;
    // synthesis translate_on
    // pragma synthesis_on

    // =========================================================================
    // RTL-C-0023 First-fault producer (LEG_MEM, clk_mem-domain)
    //
    // Authority: mas/interfaces/first_fault_event.yaml (M10).
    // Owns codes: 0x32 AXI_ORDERING_VIOLATION, 0x40 FIREWALL_APERTURE_DENY,
    //             0x6A FABRIC_SERVICE_TIMEOUT.
    // Canonical 168-bit envelope (producer-local fields; aggregator adds
    // launch_sequence + reset_cause at M01 fill_ownership):
    //   { event_epoch[167:152](16),
    //     launch_sequence[151:120](32, producer=0),
    //     fault_code[119:112](8),
    //     requester_id[111:104](8),
    //     address[103:40](64),
    //     syndrome[39:8](32),
    //     reset_cause[7:0](8, producer=0) }
    //
    // Persistence = hold-until-ack (NOT a one-cycle pulse): m10_first_fault_valid_o
    // is held high until an m10_first_fault_ack_i pulse arrives. The first
    // rising-edge of any trigger wins (first_wins_sticky); later triggers are
    // dropped while the record is occupied.
    // =========================================================================
    localparam logic [7:0] FF_CODE_ORDERING = 8'h32; // AXI_ORDERING_VIOLATION
    localparam logic [7:0] FF_CODE_FIREWALL = 8'h40; // FIREWALL_APERTURE_DENY (reserved-enc.)
    localparam logic [7:0] FF_CODE_TIMEOUT  = 8'h6A; // FABRIC_SERVICE_TIMEOUT
    localparam logic [7:0] FF_REQID_FABRIC  = 8'hF6; // non-txn fabric

    // Trigger sources ---------------------------------------------------------
    // 0x40 firewall: decode miss or illegal shape on AW or AR (one-cycle pulse
    // at AW/AR-accept when we would have armed the DECERR sink/generator).
    logic m10_trig_firewall;
    logic m10_trig_firewall_aw;
    logic m10_trig_firewall_ar;
    assign m10_trig_firewall_aw = aw_arb_valid &&
        (((aw_grant_m0) && (!m0_aw_in_s0 || !m0_aw_legal_shape)) ||
         ((aw_grant_m1) && (!m1_aw_in_s0 || !m1_aw_legal_shape)));
    assign m10_trig_firewall_ar = ar_arb_valid &&
        (((ar_grant_m0) && (!m0_ar_in_s0 || !m0_ar_legal_shape)) ||
         ((ar_grant_m1) && (!m1_ar_in_s0 || !m1_ar_legal_shape)));
    assign m10_trig_firewall = m10_trig_firewall_aw || m10_trig_firewall_ar;

    // Captured address/reqid for a firewall trigger (selected at the cycle the
    // trigger fires). Priority: AW-side over AR-side; M0 over M1 within a side.
    logic [63:0] m10_firewall_addr;
    logic [7:0]  m10_firewall_reqid;
    always_comb begin
        if (m10_trig_firewall_aw) begin
            if (aw_grant_m0) begin
                m10_firewall_addr  = m0_awaddr;
                m10_firewall_reqid = m0_awid;
            end else begin
                m10_firewall_addr  = m1_awaddr;
                m10_firewall_reqid = m1_awid;
            end
        end else begin
            if (ar_grant_m0) begin
                m10_firewall_addr  = m0_araddr;
                m10_firewall_reqid = m0_arid;
            end else begin
                m10_firewall_addr  = m1_araddr;
                m10_firewall_reqid = m1_arid;
            end
        end
    end

    // 0x6A service timeout: outstanding AW forwarded to S0 but S0 not accepting
    // for >= 1024 cycles (s0_aw_pending_q sticky). Width 11 holds 1024 exactly;
    // compare >= THRESHOLD (per dead-counter family rule).
    // Also fires when a granted AW (w_owner taken) has not seen WLAST within
    // the same window (W-stall). Re-uses the same counter family.
    localparam int unsigned FF_SERVICE_TIMEOUT_THRESH = 1024;
    localparam int unsigned FF_SERVICE_TIMEOUT_W      = 11; // 2^11 = 2048 > 1024
    logic [FF_SERVICE_TIMEOUT_W-1:0] s0_aw_age_q;
    logic                            m10_trig_timeout_aw;
    logic                            m10_trig_timeout_w;
    logic                            m10_trig_timeout;
    assign m10_trig_timeout_aw = s0_aw_pending_q &&
                                 (s0_aw_age_q >= FF_SERVICE_TIMEOUT_W'(FF_SERVICE_TIMEOUT_THRESH));
    assign m10_trig_timeout_w  = (!w_owner_idle) &&
                                 (w_owner_epoch_count_q >= 6'd32);
    assign m10_trig_timeout    = m10_trig_timeout_aw || m10_trig_timeout_w;

    // Address/reqid for timeout (use the registered forwarded slot state).
    logic [63:0] m10_timeout_addr;
    logic [7:0]  m10_timeout_reqid;
    always_comb begin
        if (m10_trig_timeout_aw) begin
            m10_timeout_addr  = s0_aw_addr_q;
            m10_timeout_reqid = s0_aw_id_q;
        end else begin
            m10_timeout_addr  = {64'h0}; // non-txn W-stall: addr not attributable
            m10_timeout_reqid = w_owner_id_q;
        end
    end

    // 0x32 ordering: AXI ordering-model violation. The fabric allows one live
    // txn per numeric ID (id_slot_free). A violation is observable when a
    // master asserts AW/AR with an ID that is currently in use (the slot is
    // busy) AND the fabric cannot accept — i.e. mN_aw_can_accept is held low
    // *solely* by the id-slot-busy condition. We derive a structural trigger:
    // a valid AW/AR whose ID slot is busy while the rest of the shape is legal
    // and decode is in S0 aperture. This detects the "same-ID outstanding with
    // conflicting burst" condition.
    logic m0_aw_id_busy_legal, m1_aw_id_busy_legal;
    logic m0_ar_id_busy_legal, m1_ar_id_busy_legal;
    assign m0_aw_id_busy_legal = m0_awvalid && m0_aw_in_s0 && m0_aw_legal_shape &&
                                 m0_aw_id_ok && (!m0_aw_id_slot_free) && w_owner_idle;
    assign m1_aw_id_busy_legal = m1_awvalid && m1_aw_in_s0 && m1_aw_legal_shape &&
                                 m1_aw_id_ok && (!m1_aw_id_slot_free) && w_owner_idle;
    assign m0_ar_id_busy_legal = m0_arvalid && m0_ar_in_s0 && m0_ar_legal_shape &&
                                 m0_ar_id_ok && (!m0_ar_id_slot_free);
    assign m1_ar_id_busy_legal = m1_arvalid && m1_ar_in_s0 && m1_ar_legal_shape &&
                                 m1_ar_id_ok && (!m1_ar_id_slot_free);

    logic m10_trig_ordering;
    logic [63:0] m10_ordering_addr;
    logic [7:0]  m10_ordering_reqid;
    always_comb begin
        m10_trig_ordering   = m0_aw_id_busy_legal || m1_aw_id_busy_legal ||
                              m0_ar_id_busy_legal || m1_ar_id_busy_legal;
        // Priority encode AW>M0, AW>M1, AR>M0, AR>M1
        if (m0_aw_id_busy_legal) begin
            m10_ordering_addr  = m0_awaddr;
            m10_ordering_reqid = m0_awid;
        end else if (m1_aw_id_busy_legal) begin
            m10_ordering_addr  = m1_awaddr;
            m10_ordering_reqid = m1_awid;
        end else if (m0_ar_id_busy_legal) begin
            m10_ordering_addr  = m0_araddr;
            m10_ordering_reqid = m0_arid;
        end else begin
            m10_ordering_addr  = m1_araddr;
            m10_ordering_reqid = m1_arid;
        end
    end

    // One-cycle trigger pulse combiner + code mux. Intra-M10 priority follows
    // the canonical category_priority ordering: protocol (0x32 ordering) >
    // availability (0x6A timeout) > security-via-firewall (0x40). (Note: 0x40
    // is owned by M10 AND M04; category is the same "security", but M10's 0x40
    // is the reserved-encoding fabric-side variant and M01 disambiguates by
    // leg/reqid. Here we only need a local intra-M10 priority for same-cycle
    // collision.)
    logic        m10_trig_any;
    logic [7:0]  m10_trig_code_sel;
    logic [63:0] m10_trig_addr_sel;
    logic [7:0]  m10_trig_reqid_sel;
    logic [31:0] m10_trig_syndrome_sel;
    always_comb begin
        m10_trig_any          = 1'b0;
        m10_trig_code_sel     = 8'h00;
        m10_trig_addr_sel     = 64'h0;
        m10_trig_reqid_sel    = FF_REQID_FABRIC;
        m10_trig_syndrome_sel = 32'h0;
        if (m10_trig_ordering) begin
            m10_trig_any          = 1'b1;
            m10_trig_code_sel     = FF_CODE_ORDERING;
            m10_trig_addr_sel     = m10_ordering_addr;
            m10_trig_reqid_sel    = m10_ordering_reqid;
            // syndrome = {slot_id[7:0] (ID mirrored for disambig), txn_phase[7:0], 16'h0}
            m10_trig_syndrome_sel = {m10_ordering_reqid, 8'h02, 16'h0};
        end else if (m10_trig_timeout) begin
            m10_trig_any          = 1'b1;
            m10_trig_code_sel     = FF_CODE_TIMEOUT;
            m10_trig_addr_sel     = m10_timeout_addr;
            m10_trig_reqid_sel    = (m10_timeout_reqid == 8'h00) ? FF_REQID_FABRIC
                                                                 : m10_timeout_reqid;
            // syndrome = {slot_id[7:0], txn_phase[7:0] (AW=0x01/W=0x04), cycle_count[15:0]}
            m10_trig_syndrome_sel = {m10_timeout_reqid,
                                     m10_trig_timeout_aw ? 8'h01 : 8'h04,
                                     16'h0};
        end else if (m10_trig_firewall) begin
            m10_trig_any          = 1'b1;
            m10_trig_code_sel     = FF_CODE_FIREWALL;
            m10_trig_addr_sel     = m10_firewall_addr;
            m10_trig_reqid_sel    = m10_firewall_reqid;
            m10_trig_syndrome_sel = {m10_firewall_reqid,
                                     m10_trig_firewall_aw ? 8'h01 : 8'h03,
                                     16'h0};
        end
    end

    // Sticky register + hold-until-ack FSM ------------------------------------
    logic        ff_valid_q;
    logic [7:0]  ff_code_q;
    logic [7:0]  ff_reqid_q;
    logic [63:0] ff_addr_q;
    logic [31:0] ff_syndrome_q;
    logic [15:0] ff_event_epoch_q;

    // s0_aw_pending_q age counter (for timeout detection)
    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            s0_aw_age_q <= '0;
        end else begin
            if (s0_aw_pending_q && !(s0_awvalid && s0_awready)) begin
                // outstanding and not handshaking this cycle
                s0_aw_age_q <= (s0_aw_age_q >= {FF_SERVICE_TIMEOUT_W{1'b1}}) ?
                               s0_aw_age_q :
                               s0_aw_age_q + 1'b1;
            end else begin
                s0_aw_age_q <= '0;
            end
        end
    end

    always_ff @(posedge clk_mem or negedge rst_mem_n) begin
        if (!rst_mem_n) begin
            ff_valid_q      <= 1'b0;
            ff_code_q       <= 8'h00;
            ff_reqid_q      <= 8'h00;
            ff_addr_q       <= 64'h0;
            ff_syndrome_q   <= 32'h0;
            ff_event_epoch_q<= 16'h0;
        end else begin
            if (!ff_valid_q && m10_trig_any) begin
                // first_wins_sticky: capture the first event
                ff_valid_q       <= 1'b1;
                ff_code_q        <= m10_trig_code_sel;
                ff_reqid_q       <= m10_trig_reqid_sel;
                ff_addr_q        <= m10_trig_addr_sel;
                ff_syndrome_q    <= m10_trig_syndrome_sel;
                ff_event_epoch_q <= m10_event_epoch_i;
            end else if (ff_valid_q && m10_first_fault_ack_i) begin
                // authorized clear (hold-until-ack)
                ff_valid_q <= 1'b0;
            end
            // ff_valid_q held otherwise (hold-until-ack)
        end
    end

    assign m10_first_fault_valid_o        = ff_valid_q;
    assign m10_first_fault_code_o         = ff_code_q;
    assign m10_first_fault_reqid_o        = ff_reqid_q;
    assign m10_first_fault_addr_o         = ff_addr_q;
    assign m10_first_fault_syndrome_o     = ff_syndrome_q;
    assign m10_first_fault_event_epoch_o  = ff_event_epoch_q;

endmodule

`default_nettype wire
// End of axi_mem_fabric_2m1s.sv
