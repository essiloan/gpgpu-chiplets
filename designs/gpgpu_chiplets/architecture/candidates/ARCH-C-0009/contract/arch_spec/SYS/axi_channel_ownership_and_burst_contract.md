---
title: "AXI Channel Ownership, Burst & Response-Routing Contract (AW/W/B/AR/R)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-12
revision: "arch-v3-g3-round-c1-2026-07-12-opp-bound-fairness-fatal-enum"
parent_authority: "dual_axi_fabric_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md §5.2"
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §AXI4 channel ownership、burst 与 response-routing contract"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-046, SYS-047, SYS-051, SYS-053, SYS-055"
owning_sys_ids: [SYS-046, SYS-047, SYS-051, SYS-053, SYS-055]
owner_role: interconnect_owner
verification_method:
  - "AW/W association assertion: write_owner locked at AW accept, held through WLAST"
  - "dual-master random skew/backpressure test"
  - "deny-write stress: consume-all-W-then-one-DECERR"
  - "BID/RID scoreboard: unexpected/stale/cross-master response = fatal"
  - "burst boundary test: 4 KiB / DRAM aperture / ownership-buffer non-cross"
implementation_status: authoritative
evidence_status: architecture-target
---

# AXI Channel Ownership, Burst & Response-Routing Contract

AXI4 has 5 independent channels (AW, W, B, AR, R). W has no WID in AXI4. If write_owner is not explicitly tracked, address+data can mis-pair across masters. This contract freezes the ownership and routing rules.

## 1. AW/W ownership (SYS-051)

| Rule | Behavior |
|---|---|
| AW accept | AW handshake allocates `write_owner` = master that accepted |
| W owner lock | only write_owner's W beats advance; lock held until `WLAST` handshake |
| Cross-master W interleave | FORBIDDEN |
| **AW-before-W ordering (L-02, Round C1 2026-07-12; G3 Round C1 reconciliation 2026-07-12 Decision 2)** | The M09/M12 CDC bridges expose 5 independent per-channel FIFOs (AW/W/B/AR/R), so AW and W arrive unordered. M10 establishes AW-owner context before admitting W beats via the **single registered W-gate**: `WREADY_N` per master is a registered output that is a pure function of the AW-scoreboard state (combinational scoreboard read → registered WREADY). W beats are forwarded only when `w_gate_for_owner[N]==1` (a live AW slot exists) AND the registered WREADY is asserted. **AW/W independent arrival is a progress path, NOT an error (RVA-06 + Decision 2):** a W arriving before its matching AW is backpressured by the registered `WREADY_N=0` AND simultaneously the W-gate monitor counter `w_wait_cnt[N]` asserts `aw_boost_req[N]` to the arbiter, which force-advances master N's AW-accept into the next free slot (reserved; HIGH cannot refill it) so the AW lands and creates the scoreboard context. **There is NO orphan-W path of any kind in M10 (Decision 2):** no orphan-W FSM, no orphan-W terminal, no `assert_m10_orphan_w_poison_decerr_14`, no fabricated BID, no B-without-AW. Master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02), NOT by M10. The Round-B `W_GATE_ORPHAN_THRESHOLD=8` and the 8-cycle orphan-W synthetic terminal are withdrawn (RVA-07); the earlier "refined Round C1" orphan-W-on-epoch-rollback abandonment policy is also withdrawn by Decision 2. The W-gate is NOT a separate FSM state (RVA-08/09). Assertions: `assert_m10_aw_before_w_owner_gate_24` + `assert_m10_no_combinational_ready_loop_8` (extended to the W mux) + the pure invariant `assert_m10_no_b_without_aw_context_14b` (kept as an invariant — the fabric NEVER generates a B without an accepted AW context — not as a positive orphan-W terminal). |
| GPGPU write | AWLEN=0; one 128-byte beat; WLAST=1 always |
| HIPI bulk burst | ≤16 beats (2 KiB max); INCR only; no cross 4 KiB / DRAM aperture / ownership-buffer boundary; no WRAP / FIXED / narrow |

## 2. B/R response routing (SYS-051)

| Channel | Routing key | Release of context |
|---|---|---|
| B | `BID` + live transaction context | after terminal `BVALID/BREADY`; ID/owner context freed |
| R | `RID` + expected beat count | after `RLAST` handshake; context freed |
| ID pools | GPGPU `0x00..0x0F`; HIPI `0x10..0x17` (disjoint) | no ID reuse before terminal |

## 3. Failure handling (SYS-051, SYS-053)

