---
title: "HIPI Link Lifecycle Training and Error Recovery Contract"
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets HIPI lifecycle
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-logic-phy-datapath-training-and-calibration-contract.md"
  - "local:wiki/protocols/chiplet/hipi-top-integration-clock-reset-power-dft-contract.md"
  - "local:wiki/design-patterns/chiplet/chiplet-boot-lifecycle-security-contract.md"
  - "local:wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf#pages=79-84"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2666756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2676756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2686756E06397BE0A0A5991"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/verification"
  - "concept/hipi"
  - "concept/link-training"
  - "concept/ras"
confidence: high
created: 2026-07-09
updated: 2026-07-14
---

# HIPI Link Lifecycle Training and Error Recovery Contract

## Purpose

The architecture must not treat the HIPI endpoint as an always-ready wire. It needs a modeled lifecycle so host access, DRAM initialization, security policy, debug access and fault recovery have deterministic sequencing.

## Lifecycle State Model

```text
RESET
  -> DOMAIN_RELEASE
  -> LOCAL_POLICY_READY
  -> SIDEBAND_BOOTSTRAP
  -> HIPI_PROFILE_CONFIG
  -> EPHY_INITIALIZATION
  -> HIPI_TRAINING
  -> DATA_READY
  -> LINK_U0_ACTIVE
  -> TRAFFIC_ENABLED

TRAFFIC_ENABLED
  -> QUIESCE
  -> U1_OR_U2
  -> EXIT_LOW_POWER
  -> HIPI_TRAINING

TRAFFIC_ENABLED / HIPI_TRAINING
  -> DEGRADED_OR_RETRAIN
  -> HIPI_TRAINING or FATAL_LINK_FAULT
```

The exact HIPI standard state names and electrical training sequences must be checked against the authoritative standard PDFs when compliance matters. The state model above is the project-level lifecycle contract used by MAS and verification. PDF p.79-p.84 provides the smaller `INIT -> TRAINING -> DATA_READY / ERROR` implementation skeleton; this contract adds power/reset/profile/security and transaction-ownership gates required by the project.

## State Responsibilities

| state | allowed behavior |
|---|---|
| RESET | No host transaction reaches local AXI. Status reports reset cause if CSR path is modeled. |
| DOMAIN_RELEASE | Required power and clocks are stable; each domain releases reset synchronously and reports readiness. |
| LOCAL_POLICY_READY | Lifecycle/security/debug policy is loaded before enabling external traffic. |
| SIDEBAND_BOOTSTRAP | Only bootstrap/control traffic is allowed; version/capability and peer presence are checked. |
| HIPI_PROFILE_CONFIG | Both sides agree on package/profile, protocol adaptation, user width and traffic classes. |
| EPHY_INITIALIZATION | Electrical PHY initialization completes; no normal Packet/Flit traffic is accepted. |
| HIPI_TRAINING | Link training, lane repair/reversal and sideband readiness are modeled or abstracted with per-step evidence. |
| DATA_READY | Mandatory PHY steps passed, but project security and transaction gates may still block traffic. |
| LINK_U0_ACTIVE | Normal data traffic may be accepted. |
| TRAFFIC_ENABLED | TC0-TC3 issue into local fabric according to profile and security rules. |
| QUIESCE | New traffic is blocked; committed Packet/Flit/AXI ownership is drained, checkpointed or canceled. |
| U1_OR_U2 | Data path is idle or powered down per profile; keepalive/wake controls remain available. |
| EXIT_LOW_POWER | Power/clock/reset are restored, state is reconciled and required retraining executes. |
| DEGRADED_OR_RETRAIN | New bulk traffic is blocked or throttled; management/status remains visible. |
| FATAL_LINK_FAULT | Outstanding operations are drained, canceled or poisoned; host sees deterministic error. |

## State Entry and Exit Evidence

