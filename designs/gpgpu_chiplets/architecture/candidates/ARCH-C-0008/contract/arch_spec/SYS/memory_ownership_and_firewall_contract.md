---
title: "Memory Ownership & Firewall Contract (HOST→DEVICE→RESULT; static aperture)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-12
revision: "arch-v3-g3-round-c1-2026-07-12-fatal-cause-enum-mapping"
parent_authority: "memory_subsystem_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/02-hipi-interconnect-and-host-contract.md §Baseline minimal host command ABI"
  - "designs/gpgpu_chiplets/idea/03-memory-and-dram-architecture.md §Coherency decision, §Address model"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-007, SYS-008, SYS-009, SYS-048, SYS-053"
owning_sys_ids: [SYS-007, SYS-008, SYS-009, SYS-048, SYS-053]
owner_role: host_abi_owner
verification_method:
  - "ownership state-machine assertions"
  - "HOST→DEVICE→RESULT→HOST transition tests"
  - "DEVICE_OWNED bulk R/W negative test"
  - "ownership/fence litmus tests"
  - "static aperture boundary negative tests"
implementation_status: authoritative
evidence_status: architecture-target
---

# Memory Ownership & Firewall Contract

## 1. Buffer ownership state machine (SYS-048)

```text
HOST_OWNED → (host fences after load) → DEVICE_OWNED
DEVICE_OWNED → (matching completion/fault + drain/cancel/poison + launch_sequence latch) → RESULT_READY
RESULT_READY → (host readback fence) → HOST_OWNED
```

- Only one active launch at a time.
- HIPI bulk R/W to a DEVICE_OWNED buffer MUST be rejected (fail closed).
- Control/status path is NOT affected by buffer ownership (always available in OPERATIONAL).
- Faulted result may expose diagnostics + read-only allowed regions only; MUST NOT imply valid inference output.

## 2. Doorbell atomicity (SYS-048)

- Doorbell acceptance is the ONLY commit point.
- Atomic snapshot of shadow descriptor → active descriptor.
- Torn descriptor, duplicate doorbell, busy-time active-field mutation, stale completion = fail closed.
- Same `launch_sequence` correlates shadow, doorbell, active descriptor, `GPU.io_host_req`, completion record.

## 3. Exactly-once side effects (SYS-053)

- Replay/duplicate transport sequence → cached completion OR explicit duplicate error.
- NEVER a second DRAM write, CSR write, or GPGPU launch.
- Completion visibility stays correlated to one launch sequence.

## 4. Static address firewall (SYS-008, SYS-009)

- Reset-default-deny.
- Opened only after compatibility + policy check.
- 1-4 static windows; fixed apertures only.
- NO IOVA/page-table translation.
- All regions non-overlapping.
- GPGPU master can NEVER access CSR. HIPI control master can NEVER access DRAM. Static firewall does not depend on software correctness.

## 5. Cache maintenance (SYS-007)

- Host-side: external driver/runtime responsibility.
- Use pinned/non-cacheable host buffers OR explicit clean/invalidate.
- Device-side: software-managed non-coherent; explicit fence after provisioning; explicit readback fence before ownership reclaim.

## 6. Pre/post-conditions per ownership state

| State | Pre | Post |
|---|---|---|
| HOST_OWNED | initial or after readback fence | host free R/W; device must not touch |
| DEVICE_OWNED | host fence after load; doorbell accepted | host bulk R/W denied; device computes |
| RESULT_READY | completion/fault + drain + launch_sequence latch | host may read result/fault; readback fence transitions back |

## 7. Failure handling

| Event | Response |
|---|---|
| HIPI bulk op on DEVICE_OWNED | reject + first-fault |
| duplicate doorbell | cached completion or duplicate error; no side effect |
| stale completion (mismatched launch_sequence) | reject + first-fault |
| fault during execution | drain → cancel/poison → RESULT_READY (diagnostics-only) |
| reset during outstanding | drain → cancel/poison → reset_epoch increment; stale responses fatal |

## 8. Firewall decision → fabric fatal-cause enum mapping (SYS-008, SYS-009; Round C1 2026-07-12; canonical 5-value form G3 Round C1 reconciliation 2026-07-12 Decision 1)

