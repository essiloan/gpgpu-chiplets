---
title: "M06 ctrl_ingress_mux — Verification"
module_id: M06
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-drain-timeout-fatal"
---

# M06 ctrl_ingress_mux — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m06_single_owner_1 | at most one of owner_o[1:0] bits set at any time (3'b100 still has owner_o[1:0]=2'b00) | REQ-M06-F01 |
| assert_m06_switch_only_quiescent_2 | owner swap only when no outstanding AXI-Lite | REQ-M06-F01 |
| assert_m06_locked_none_3 | lifecycle==LOCKED forces OWNER_NONE (from any non-FATAL state) | REQ-M06-F01 |
| assert_m06_drain_bounded_4 | DRAIN_FOR_SWITCH either reaches quiescence OR enters FATAL within DRAIN_TIMEOUT_CYCLES+1 cycles (no unbounded wait) | REQ-M06-F06 |
| assert_m06_drain_timeout_fatal_5 | DRAIN_FOR_SWITCH with `drain_count_q==0` and !quiescent → next cycle in FATAL_DRAIN_STUCK; fatal_drain_stuck_o=1; first-fault raised to M05 with cause M06_DRAIN_TIMEOUT | REQ-M06-F06 |
| assert_m06_fatal_terminal_6 | in FATAL_DRAIN_STUCK, ANY event (switch_req_i, LOCKED, quiescent, further timeout) leaves the FSM in FATAL_DRAIN_STUCK | REQ-M06-F06 |
| assert_m06_fatal_cold_por_only_7 | FATAL_DRAIN_STUCK can ONLY be cleared by `por_ni==0`; warm rst (rst_ni pulse with por_ni==1) and sw_reset_req_i do NOT clear it | REQ-M06-F06 |
| assert_m06_fatal_entry_guard_8 | FATAL_DRAIN_STUCK is reachable ONLY from DRAIN_FOR_SWITCH (never from OWNER_NONE, OWNER_HIPI, OWNER_JTAG directly; never from itself) | REQ-M06-F06 |
| assert_m06_fatal_drives_decerr_9 | while fatal_drain_stuck_o==1, fabric_axil_s_aw_ready_o/s_ar_ready_o assert and s_b_resp_o/s_r_resp_o=DECERR (2'b11) on any AW/AR — no hung-valid | REQ-M06-F06 |
| assert_m06_pa_hi_zero_qualified | **H-02 Round C3C** — for any inbound AW/AR with `pa[63:32]!=0` (or out-of-aperture `addr[31:16]!=0x4000`), `pa_hi_violation_o` asserts, the fabric response is DECERR (2'b11), first-fault is raised, and NO low-32 PA is forwarded to M07 (no silent truncation, no downstream leak) | REQ-M06-F07 |
| assert_m06_ingress64_egress32 | **Round C3D H-02** — ingress ports (`hipi_axil_m_*`, `jtag_axil_m_*`) are 64-bit AWADDR/ARADDR; egress port (`fabric_axil_s_*`) is 32-bit; the low-32 `addr[31:0]` forwarded to M07 equals the ingress `pa[31:0]` for every qualified transaction (bit-exact, no re-mapping) | REQ-M06-F07 |
| assert_m06_jtag_pa_hi_always_zero | **Round C3D H-02** — for any inbound AW/AR on the JTAG master port, `pa[63:32]==0` holds by construction (M16 zero-extends `{32'h0, addr[31:0]}`); therefore a JTAG transaction never triggers `pa_hi_violation_o` via the upper-PA guard (only the aperture check can DECERR it) | REQ-M06-F07 |
| assert_m06_response_return_1to1 | **Round C3E H-A** — for every accepted AW+W (write) or AR (read) on the owning master, M06 returns exactly one B (BRESP) or R (RDATA[31:0]+RRESP) from M07/M05/M08 to that master; no response is dropped, reordered, or duplicated. This is the response M13 packs into its 51-bit reverse mailbox. Bindable form: `∀ accepted AW+W/AR: exactly one B/R returned to the owning master; |B/R| == |accepted req|`. | REQ-M06-F08 |
| assert_m06_read_rdata_returned | **Round C3E H-A** — a read (AR) forwarded to M07/M05 returns RDATA[31:0] on the owning master's R channel (M06 does not zero/garble the read data); enables M13's read-data return path to M11. | REQ-M06-F08 |
| assert_m06_first_fault_payload_hold_until_ack | **C3G H-01.A / C3H F-01/F-03/F-05** — while `m06_first_fault_valid_o` is high, the payload bundle `{m06_first_fault_code_o, m06_first_fault_reqid_o, m06_first_fault_addr_o, m06_first_fault_syndrome_o}` AND `m06_first_fault_event_epoch_o[15:0]` are held STABLE (bit-frozen) from assert until `m06_first_fault_ack_i`; at most one un-ACKed event outstanding; a second distinct fault is held off until the current one is consumed. `m06_first_fault_event_epoch_o == current_epoch_i` sampled at capture (atomic, no back-fill). Verifies a `pa_hi_violation_o` event drives `m06_first_fault_code_o==0x36`, `m06_first_fault_addr_o==offending PA`, `m06_first_fault_reqid_o==offending AXI ID (0x00–0x17) or 0xF7`; a `fatal_drain_stuck_o` event drives `m06_first_fault_code_o==0x66`, `m06_first_fault_reqid_o==0xF7`, `m06_first_fault_addr_o==0`. | REQ-M06-F09 (C3G H-01.A / C3H) |

## 2. Coverage points
- FSM 5 states (OWNER_NONE/OWNER_HIPI/OWNER_JTAG/DRAIN_FOR_SWITCH/FATAL_DRAIN_STUCK) + all transitions.
- DRAIN_TIMEOUT_CYCLES boundary (`drain_count_q` at 1 and at 0).
- FATAL entry / hold / cold-POR-clear cross coverage.
- toggle on `owner_o[2:0]` (incl. fatal bit).
- LOCKED × {each non-FATAL state} → OWNER_NONE.
- **H-02 Round C3C**: ingress PA-high qualify — cover `pa[63:32]==0` (pass-through) and `pa[63:32]!=0` (DECERR); in-aperture (`addr[31:16]==0x4000`) vs out-of-aperture (DECERR).
- **Round C3D H-02**: cover 64-bit ingress / 32-bit egress width contract; cover JTAG-master path with pa[63:32] forced 0 (zero-extended) confirming it always passes the upper-PA guard; cross-cover {HIPI-master, JTAG-master} × {pa[63:32]==0, pa[63:32]!=0} — the pa[63:32]!=0 case is only reachable on the HIPI master (JTAG cannot produce it).

## 3. Directed tests
- `m06_switch_mid_txn`: switch_req during outstanding W → expect DRAIN → swap after quiescent (assert_m06_switch_only_quiescent_2).
- `m06_locked_blocks`: LOCKED in OWNER_HIPI → expect OWNER_NONE (assert_m06_locked_none_3).
- `m06_both_request`: simultaneous hipi+jtag request → expect single owner arbitration.
- `m06_drain_timeout_fatal` (Round B): enter DRAIN_FOR_SWITCH; hold !quiescent past `DRAIN_TIMEOUT_CYCLES` → expect FATAL_DRAIN_STUCK + first-fault to M05 cause=M06_DRAIN_TIMEOUT (assert_m06_drain_timeout_fatal_5).
- `m06_fatal_holds_on_switch_and_locked` (Round B): in FATAL_DRAIN_STUCK, pulse switch_req_i then LOCKED → expect state unchanged (assert_m06_fatal_terminal_6).
- `m06_fatal_warm_reset_holds` (Round B): in FATAL_DRAIN_STUCK, pulse rst_ni=0 with por_ni held 1 → expect FATAL holds (assert_m06_fatal_cold_por_only_7).
- `m06_fatal_cold_por_clears` (Round B): in FATAL_DRAIN_STUCK, assert por_ni=0 then re-boot → expect OWNER_NONE then OWNER_HIPI after boot done (assert_m06_fatal_cold_por_only_7).
- `m06_fatal_entry_guard` (Round B): from OWNER_NONE/OWNER_HIPI/OWNER_JTAG, assert switch_req_i & quiescent OR LOCKED → never enter FATAL_DRAIN_STUCK directly (assert_m06_fatal_entry_guard_8).
- `m06_fatal_drives_decerr` (Round B): in FATAL_DRAIN_STUCK, issue AW/AR → expect ready asserted + resp=DECERR, no valid hang (assert_m06_fatal_drives_decerr_9).
- `m06_pa_hi_violation_decerr` (H-02 Round C3C): drive an inbound AW/AR with `pa[63:32]!=0` (e.g. `0x1_4000_1000`) and an out-of-aperture PA (e.g. `0xDEAD_1000`) → expect `pa_hi_violation_o`, DECERR (2'b11), first-fault, and no forward to M07 (assert_m06_pa_hi_zero_qualified).
- `m06_jtag_zero_extended_passes` (Round C3D H-02): drive JTAG master with a native 32-bit addr in-aperture (e.g. `0x4000_1000`) zero-extended to `0x0000_0000_4000_1000` → expect pa[63:32]==0, no `pa_hi_violation_o` from the upper-PA guard, low-32 `0x4000_1000` forwarded to M07 (assert_m06_jtag_pa_hi_always_zero, assert_m06_ingress64_egress32).
- `m06_ingress64_egress32_bit_exact` (Round C3D H-02): for a qualified HIPI txn with `pa=0x0000_0000_4000_2000`, assert egress `addr[31:0]==0x4000_2000` bit-exact (assert_m06_ingress64_egress32).

## 4. Formal targets
- Prove single-owner invariant by induction (extended: still holds with the FATAL bit, since owner_o[1:0] stays 2'b00 in FATAL).
- Prove DRAIN_FOR_SWITCH is bounded: from any state, the FSM enters FATAL_DRAIN_STUCK or OWNER_HIPI/JTAG within DRAIN_TIMEOUT_CYCLES+1 cycles of DRAIN_FOR_SWITCH entry.
- Prove FATAL_DRAIN_STUCK is a terminal sink except for cold-POR.
- Prove FATAL_DRAIN_STUCK is unreachable from {OWNER_NONE, OWNER_HIPI, OWNER_JTAG} (only DRAIN_FOR_SWITCH feeds it).
