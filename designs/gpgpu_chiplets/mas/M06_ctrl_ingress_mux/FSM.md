---
title: "M06 ctrl_ingress_mux — FSM"
module_id: M06
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-drain-timeout-fatal"
---

# M06 ctrl_ingress_mux — FSM

## 1. State encoding (ingress ownership; 3-bit — Round B widens from 2-bit to make room for the FATAL terminal state)

| State | Encoding | Meaning |
|---|---|---|
| OWNER_NONE | 3'b000 | no owner (boot or LOCKED) |
| OWNER_HIPI | 3'b001 | HIPI control master active |
| OWNER_JTAG | 3'b010 | JTAG debug gateway active |
| DRAIN_FOR_SWITCH | 3'b011 | draining in-flight txn before swap (bounded by DRAIN_TIMEOUT_CYCLES) |
| FATAL_DRAIN_STUCK | 3'b100 | **terminal/FATAL** — drain budget exhausted; ingress hard-gated; cold-POR-only exit (Round B) |
| (reserved) | 3'b101..3'b111 | reserved — any decode = FATAL_DRAIN_STUCK |

`owner_o[1:0]` legacy field retains its 2'b00/01/10 meaning for M05 status readback; the new bit `owner_o[2]` (= `fatal_drain_stuck_o`) is the FATAL status flag and is exported to M05 as a first-fault source. The 2-bit `owner_o[1:0]` is `2'b00` while in FATAL_DRAIN_STUCK (no owner).

## 2. Transition table

| Current | Event | Next | Action |
|---|---|---|---|
| OWNER_NONE | m04_lifecycle != LOCKED & boot done | OWNER_HIPI | default owner |
| OWNER_HIPI | switch_req_i & quiescent | OWNER_JTAG | atomic swap |
| OWNER_HIPI | switch_req_i & !quiescent | DRAIN_FOR_SWITCH | drain; load drain_count_q=DRAIN_TIMEOUT_CYCLES |
| OWNER_JTAG | switch_req_i & quiescent | OWNER_HIPI | atomic swap |
| OWNER_JTAG | switch_req_i & !quiescent | DRAIN_FOR_SWITCH | drain; load drain_count_q=DRAIN_TIMEOUT_CYCLES |
| DRAIN_FOR_SWITCH | all B/R consumed (quiescent) | (target owner) | swap; target = complement of pre-drain owner |
| DRAIN_FOR_SWITCH | drain_count_q==0 (timeout expired) | FATAL_DRAIN_STUCK | raise first-fault to M05 tagged `fault_cause=M06_DRAIN_TIMEOUT`; assert fatal_drain_stuck_o; gate ingress; owner_o[1:0]<=2'b00 |
| any non-FATAL | m04_lifecycle==LOCKED | OWNER_NONE | gate ingress (LOCKED has priority; FATAL_DRAIN_STUCK cannot be entered while LOCKED) |
| FATAL_DRAIN_STUCK | any (incl. switch_req_i, LOCKED, quiescent) | FATAL_DRAIN_STUCK | terminal — NO state change except cold-POR |
| FATAL_DRAIN_STUCK | por_ni==0 (cold POR) | OWNER_NONE | the SOLE exit; warm/sw reset does NOT clear FATAL (consistent with M03 LOCKED_FAIL_STOP) |

## 3. DRAIN_FOR_SWITCH state (Round B — drain-timeout/FATAL)

- **Entry action**: load `drain_count_q <= DRAIN_TIMEOUT_CYCLES`; assert `quiescent_busy_o=1`; latch `target_owner_q` (complement of pre-drain owner).
- **Exit (success) action**: deassert `quiescent_busy_o`; commit owner swap to `target_owner_q`.
- **Exit (timeout) action**: enter FATAL_DRAIN_STUCK; raise first-fault; deassert `quiescent_busy_o`.
- **Guard (entry)**: DRAIN_FOR_SWITCH is entered ONLY on `switch_req_i && !quiescent` from OWNER_HIPI/OWNER_JTAG; it is NOT reachable from OWNER_NONE or FATAL_DRAIN_STUCK.
- **Timeout**: `DRAIN_TIMEOUT_CYCLES = 64` (clk_sys cycles). Rationale: AXI-Lite transactions are single-outstanding with a worst-case 16-cycle B-channel latency in this fabric (see M07), so 64 cycles covers up to 4 stacked B-responses with 2x margin. Draining beyond 64 cycles indicates a lost/stuck B-channel — non-recoverable without cold-POR.
- **Recovery**: NONE from within M06. The sole recovery is cold-POR (the FATAL_DRAIN_STUCK → OWNER_NONE arc). M03's C-04 watchdog observes `fatal_drain_stuck_o` and escalates to LOCKED_FAIL_STOP independently — M03 escalation is NOT an M06 recovery path.
- **Terminal behavior**: FATAL_DRAIN_STUCK is a sink — owner_o[1:0]=2'b00, fabric_axil_s_*_o driven to AXI-Lite DECERR (slvdec=DECERR on any AR/AW), no new transaction launched, no accept of switch_req_i. The state is read-back via M05 status bit `ingress_mux.FATAL_DRAIN_STUCK`.

## 4. Per-state REQ / assertion / directed-test mapping

| State / arc | REQ | Assertion ID | Directed test |
|---|---|---|---|
| OWNER_NONE → OWNER_HIPI | REQ-M06-F01 | assert_m06_single_owner_1 | m06_default_owner_hipi |
| OWNER_HIPI/JTAG → DRAIN_FOR_SWITCH | REQ-M06-F01 | assert_m06_switch_only_quiescent_2 | m06_switch_mid_txn |
| DRAIN_FOR_SWITCH → target (success) | REQ-M06-F01 | assert_m06_switch_only_quiescent_2 | m06_switch_mid_txn |
| DRAIN_FOR_SWITCH → FATAL_DRAIN_STUCK (timeout) | REQ-M06-F06 | assert_m06_drain_timeout_fatal_5 | m06_drain_timeout_fatal |
| FATAL_DRAIN_STUCK hold (any event ignored) | REQ-M06-F06 | assert_m06_fatal_terminal_6 | m06_fatal_holds_on_switch_and_locked |
| FATAL_DRAIN_STUCK → OWNER_NONE (cold-POR only) | REQ-M06-F06 | assert_m06_fatal_cold_por_only_7 | m06_fatal_warm_reset_holds / m06_fatal_cold_por_clears |
| any non-FATAL → OWNER_NONE (LOCKED) | REQ-M06-F01 | assert_m06_locked_none_3 | m06_locked_blocks |
| FATAL_DRAIN_STUCK not reachable from OWNER_NONE | REQ-M06-F06 | assert_m06_fatal_entry_guard_8 | m06_fatal_entry_guard |

## 5. Invariants (extended in Round B)
- At most one owner at any time (`owner_o[1:0]` is one-hot of {HIPI,JTAG} or 2'b00).
- Switch completes only at quiescent point, OR enters FATAL_DRAIN_STUCK on drain timeout — there is NO unbounded wait.
- LOCKED forces OWNER_NONE (unless already FATAL_DRAIN_STUCK; FATAL is sticky).
- **FATAL_DRAIN_STUCK is reachable ONLY from DRAIN_FOR_SWITCH**; LOCKED, OWNER_NONE, and the FATAL state itself cannot transition INTO DRAIN_FOR_SWITCH.
- **Cold-POR-only exit from FATAL_DRAIN_STUCK** — warm or sw_reset does NOT clear it (matches M03 LOCKED_FAIL_STOP semantics; the design refuses to re-arm ingress after a stuck drain without a full cold boot).
- Drain budget is monotonic: `drain_count_q` decrements once per clk_sys in DRAIN_FOR_SWITCH and is reloaded only on (re-)entry; it is held at 0 in FATAL_DRAIN_STUCK.