> **Round C1 2026-07-12; canonical 5-value form (G3 Round C1 reconciliation 2026-07-12 Decision 1).**
> The M10 fabric fatal surface is a single 3-bit mutually-exclusive cause enum
> `fabric_fatal_cause_o[2:0]` (M10 MAS §1, M10 FSM §11). The canonical 5-value enum is frozen as
> NONE=000, SECURITY=001, PROTOCOL=010, TIMEOUT=011, RESERVED=100 (3'b101/3'b110/3'b111
> reserved-illegal). The firewall decision (consumed by M10 at AW/AR-accept) maps into this enum
> **consistently and without bit reuse** with the protocol/timeout causes. The Round B shared
> `fabric_fatal_o[3]` cause bitmap is withdrawn; the earlier Round C1 wider 8-value form
> (STALE_EPOCH / DECODE_OR_FIREWALL / SERVICE_TIMEOUT / WLAST_STALL) is collapsed into PROTOCOL
> and TIMEOUT by Decision 1.

| M04 `firewall_decision_i[1:0]` | M10 synth action on AW/AR | M10 `fabric_fatal_cause_o[2:0]` | Symbolic | Notes |
|---|---|---|---|---|
| `2'b00` ALLOW | forward to slave; normal scoreboard lifecycle | `3'b000` | NONE | not a fault; cause stays at its current first-fault value |
| `2'b01` DENY_DEVERR (DECERR) | absorb full W burst (write) then synthesize DECERR (BRESP=3) with BID = accepted AW's ID + epoch; single terminal | `3'b010` | PROTOCOL | deterministic firewall-deny terminal-cause (NOT a timeout, NOT SECURITY); same PROTOCOL bucket used by M10 decode-miss (REQ-M10-F10), stale-epoch response, late-real-after-synth, and any B-without-accepted-AW-context integrity violation. Deterministic DENY is a protocol-terminal category — the BRESP value carries the DEVERR-vs-SLVERR distinction, not the cause enum. |
| `2'b10` DENY_SLVERR (SLVERR) | absorb full W burst (write) then synthesize SLVERR (BRESP=2) with BID = accepted AW's ID + epoch; single terminal | `3'b010` | PROTOCOL | same PROTOCOL cause value as DENY_DEVERR (both are deterministic firewall-deny terminal-cause — not a timeout, not SECURITY). |
| `2'b11` reserved / illegal | do NOT forward; latch `slot.frozen`; M03 LOCKED_FAIL_STOP via M05 | `3'b001` | SECURITY | reserved firewall encoding is a security event (SYS-009 fail-closed); the firewall is the security owner, so ONLY the `2'b11` reserved/illegal encoding is SECURITY. Deterministic DENY (DEVERR/SLVERR) is PROTOCOL, not SECURITY. |

### 8.1 Bit-reuse invariants (canonical 5-value form, G3 Round C1 reconciliation 2026-07-12 Decision 1)

- The firewall-cause enum values map as: `NONE` (ALLOW), `PROTOCOL` (deterministic DENY_DEVERR /
  DENY_SLVERR terminal-cause), `SECURITY` (reserved `2'b11` / strap-invalid / security-class).
  These are **distinct** from the timeout-cause value `TIMEOUT=3'b011` (service-timeout /
  WLAST-stall — formerly the wider-form SERVICE_TIMEOUT and WLAST_STALL buckets, collapsed by
  Decision 1). No bit reuse. Enum values `3'b100` (RESERVED), `3'b101`, `3'b110`, `3'b111` are
  reserved / reserved-illegal per the canonical 5-value enum and never emitted by Round C1 logic
  (M10 FSM §11).
- Late-real-after-synth (a would-be double completion for an already-frozen slot) is reported as
  `PROTOCOL` (`3'b010`) — it is a B-without-accepted-AW-context integrity violation. It does NOT
  consume a reserved enum slot and is NOT SECURITY under the canonical 5-value form.
- A security-tagged firewall DENY (e.g., an attempted access to a reserved aperture that the
  static matrix in `minimal_address_firewall_contract.md` §2 forbids, surfaced as DENY_DEVERR or
  DENY_SLVERR by M04) is reported as `PROTOCOL` for the deterministic terminal (recoverable for
  the master, fatal at the fabric level), and MAY additionally be tagged as SECURITY at M05
  first-fault if the static access matrix characterizes the attempt as a security event
  (SYS-009). The two layers do not collide on the enum: the fabric enum reports the
  deterministic-terminal category; the M05 first-fault tag carries the SYS-009 security
  classification. Only the firewall `2'b11` reserved encoding itself is SECURITY on the fabric enum.
- No orphan-W cause value exists (G3 Round C1 reconciliation 2026-07-12 Decision 2 withdraws
  orphan-W entirely; W-without-AW is a progress path in M10 FSM §10, not a fault). The withdrawn
  Round B cause value is NOT reused by any of the above — `3'b100` (RESERVED), `3'b101`,
  `3'b110`, `3'b111` stay reserved, not assigned to orphan-W or any protocol fault.
