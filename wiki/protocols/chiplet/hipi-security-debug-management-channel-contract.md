---
title: "HIPI Security Debug and Management Channel Contract"
type: protocol-note
status: reviewed
scope: Babel/cadence_harness HIPI management and debug access
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-courseware-evidence-and-gap-audit-2026-07-14.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf#pages=92-95"
  - "local:wiki/design-patterns/chiplet/security-threat-model-and-attack-surface.md"
  - "local:wiki/design-patterns/chiplet/enterprise-ras-telemetry-observability-architecture.md"
  - "local:wiki/interfaces/debug-dfx/test-debug-telemetry-access-interface-contract.md"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2666756E06397BE0A0A5991"
source_quality: internal-derived
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/verification"
  - "concept/hipi"
  - "concept/security"
  - "concept/debug"
confidence: high
created: 2026-07-09
updated: 2026-07-14
---

# HIPI Security Debug and Management Channel Contract

## Decision

HIPI management/debug traffic must be modeled as a privileged, auditable traffic class. It must not become a permanent production debug backdoor or a bypass around address-map, lifecycle and security-domain checks.

PDF p.92-p.95 presents a courseware D2D Debug profile with `Start_Ctrl`, `Trigger`, `Capture` and `AXI Master`. This section adopts the architectural separation, not its numerical defaults. Values such as 128-cycle timeout, 8 retries, 64-bit masks, FIFO sizes, 4K/16K capture depth, 8M storage, AXI outstanding 16 and 256/512-bit bus width remain profile candidates until MAS freezes them.

## Debug Architecture

```text
HIPI/SoC observation sources in multiple clock domains
  -> source-specific snapshot or CDC adapter
  -> timestamp and event normalization
  -> Start_Ctrl
  -> Trigger engine
  -> Capture engine / ring buffer
  -> AXI DMA or bounded register readout
  -> protected memory aperture / offline analysis

APB/CSR configuration + lifecycle/security policy
  -> every control block

Fault/status path
  <- overflow, timeout, denied access, DMA error, trigger/capture completion
```

### Source Classes

| class | examples from PDF p.92 | capture rule |
|---|---|---|
| protocol | AXI address/data, Packet/CN/parser state | sample at committed transaction boundary; payload disabled by default |
| link | CPIF data/control, CRC/ECC/ARQ, Credit, link state | capture metadata and pointers before payload |
| PHY logical | LTSM/LCMSM, training step, lane/repair, PRBS error | per-lane status plus epoch |
| interrupt/error | fault/interrupt event | lossless event queue or sticky snapshot |
| user trace | courseware `UDI_TRACE` example | versioned schema and explicit producer contract |

Raw multi-bit asynchronous buses cannot be synchronized bit-by-bit into one debug clock. Each source uses one of:

- source-domain coherent snapshot with request/ack;
- asynchronous FIFO carrying a versioned record;
- Gray-coded counter sampled with documented tolerance;
- static status held stable through an acknowledged read;
- event toggle plus source-domain payload retention.

## Start Control Contract

`Start_Ctrl` owns one debug session state machine:

```text
IDLE -> AUTHORIZED -> ARMING -> ARMED -> TRIGGERED -> DRAINING
  -> COMPLETE or ERROR -> ZEROIZE -> IDLE
```

Required behavior:

- Latch requester, lifecycle state, profile version and capture schema at session start.
- Validate source mask, destination aperture, maximum bytes and DMA permissions before arming.
- Reject overlapping sessions unless multi-session behavior is explicitly implemented.
- Bound start/end handshake and retry; profile values are not hard-coded from the PDF.
- A reset, link retrain or lifecycle lock transition aborts or safely finalizes the session.
- Session completion is visible even when data-plane traffic is degraded.

## Trigger Engine Contract

Supported trigger primitives may include:

| trigger | semantics | required controls |
|---|---|---|
| value/mask | `(signal & mask) relation expected` | width, signedness and X policy |
| edge | rising/falling/either | source-domain edge capture and deglitch policy |
| state | FSM/step/lifecycle equals selected value | schema version and legal-state validation |
| counter | event count reaches threshold | saturation, reset and epoch |
| sequence | ordered events within a window | timeout and overlap policy |
| software | authorized explicit fire | audit and rate limit |

Combinational AND/OR/sequence composition must be bounded. Configuration commits atomically while disarmed; partial writes cannot transiently arm a permissive trigger. The actual trigger record includes the synchronized timestamp, source domain, trigger ID and matched primitive bitmap.

## Capture Engine Contract

PDF p.93 uses a ring buffer with pre/post-trigger windows. Enterprise behavior:

- Ring buffer writes normalized trace records, not arbitrary concatenations of live buses.
- Every record has `schema_version`, `source_id`, `timestamp`, `session_id`, `epoch`, `flags`, `payload_length` and integrity metadata.
- Pre-trigger history freezes at a deterministic trigger index.
- Post-trigger count is explicit and cannot overwrite the trigger record.
- Multiple sources define arbitration and drop priority.
- Overflow policy is one of `stop_on_full`, `drop_low_priority`, or `overwrite_oldest_before_trigger`; it is never implicit.
- Overflow/drop counts are sticky and included in the exported evidence.
- Capture completion cannot race DMA ownership of the same buffer.
- Debug buffer content is zeroized on lifecycle close, reset policy or ownership transfer as required.

Example trace header:

```yaml
hipi_trace_record:
  schema_version:
  session_id:
  source_id:
  source_clock_id:
  timestamp:
  reset_epoch:
  training_epoch:
  trigger_id:
  flags: [pre_trigger, trigger, post_trigger, dropped_before]
  payload_length_bytes:
  payload_crc:
```

## AXI Master and DMA Contract

PDF p.92/p.94 proposes an AXI Master for status reads, configuration writes and capture upload. Project boundary:

- CPU configuration normally uses a bounded slave CSR/APB path; debug DMA is a separate requester.
- Destination base/limit, requester/security domain and maximum transfer bytes are validated before first AW/AR.
- Burst generation obeys 4 KiB boundaries and local AXI profile limits.
- Outstanding depth is a MAS parameter, not inherited as 16.
- WSTRB, WLAST, BRESP, timeout and partial-write failure are handled explicitly.
- DMA cannot target frozen GPGPU/DRAM control space outside the authorized trace aperture.
- Capture producer and DMA consumer use ownership pointers or a descriptor protocol; Credit is not an authorization mechanism.
- Fatal DMA error stops further issue, records completed bytes and preserves source evidence where possible.
- Normal compute traffic has QoS protection; debug must not create an unbounded denial of service.

## Sensitive Data Policy

| data class | production default | debug-unlocked behavior |
|---|---|---|
| state/error counters | readable | readable |
| addresses/requester IDs | masked or policy-limited | authorized capture only |
| Packet/Flit payload | disabled | explicit narrow source and duration |
| model/input/output data | denied | exceptional authorization and audit |
| key/security/lifecycle internals | never captured | dedicated security approval only |
| analog calibration codes | status-level only | per-lane authorized diagnostics |

Trace export has retention, zeroization and access-log policy. Encryption/authentication requirements for off-chip storage are system-security decisions and must be stated if applicable.

## Diagnostic Scenario Boundaries

### Training Stuck

Trigger on `(training_state == selected_step) && watchdog_expired`. Capture step/lane/attempt, command/status, active profile digest, calibration result, reset/clock/power readiness and first-error snapshot. Payload data is unnecessary.

### Packet/Link Integrity Error

Trigger on malformed CN, CRC error, ECC uncorrectable or ARQ exhaustion. Capture Packet cursor metadata, Flit Header/Tail, mode, replay/Credit pointers and neighboring control events. Do not automatically capture user payload.

### Electrical Symptom

PDF p.95 suggests capturing RX digital waveform to draw an eye. A normal digital capture cannot prove an analog eye opening. It may show lock loss, transition density, sampled errors or phase-code correlation, but eye compliance requires EPHY sampler/phase sweep, BERT, oscilloscope or equivalent electrical evidence.

