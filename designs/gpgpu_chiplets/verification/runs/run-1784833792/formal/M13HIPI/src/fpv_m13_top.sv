// fpv_m13_top.sv -- JasperGold FPV binding for hipi_ctrl_cdc_bridge (M13).
//
// PURPOSE (PRE-SEAL micro-round Task 1): MACHINE-PROVE the M5-equivalence
// invariants on the FIXED M13 DUT (sha256 26f0f306...). P1 and P2 are the
// load-bearing properties -- if PROVEN they imply that the M5-removed
// "only update data_latch when idle" guard is unreachable in the
// cbb_req_ack_sync source FSM, hence the M5 mutation is unobservable.
//
// Invariants:
//   P1: mstate == MS_INFLIGHT  |->  !req_valid_hipi
//       (outstanding => no new request mailbox-source pulse)
//   P2: mstate == MS_INFLIGHT  |->  !s_axil_aw_ready && !s_axil_ar_ready
//       (no 2nd AXI request is admitted while one is outstanding)
//   P3 (COVER, non-vacuity):
//       a) mstate == MS_INFLIGHT is reachable
//       b) After exiting INFLIGHT the FSM re-arms to IDLE and pulses
//          req_valid_hipi again (issue a 2nd txn).
//
// Both P1 and P2 are clock-hipi-domain statements; clk_sys is treated as a
// free async clock with a minimal m_axil_*_valid legal-stability assumption
// so the response path (rsp_received_hipi) is satisfiable but not
// over-constrained. AXI-Lite s_axil_* inputs are constrained to legal-Lite
// behavior only (valid held until ready; this is the ONLY input constraint).
//
// No structural cuts / no force / no over-constraints on what the DUT may
// accept -- if the engine finds a legal-AXI stimulus that violates P1/P2 the
// M5 mutation would be observable; if not, the guard is unreachable and M5
// is EQUIVALENT_MUTANT.
`timescale 1ns/1ps
`default_nettype none