| transition | required evidence | failure action |
|---|---|---|
| RESET -> DOMAIN_RELEASE | power-good, clock stable/lock, synchronized reset release per domain | remain reset, record blocking domain |
| DOMAIN_RELEASE -> LOCAL_POLICY_READY | reset cause captured, secure defaults loaded | fatal or restricted recovery |
| LOCAL_POLICY_READY -> SIDEBAND_BOOTSTRAP | debug/test policy closed by default, control clock alive | keep traffic disabled |
| SIDEBAND_BOOTSTRAP -> HIPI_PROFILE_CONFIG | peer/version/capability handshake complete | profile mismatch fault |
| HIPI_PROFILE_CONFIG -> EPHY_INITIALIZATION | profile digest and package mode agree | no EPHY training start |
| EPHY_INITIALIZATION -> HIPI_TRAINING | EPHY ready, active mapping committed, timeout counters reset | retry or fatal per policy |
| HIPI_TRAINING -> DATA_READY | every enabled mandatory step passed for every required lane | bounded retry/degrade/fatal |
| DATA_READY -> LINK_U0_ACTIVE | Link/CPIF ready and Credit/replay epoch reconciled | remain blocked |
| LINK_U0_ACTIVE -> TRAFFIC_ENABLED | security/requester policy and local AXI targets ready | health/status only |
| TRAFFIC_ENABLED -> QUIESCE | stop new accepts and classify outstanding ownership | timeout then cancel/poison/fatal |
| EXIT_LOW_POWER -> HIPI_TRAINING | clocks/resets/profile restored, stale events rejected | retry/fatal |

Transition logic must expose the first blocking condition. A generic timeout bit is insufficient for enterprise debug.

## Training Substate Contract

The selected profile owns the mandatory step list. The courseware p.82 sequence is treated as an implementation profile:

```text
OFFSET -> VREF -> PI_OR_CDA -> DESKEW -> REORDER -> DATA_CHECK
```

Each enabled step records:

```yaml
training_step_result:
  training_epoch:
  step_id:
  lane_mask:
  attempt:
  elapsed_cycles:
  completion_status:
  failure_code:
  result_digest:
```

Rules:

- Disabled optional steps are recorded as `not_selected`, not silently passed.
- A step cannot complete from a pulse belonging to an old training epoch.
- Retry restores the step's documented baseline.
- Mapping or repair change invalidates dependent deskew/reorder/data-check results.
- Manual debug mode cannot force `DATA_READY`; it may only issue steps and inspect results.
- Auto/Manual/Lite names from the courseware are implementation modes, not standard state names.

## Timeouts and Budgets

PDF p.79 gives about 10 ms from power-up to training entry and p.82 gives about 50 ms for full training. These are examples without frozen frequency, lane count, package, PVT or retry count. MAS must instead define:

| budget | unit | owner |
|---|---|---|
| reset/domain release | cycles and time | top/reset controller |
| sideband bootstrap | sideband cycles | sideband controller |
| EPHY initialization | EPHY reference cycles/time | EPHY control |
| each training step | local training cycles | training controller |
| full training | time including retries | lifecycle controller |
| quiesce/drain | protocol/link cycles | Controller |
| U1/U2 entry/exit | standard/profile time | lifecycle controller |
| ARQ recovery | link cycles/time | ARQ engine |

Counter width, clock source and behavior under clock change/gating are part of the budget. Timeout shall fail closed and preserve the first-error snapshot.

## Low-Power and Retrain Contract

- U1/U2 entry starts only after accepted traffic reaches a committed quiescent boundary.
- Sideband and CPIF Event controls needed for wake remain clocked/powered.
- Credit, ARQ, Packet and lane-mapping state are explicitly retained, checkpointed or invalidated.
- Low-power exit creates or validates an epoch before accepting stale completion/credit/event signals.
- The selected profile defines full versus partial retraining; project `Lite` mode lists which calibration evidence remains valid.
- Repeated retrain failure is bounded and escalates to degraded or fatal state.
- Health/status access is maintained where physically possible; bulk and debug traffic remain blocked until authorization returns.