## Channel Separation

| channel class | allowed access | gating |
|---|---|---|
| health/status | read link, reset, fault and telemetry status. | available in normal and degraded states when possible. |
| lifecycle/security | write limited policy controls, lock state or debug authorization. | privileged requester and lifecycle state. |
| debug trace | read trace buffers, halt status or selected counters. | debug-unlocked state only. |
| DFT/test | test-mode controls and scan/JTAG-adjacent hooks if modeled. | test lifecycle only; never default runtime. |
| fatal recovery | request link reset, wrapper reset or safe fault acknowledgement. | restricted command set, logged. |

## Security Rules

- Every management/debug transaction must carry requester identity and privilege metadata after HIPI decode.
- Default policy is deny for debug/test writes until lifecycle state opens them.
- Bulk data traffic cannot impersonate management traffic through a packet field mismatch.
- Debug access must not expose raw frozen GPGPU internal state unless the wrapper contract explicitly provides it.
- Security faults must be observable through counters or fault queue without requiring the denied operation to succeed.
- Debug DMA is restricted to a dedicated aperture and cannot be reprogrammed after arm without aborting the session.
- Trigger/capture configuration commits atomically and is immutable while armed.
- Trace records carry schema/session/epoch metadata so stale data cannot be mistaken for the current run.
- Production policy disables raw Packet/Flit/model-data capture by default.
- Test/loopback/manual-training overrides are separate privileges from passive status read.

## Audit Fields

```yaml
hipi_management_audit:
  session_id:
  requester_id:
  traffic_class:
  privilege:
  lifecycle_state:
  target_region:
  operation:
  allow_deny:
  fault_code:
  timestamp_counter:
  source_mask:
  destination_aperture:
  requested_bytes:
  completed_bytes:
  overflow_or_drop_count:
  trace_schema_version:
```

## Verification Hooks

- Non-privileged debug write is denied and logged.
- TC2 bulk packet cannot reach debug CSR aperture.
- Lifecycle lock transition closes debug access before accepting new debug commands.
- Link degraded state still permits minimal health read if the model supports it.
- Fatal recovery command does not modify GPGPU/DRAM core parameters.
- Old-epoch trace or completion cannot satisfy a new session.
- Trigger configuration cannot change while armed.
- Capture overflow follows the configured policy and remains observable.
- AXI DMA never crosses the authorized aperture or a 4 KiB boundary illegally.
- Lifecycle lock aborts/zeroizes sensitive capture according to policy.
- Multi-clock source snapshots are coherent and do not combine unrelated cycles.
- Digital capture is never reported as analog eye/BER compliance evidence.

## Assertions and Coverage

```text
session_armed -> authorization_valid && destination_valid && schema_valid
lifecycle_locked -> !raw_payload_capture_enabled
dma_aw_valid -> address inside authorized debug aperture
capture_frozen -> write_pointer stable except controlled post-trigger drain
old_session_completion -> no current-session state update
overflow -> overflow_status eventually visible
trigger_done -> exactly one trigger record per session unless retrigger mode is explicit
```

Coverage crosses:

- trigger type x source class x lifecycle state;
- pre/post window x overflow policy x DMA backpressure;
- reset/retrain x session state x zeroization outcome;
- requester privilege x target aperture x allow/deny;
- source clock domain x CDC mechanism x capture result;
- fault type x first-error snapshot x host-visible report.

## Evidence Gate

Before claiming production-ready debug:

- CSR/trace schema, access-control matrix and memory aperture are frozen.
- Verilator+C++ tests cover session, trigger, ring buffer, DMA and negative access.
- SVA/formal checks address bounds, immutability, old-epoch rejection and no unauthorized issue.
- CDC/RDC report covers every source adapter and reset interaction.
- Security review covers payload exposure, zeroization, denial of service and lifecycle transitions.
- Synthesis/STA covers wide trigger compare, timestamp fanout and capture-memory paths.