| Event | Response | Fatal cause (canonical 5-value enum, Decision 1) |
|---|---|---|
| unexpected BID/RID (no live context) | fatal first-fault; block new requests | `M10_FF_PROTOCOL` |
| stale BID/RID (reset_epoch mismatch / stale-epoch response) | fatal first-fault; response dropped, NOT delivered to master | `M10_FF_PROTOCOL` (stale-epoch is a protocol cause) |
| cross-master response leakage | fatal | `M10_FF_PROTOCOL` |
| AW/W owner mismatch | fatal first-fault | `M10_FF_PROTOCOL` |
| **B generated without an accepted AW context (RVA-06)** | NEVER happens — fabric-suppressed; if ever observed, fatal first-fault | `M10_FF_PROTOCOL` |
| **fabricated or reserved BID outside master real ID pool (RVA-06)** | NEVER happens — synthetic terminals always carry the owning master's OWN real ID; if ever observed, fatal first-fault | `M10_FF_PROTOCOL` |
| **orphan-W — WITHDRAWN entirely (G3 Round C1 reconciliation 2026-07-12 Decision 2)** | M10 has NO orphan-W path. W-before-AW is a progress path (registered `WREADY_N=0` backpressure + `aw_boost_req[N]` AW-priority-boost/reserve). Master abandonment during reset is handled by the M09/M12 `reset_epoch_handoff` drain (RVC-01/02). The withdrawn row is preserved as history only. | (none — path withdrawn) |
| late real B/R after SYNTH_SENT | fatal first-fault; MUST NOT produce a second master-observable completion | `M10_FF_PROTOCOL` (late-real-after-synth is an integrity violation, B-without-accepted-AW-context category) |
| firewall reserved encoding (`firewall_decision_i==2'b11`) | fatal first-fault; do NOT forward; poison slot; M03 LOCKED_FAIL_STOP via M05 | `M10_FF_SECURITY` |
| firewall deterministic DENY (DENY_DEVERR or DENY_SLVERR) terminal | absorb full W burst (write) then single DECERR/SLVERR terminal; NOT a timeout; cause reported for the deterministic terminal category | `M10_FF_PROTOCOL` (deterministic firewall-deny terminal-cause — not a timeout, not SECURITY) |
| decode-miss (M10 LUT, not firewall) | DECERR terminal; not a timeout; deterministic terminal category | `M10_FF_PROTOCOL` (decode-miss is a protocol cause) |
| per-slot timeout (1024 cycles) | SLVERR/DECERR synthetic terminal; `terminal_latched=1` freezes slot's other watchdogs (RVA-10); first-fault | `M10_FF_TIMEOUT` |
| WLAST-stall timeout (256 cycles) | SLVERR synthetic terminal; `terminal_latched=1`; first-fault | `M10_FF_TIMEOUT` |
| denied write (firewall/decode deterministic terminal) | consume all required W beats, then emit exactly one DECERR; not a fatal at the master-observable layer (handled terminal); cause is reported at the fabric level as PROTOCOL | `M10_FF_PROTOCOL` |

## 4. Decode/error sink (SYS-009)

- Invalid address or firewall-rejected write must absorb complete W burst then return exactly one deterministic DECERR.
- Read to invalid address returns DECERR with matching RID.
- No silent drop; all errors logged to first-fault.

## 5. Read/write fairness (SYS-047)

- AR and AW arbitrate independently at a single per-channel accept point.
- **Each channel provides bounded forward progress — opportunity-count bound (Round C1 2026-07-12, TARGET, NOT yet proven)**: a continuously-eligible requester is granted within **≤5 eligible-grant-opportunities** when a HIGH rival is active (4 HIGH-handshake grants that exhaust the `Q_HIGH=4` quota + 1 forced EQUAL grant) and within **≤2 eligible-grant-opportunities** under same-class (both EQUAL) round-robin. An eligible-grant-opportunity is a cycle on which the scoreboard is not slot-full AND at least one AW/AR requester is VALID-asserting; slot-full cycles are environment stalls and do NOT count. The HIGH-quota counter re-arms ONLY on the forced-grant handshake (RVA-05); the next free slot is reserved for the forced winner so a HIGH requester cannot refill it (RVA-04). Class policy: a requester is HIGH for an arbitration window iff it carries a marked TC_RAS/secure transaction; otherwise both requesters are EQUAL and RR. Derivation in MAS M10 §5.4; SVA template (with environment `assume` blocks, RVA-02) in MAS M10 §5.3 (`assert_m10_arb_bounded_service_23`).
- **Withdrawn (Round C1 2026-07-12)**: the Round-B wall-clock bound `W_max_awar=7` (unsaturated) and `24583` cycles (saturated), and the `AGE_MAX=3` aging-override mechanism — they were derived under an internally-contradictory construction (RVA-01..05) and are NOT the active arbitration bound. They appear only in the `withdrawn_2026_07_12_round_c1` historical note in MAS M10.
- **Formal-proof OBLIGATION (NOT yet proven)**: `OI-M10-ARB-BSV-01` proves `assert_m10_arb_bounded_service_23` by BMC + k-induction on the forced-grant arbiter + scoreboard FSM under the §5.3 environment assumptions. Until closed, the bound is a TARGET, not RTL-proven.
- Write-owner lock cannot be held indefinitely by W-stall (WLAST-stall timeout frozen at 256 cycles); the slot's `terminal_latched` bit freezes both watchdogs on the first synth terminal (RVA-10).
- Dual-master saturation test: GPGPU + HIPI with random skew must complete both streams.

## 6. Timing isolation (SYS-055)

- No master/slave/CDC interface may have input-to-output combinational path.
- Project-owned skid/register slices at every 1024-bit boundary (see `wide_datapath_pipeline_budget.yaml` WPB-01..06).
- Combinational-loop lint enforced; stall-payload stability asserted.

## 7. Burst contract (SYS-028, SYS-061)

- GPGPU: always single-beat (ARLEN/AWLEN=0, 128-byte, WLAST=1).
- HIPI bulk: INCR only, ≤16 beats, ≤2 KiB; never crosses 4 KiB / DRAM aperture / ownership-buffer boundary.
- No WRAP, FIXED, or narrow transfer.
- AXI address must be 128-byte aligned.

## 8. Exactly-once side effects (SYS-053)

Replay/duplicate transport sequence or doorbell must never produce a second DRAM write, CSR write, or GPGPU launch. HIPI endpoint returns cached completion or explicit duplicate error. Transaction sequence tracked end-to-end.