## Error-Recovery Policy

| error | local policy |
|---|---|
| profile mismatch | Do not enable traffic; set profile mismatch status. |
| training timeout | Enter fatal or retrain state; do not issue partial local transactions. |
| Flit CRC/ECC failure | Use configured correction/retry path if modeled; otherwise raise link error and poison affected request. |
| ARQ timeout/exhaustion | Record retry exhaustion, block affected traffic class and notify host. |
| sideband error | Keep TC0 status path alive if possible; otherwise report link down after reset. |
| reset during outstanding | Follow drain/cancel/poison policy and clear outstanding scoreboards. |
| stale event/credit after reset | Reject by epoch, increment stale-response counter and do not mutate current state. |
| lane mapping mismatch | Block DATA_READY, restore previous active profile or enter fatal fault. |
| training step timeout | Capture step/lane/attempt, retry within budget, then degrade or fail. |
| low-power wake failure | Keep traffic blocked, preserve health path and run full recovery sequence. |

Error classes must be separated:

- protocol error: malformed CN/Packet or unsupported profile;
- link error: CRC/ECC/ARQ/Flit state;
- PHY logical error: PRBS, deskew, reorder, repair, training timeout;
- electrical/package error: eye/BER/calibration/physical connectivity evidence;
- system integration error: clock/reset/power/CDC/security/readiness.

The first detecting layer owns the primary fault code. Higher layers may add consequence codes but must not overwrite provenance.

## RAS Counters

```yaml
hipi_link_counters:
  reset_epoch:
  training_epoch:
  sideband_bootstrap_attempts:
  training_attempts:
  training_timeout:
  training_fail_by_step: []
  training_fail_by_lane: []
  profile_mismatch:
  crc_error:
  ecc_corrected:
  ecc_uncorrected:
  arq_request:
  arq_timeout:
  retrain_count:
  stale_event_or_credit:
  low_power_entry:
  low_power_exit:
  low_power_exit_fail:
  degraded_width_entry:
  fatal_link_fault:
```

## Verification Hooks

- Link cannot accept TC1/TC2 traffic before `TRAFFIC_ENABLED`.
- Profile mismatch does not issue AXI.
- CRC/ECC/ARQ error injection reaches local fault log and host-visible status.
- Reset during outstanding produces no orphaned AXI response.
- Debug traffic remains blocked in locked lifecycle state.
- Traffic enable is impossible before every readiness gate passes.
- Every training step can be forced to timeout/fail and reaches the declared bounded recovery path.
- Old-epoch completion, Credit and ARQ events cannot update new state.
- U1/U2 entry drains or accounts for every accepted Packet/Flit/AXI operation.
- Mapping/repair change forces the required retraining subset.
- Automatic retry preserves first-failure evidence.

## Assertions

```text
TRAFFIC_ENABLED -> LINK_U0_ACTIVE && DATA_READY && profile_match && security_ready
DATA_READY -> all_selected_mandatory_steps_passed
training_epoch changes -> old_step_done cannot advance state
QUIESCE -> no new bulk/debug acceptance
U1_OR_U2 -> required wake/control path remains available
reset_epoch changes -> stale response/credit/event cannot commit
retry_count > retry_limit -> eventually DEGRADED_OR_RETRAIN or FATAL_LINK_FAULT
```

## Claim Controls

- `~10 ms` initialization and `~50 ms` full training are courseware examples, not compliance maxima.
- `BER < 1e-12`, PI/DCDL resolution and PAM3 flows require separate EPHY/project evidence.
- A digital training pass does not prove eye mask, package SI/PI or cross-vendor interoperability.
- The upcoming 3D PHY and chiplet test standards are watchlist items, not current Phase A requirements.