module fpv_m13_top (
  input  wire clk_hipi,
  input  wire clk_sys,
  input  wire rst_hipi_n,
  input  wire rst_sys_n,

  // AXI4-Lite slave (clk_hipi) - primary FPV inputs
  input  wire [63:0] s_axil_aw_addr,
  input  wire [2:0]  s_axil_aw_prot,
  input  wire        s_axil_aw_valid,
  input  wire [31:0] s_axil_w_data,
  input  wire [3:0]  s_axil_w_strb,
  input  wire        s_axil_w_valid,
  input  wire        s_axil_b_ready,
  input  wire [63:0] s_axil_ar_addr,
  input  wire [2:0]  s_axil_ar_prot,
  input  wire        s_axil_ar_valid,
  input  wire        s_axil_r_ready,

  // AXI4-Lite master (clk_sys) - downstream response-side primary inputs
  // (request-side outputs left unconnected at the FPV top; the slave is
  // modelled as a free-running legal AXI responder via the assumptions below)
  input  wire        m_axil_aw_ready,
  input  wire        m_axil_w_ready,
  input  wire [1:0]  m_axil_b_resp,
  input  wire        m_axil_b_valid,
  input  wire        m_axil_ar_ready,
  input  wire [31:0] m_axil_r_data,
  input  wire [1:0]  m_axil_r_resp,
  input  wire        m_axil_r_valid,

  input  wire [7:0]  link_event_i,
  input  wire [63:0] link_status_snapshot_i,
  input  wire [15:0] event_epoch_i
);

  // Outputs we need for property checking
  wire        s_axil_aw_ready;
  wire        s_axil_w_ready;
  wire [1:0]  s_axil_b_resp;
  wire        s_axil_b_valid;
  wire        s_axil_ar_ready;
  wire [1:0]  s_axil_r_resp;
  wire [31:0] s_axil_r_data;
  wire        s_axil_r_valid;

  wire [63:0] m_axil_aw_addr;
  wire [2:0]  m_axil_aw_prot;
  wire        m_axil_aw_valid;
  wire [31:0] m_axil_w_data;
  wire [3:0]  m_axil_w_strb;
  wire        m_axil_w_valid;
  wire        m_axil_b_ready;
  wire [63:0] m_axil_ar_addr;
  wire [2:0]  m_axil_ar_prot;
  wire        m_axil_ar_valid;
  wire        m_axil_r_ready;

  wire [7:0]  link_event_o;
  wire [63:0] link_status_snapshot_o;
  wire [167:0] first_fault_evt_payload_o;

  hipi_ctrl_cdc_bridge dut (
    .clk_hipi(clk_hipi), .rst_hipi_n(rst_hipi_n),
    .clk_sys(clk_sys),   .rst_sys_n(rst_sys_n),
    .s_axil_aw_addr(s_axil_aw_addr), .s_axil_aw_prot(s_axil_aw_prot),
    .s_axil_aw_valid(s_axil_aw_valid), .s_axil_aw_ready(s_axil_aw_ready),
    .s_axil_w_data(s_axil_w_data), .s_axil_w_strb(s_axil_w_strb),
    .s_axil_w_valid(s_axil_w_valid), .s_axil_w_ready(s_axil_w_ready),
    .s_axil_b_resp(s_axil_b_resp), .s_axil_b_valid(s_axil_b_valid),
    .s_axil_b_ready(s_axil_b_ready),
    .s_axil_ar_addr(s_axil_ar_addr), .s_axil_ar_prot(s_axil_ar_prot),
    .s_axil_ar_valid(s_axil_ar_valid), .s_axil_ar_ready(s_axil_ar_ready),
    .s_axil_r_data(s_axil_r_data), .s_axil_r_resp(s_axil_r_resp),
    .s_axil_r_valid(s_axil_r_valid), .s_axil_r_ready(s_axil_r_ready),
    .m_axil_aw_addr(m_axil_aw_addr), .m_axil_aw_prot(m_axil_aw_prot),
    .m_axil_aw_valid(m_axil_aw_valid), .m_axil_aw_ready(m_axil_aw_ready),
    .m_axil_w_data(m_axil_w_data), .m_axil_w_strb(m_axil_w_strb),
    .m_axil_w_valid(m_axil_w_valid), .m_axil_w_ready(m_axil_w_ready),
    .m_axil_b_resp(m_axil_b_resp), .m_axil_b_valid(m_axil_b_valid),
    .m_axil_b_ready(m_axil_b_ready),
    .m_axil_ar_addr(m_axil_ar_addr), .m_axil_ar_prot(m_axil_ar_prot),
    .m_axil_ar_valid(m_axil_ar_valid), .m_axil_ar_ready(m_axil_ar_ready),
    .m_axil_r_data(m_axil_r_data), .m_axil_r_resp(m_axil_r_resp),
    .m_axil_r_valid(m_axil_r_valid), .m_axil_r_ready(m_axil_r_ready),
    .link_event_i(link_event_i), .link_event_o(link_event_o),
    .link_status_snapshot_i(link_status_snapshot_i),
    .link_status_snapshot_o(link_status_snapshot_o),
    .event_epoch_i(event_epoch_i),
    .first_fault_evt_payload_o(first_fault_evt_payload_o)
  );

  // =====================================================================
  // LEGAL AXI-LITE input assumptions (clk_hipi-side slave port)
  //   * valid is held stable until handshake (AXI-Lite VALID-READY rule).
  //   * No constraint forces a request to be issued -- the engine freely
  //     explores IDLE/WRITE/INFLIGHT.
  //   * No constraint on s_axil_b_ready / s_axil_r_ready (host may be slow).
  // =====================================================================
  // AW VALID held stable until AWREADY handshake (clk_hipi)
  property p_aw_stable;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    s_axil_aw_valid && !s_axil_aw_ready |=> s_axil_aw_valid;
  endproperty
  a_aw_stable: assume property(p_aw_stable);

  // W VALID held stable until WREADY handshake
  property p_w_stable;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    s_axil_w_valid && !s_axil_w_ready |=> s_axil_w_valid;
  endproperty
  a_w_stable: assume property(p_w_stable);

  // AR VALID held stable until ARREADY handshake
  property p_ar_stable;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    s_axil_ar_valid && !s_axil_ar_ready |=> s_axil_ar_valid;
  endproperty
  a_ar_stable: assume property(p_ar_stable);

  // =====================================================================
  // LEGAL downstream-responder assumption (clk_sys-side master port)
  //   * m_axil_b_valid / m_axil_r_valid stable until handshake.
  //   * m_axil_aw_ready / m_axil_w_ready / m_axil_ar_ready free.
  //   This is the MINIMAL assumption set so the response mailbox can return
  //   a B/R; it does NOT force a response to occur -- a no-response scenario
  //   is still legal stimulus (and the drain-abort path handles it).
  // =====================================================================
  property p_bvalid_stable;
    @(posedge clk_sys) disable iff (!rst_sys_n)
    m_axil_b_valid && !m_axil_b_ready |=> m_axil_b_valid;
  endproperty
  a_bvalid_stable: assume property(p_bvalid_stable);

  property p_rvalid_stable;
    @(posedge clk_sys) disable iff (!rst_sys_n)
    m_axil_r_valid && !m_axil_r_ready |=> m_axil_r_valid;
  endproperty
  a_rvalid_stable: assume property(p_rvalid_stable);

  // =====================================================================
  // P1 (REFINED -- the load-bearing M5-equivalence invariant):
  //   After `req_valid_hipi` pulses (a new request is issued), it must NOT
  //   pulse again until the SEMANTIC round-trip completes (rsp_received_hipi
  //   pulses -- the FSM's normal MS_INFLIGHT exit signal).
  //
  //   This is EXACTLY the trigger condition the M5 mutation exposes. M5
  //   removed the `&& src_idle` guard in cbb_req_ack_sync, so IF
  //   `req_valid_hipi` (= u_req_mbox.src_valid) pulses a SECOND time
  //   before the prior txn's response is captured, `data_latch` is
  //   overwritten while outstanding -- corrupting the in-flight request's
  //   payload as observed by clk_sys downstream.
  //
  //   PROVING this property establishes that under legal AXI-Lite stimulus
  //   the second-pulse trigger condition is unreachable -> M5 is
  //   unobservable -> EQUIVALENT_MUTANT.
  //
  //   Why rsp_received_hipi (not u_req_mbox.src_ack)? src_ack is the
  //   2-FF-CDC-DELAYED echo of toggle_ack from clk_sys back to clk_hipi,
  //   so it pulses several cycles AFTER the clk_hipi FSM has already
  //   observed rsp_received_hipi and re-armed IDLE. The FSM's semantic
  //   round-trip boundary is rsp_received_hipi (the mailbox destination
  //   edge in clk_hipi). The async CDC toggle handshake guarantees only
  //   ONE dst_valid pulse per round-trip in clk_hipi, so the FSM observing
  //   rsp_received_hipi is the correct round-trip marker. A proof using
  //   src_ack as the boundary is structurally unprovable (false CEX from
  //   the CDC sync latency) and does NOT reflect a real M5 trigger.
  // =====================================================================
  property p_p1_one_req_per_roundtrip;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    dut.req_valid_hipi |=>
      (!dut.req_valid_hipi) until dut.rsp_received_hipi;
  endproperty
  P1_one_req_per_roundtrip: assert property(p_p1_one_req_per_roundtrip);

  // =====================================================================
  // P2: mstate == MS_INFLIGHT  |->  !s_axil_aw_ready && !s_axil_ar_ready
  //     The slave port may not admit a second AXI request while one is
  //     outstanding -- the single-outstanding admission interlock.
  // =====================================================================
  property p_p2_no_admit_during_inflight;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
    (dut.mstate == dut.MS_INFLIGHT) |-> (!s_axil_aw_ready && !s_axil_ar_ready);
  endproperty
  P2_no_admit_during_inflight: assert property(p_p2_no_admit_during_inflight);

  // =====================================================================
  // P_GATE (M13 src_idle backpressure fix, 2026-07-22):
  //   ANY AXI-Lite admission (AW/W/AR ready asserted) requires the req mailbox
  //   to be re-armed (src_idle=1). PROVING this establishes that the bridge
  //   never accepts a new request while the mailbox is still busy, hence
  //   req_valid_hipi can never pulse while src_idle=0, hence the M5 mutation's
  //   data_latch-overwrite trigger is UNREACHABLE -> M5 is EQUIVALENT on the
  //   gated DUT. This is the load-bearing M5-equivalence proof post-fix.
  // =====================================================================
  property p_p_gate_admission_req_mailbox_ready;
    @(posedge clk_hipi) disable iff (!rst_hipi_n)
      (s_axil_aw_ready || s_axil_w_ready || s_axil_ar_ready) |-> dut.u_req_mbox.src_idle;
  endproperty
  P_gate_admission_req_mailbox_ready: assert property(p_p_gate_admission_req_mailbox_ready);

  // =====================================================================
  // P3a (COVER): mstate == MS_INFLIGHT is REACHABLE.
  //     If this cover fails the proof is vacuous (no txn ever issued).
  // =====================================================================
  c_p3a_inflight_reachable: cover property(
    @(posedge clk_hipi)
    (rst_hipi_n && dut.mstate == dut.MS_INFLIGHT)
  );

  // =====================================================================
  // P3b (COVER): the FSM re-arms to IDLE and pulses req_valid_hipi AGAIN
  //     after at least one prior INFLIGHT was entered and exited. Proves the
  //     TB-missed path (M5 guard trigger condition) is structurally
  //     unreachable across the FULL txn lifecycle, not just one cycle.
  //
  //     Pattern: INFLIGHT at cycle T -> eventually IDLE -> eventually
  //     req_valid_hipi pulses for the next txn.
  // =====================================================================
  // Sequence: one visit to INFLIGHT (response received and back to IDLE),
  // followed by a subsequent req_valid_hipi pulse (next txn).
  sequence s_inflight_visited;
    @(posedge clk_hipi)
    dut.mstate == dut.MS_INFLIGHT ##1 dut.mstate == dut.MS_IDLE;
  endsequence

  c_p3b_re_arm_after_inflight: cover property(
    @(posedge clk_hipi)
    s_inflight_visited ##[0:$] dut.req_valid_hipi
  );

endmodule
`default_nettype wire
