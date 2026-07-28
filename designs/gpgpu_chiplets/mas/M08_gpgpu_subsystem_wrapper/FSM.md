---
title: "M08 gpgpu_subsystem_wrapper — FSM"
module_id: M08
status: complete
revision: "mas-v3-g3-round-c3a-2026-07-12"
---

# M08 gpgpu_subsystem_wrapper — FSM

> **Round C2 (RVD-02, 2026-07-12)** — superseded contract (preserved for audit):
> > `doorbell_commit_req` references in the Round C2 version of this file were
> > the M05→M08 input strobe `doorbell_commit_req_i` (M05 MAS §10 / FSM §7). It
> > was NOT an RDL-generated output. That strobe and its input port are
> > WITHDRAWN as of Round C3A (RB-01). The doorbell trigger is now an
> > M08-INTERNAL write-decode strobe named `doorbell_commit_pulse` (NOT a port
> > between M05 and M08). M05 is no longer in the DOORBELL path. M08 is the
> > SOLE owner of the DOORBELL transaction's AXI-Lite BRESP.

## 1. FSMs in this module

| FSM | Owner | States | Notes |
|---|---|---|---|
| duplicate-doorbell FSM | gpgpu_cmd_csr_adapter | IDLE/ARMED/LAUNCHED/DONE | C-15/B.3 exactly-once launch + sole DOORBELL BRESP owner (see MAS §5, §2.4 — RB-01 Round C3A) |
| launch-watchdog FSM | gpgpu_status_perf_adapter | DISARM/ARM/TIMEOUT | SYS-013 no-silent-hang (see MAS §6) |
| scoreboard alloc FSM | source_id_remap_scoreboard | per-entry active | 16-entry alloc/free; cbb_credit_scoreboard |
| tl_to_axi FSM | gpgpu_tl_to_axi_mem_adapter | IDLE/AW/W/B/AR/R | single-beat per transaction (SYS-230) |

## 2. duplicate-doorbell FSM transition table (C-15/B.3; RB-01 sole BRESP owner / RB-04 reserved-bits / RB-06 descriptor_complete — Round C3A 2026-07-12)

The trigger is the M08-INTERNAL write-decode strobe `doorbell_commit_pulse`
(produced by M08 when its `s_axil` slave port accepts a write to DOORBELL with
`commit==1`). This FSM also drives the DOORBELL transaction's BRESP per MAS
§2.4 (M08 is the sole BRESP owner — no M05 path, no M07 override).

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | `doorbell_commit_pulse` AND `descriptor_complete` (§2.2 RB-06 full predicate) AND `OPERATIONAL` AND `NOT any_active_launch` AND novel sequence | ARMED | snapshot 19 CSR fields (349-bit launch-shadow reg, single write-enable — assert_m08_snapshot_atomic_not_torn); assert `io_host_req_valid=1` with the 19 pins; arm watchdog |
| IDLE | `doorbell_commit_pulse` AND descriptor NOT complete (any RB-06 / RB-04 failure) | IDLE | BRESP=SLVERR (2'b10); log; NO snapshot; NO side effect; NO active-descriptor mutation (assert_m08_reject_no_descriptor_mutation) |
| IDLE | `doorbell_commit_pulse` AND duplicate of DONE cached sequence | DONE | return cached idempotent result; BRESP=OKAY; NO new side effect (assert_m08_dupdb_done_idempotent_11) |
| IDLE | `doorbell_commit_pulse` AND (`any_active_launch` OR non-OPERATIONAL OR invalid sequence) | IDLE | BRESP=SLVERR (2'b10); NO side effect; NO mutation |
| ARMED | `io_host_req_ready==1` within `ARMED_TIMEOUT` | LAUNCHED | BRESP=OKAY (2'b00); deassert `io_host_req_valid`; watchdog counter starts |
| ARMED | `ARMED_TIMEOUT` expires | IDLE | BRESP=SLVERR (2'b10); first-fault; rollback (assert_m08_dupdb_armed_descriptor_complete_9); NO mutation |
| ARMED | duplicate `doorbell_commit_pulse` (same sequence) | ARMED | BRESP=OKAY (NOP-ack) + log dup_in_armed; NO new side effect |
| LAUNCHED | `io_host_rsp_valid==1` matching wg_id within `WATCHDOG_CYCLES` | DONE | cache {wg_id, code, inst_cnt}; surface M05 COMPLETION_*; disarm watchdog |
| LAUNCHED | duplicate `doorbell_commit_pulse` (same sequence) | LAUNCHED | BRESP=OKAY (NOP-ack) + log dup_in_launched; NO new side effect (assert_m08_dupdb_launched_no_second_side_effect_10, SYS-053) |
| DONE | duplicate `doorbell_commit_pulse` same sequence | DONE | return cached idempotent result; BRESP=OKAY; NO side effect |
| DONE | new monotonic sequence OR `DONE_HOLD_CYCLES` expiry | IDLE | retire cached result |

BRESP single-owner invariant (RB-01): every row above emits EXACTLY ONE BRESP
from M08. There is no M05 path that produces a DOORBELL BRESP, and no M07
override for a routed DOORBELL (assert_m08_doorbell_single_bresp_owner).

### Rollback (any state)
- `rst_ni==0` → IDLE.
- `m03_activity_state != OPERATIONAL` → IDLE after drain via M09 FIFO.

### Round C3A assertions added in this FSM

| ID | Assertion | REQ / ref |
|---|---|---|
| assert_m08_doorbell_single_bresp_owner | EXACTLY ONE BRESP is emitted per DOORBELL transaction; it is emitted by M08; no M05-side and no M07-side path produces a DOORBELL BRESP | RB-01 / SYS-053 |
| assert_m08_reject_no_descriptor_mutation | on any SLVERR path (descriptor_complete=false, busy, invalid-sequence, non-OPERATIONAL, ARMED_TIMEOUT), the active descriptor (snapshot register / shadow) is UNCHANGED — reject paths never mutate | RB-01 / RB-06 |
| assert_m08_snapshot_atomic_not_torn | on `doorbell_commit_pulse` latching the snapshot, all 19 fields (349 bits) latch on the SAME cycle (single write-enable); there is no per-field enable that could tear the descriptor — either all 19 latch or none | B.3 / SYS-053 |

## 3. launch-watchdog FSM transition table (SYS-013)

| Current | Event | Next | Action |
|---|---|---|---|
| DISARM | dupdb-FSM enters LAUNCHED | ARM | load counter=WATCHDOG_CYCLES; record wg_id |
| ARM | counter expires before rsp | TIMEOUT | raise first-fault (watchdog_code); `watchdog_timeout_o=1` level; freeze new launches; drain |
| ARM | dupdb-FSM enters DONE for this wg_id | DISARM | disarm; clear counter |
| TIMEOUT | M05 first-fault-clear (authorized) | DISARM | ack; deassert `watchdog_timeout_o`; allow new launches |

## 4. tl_to_axi FSM transition table

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | `io_out_a_0_valid==1` AND opcode=Put* | AW | single-beat AW (AWLEN=0); stamp epoch |
| AW | `m_axi_aw_ready` | W | emit W (WLAST=1) |
| W | `m_axi_w_ready` | B | await B |
| B | `m_axi_b_valid` | IDLE | free scoreboard slot by BID; check epoch |
| (parallel read) IDLE | `io_out_a_0_valid==1` AND opcode=Get | AR | single-beat AR (ARLEN=0); stamp epoch |
| AR | `m_axi_ar_ready` | R | await R (RLAST on the one beat) |
| R | `m_axi_r_valid` (RLAST) | IDLE | deliver to io_out_d_0; check epoch |

## 5. Invariants
- Single-beat per transaction (AWLEN=ARLEN=0, WLAST=RLAST=1).
- source[15:0] preserved in scoreboard; freed only on terminal B/R.
- AW owner lock through WLAST (intra-master; inter-master enforced at M10).
- A duplicate doorbell NEVER causes a second `io_host_req_valid` assertion (SYS-053).
- The watchdog NEVER silently lets a stuck warp hang; timeout → first-fault + fence.
- Epoch stamped on every AXI request into M10; mismatch on B/R → drop+fatal.
- **RB-01 (Round C3A)**: the DOORBELL BRESP has exactly one owner = M08. The
  trigger `doorbell_commit_pulse` is M08-INTERNAL (M08's own write-decode of
  DOORBELL.commit on its `s_axil` slave port); there is NO M05↔M08 doorbell
  signal. The withdrawn Round C2 input `doorbell_commit_req_i` is preserved
  only as audit trail (see header blockquote).
- **RB-06 (Round C3A)**: `descriptor_complete` (MAS §2.2) is the full predicate
  — power-of-two WF_SIZE, alignments, capacity × NUM_WF, no-overflow, ASID
  registered in M04, reserved-bits=0, and the 19-field written-bitmap
  completeness. Any failure → SLVERR + no mutation + no side-effect.
- **RB-04 (Round C3A)**: reserved upper bits of every CSR are masked to zero
  on the atomic snapshot; any non-zero reserved bit at doorbell commit →
  `descriptor_complete=false` → SLVERR.
