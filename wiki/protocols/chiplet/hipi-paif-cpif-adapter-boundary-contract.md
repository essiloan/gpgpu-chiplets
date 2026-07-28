---
title: "HIPI PAIF CPIF Adapter Boundary Contract"
type: protocol-note
status: reviewed
scope: Babel/cadence_harness HIPI protocol/link/PHY boundaries
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-phase-a-profile-and-traffic-class-contract.md"
  - "local:wiki/protocols/chiplet/hipi-controller-packet-flit-credit-implementation-contract.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf#pages=22,53,58,77-79"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2666756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2676756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2686756E06397BE0A0A5991"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification, physical-design]
topic_tags:
  - "area/chiplet"
  - "area/rtl"
  - "concept/hipi"
  - "concept/protocol-stack"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-14
---

# HIPI PAIF CPIF Adapter Boundary Contract

## Source and Claim Boundary

`PAIF` and `CPIF` are HIPI layer boundaries, but PDF p.53/p.58 also adds implementation-specific width and Credit signal examples. This document uses three labels:

- `standard-summary`: behavior already extracted from P3/P4/P5 and still requiring clause-level compliance review.
- `courseware-profile`: widths, signal names or Credit extensions shown in the local PDF.
- `project-contract`: requirements added to make the Phase A adapter deterministic and verifiable.

Do not cite a `courseware-profile` item as `GB/T 46280 requires ...`.

## Stack Boundary

The local HIPI reference separates protocol, data-link and PHY-facing functions. The architecture should preserve that separation even if Phase A uses an abstract or behavioral model.

```text
Host transaction intent
  -> protocol adapter: AXI / HAI / custom profile packetization
  -> PAIF boundary
  -> data-link layer: Flit, CRC/ECC, ARQ, low-power/bandwidth control
  -> CPIF boundary
  -> logic/electrical PHY abstraction
  -> package lanes and sideband
```

## Boundary Responsibilities

| boundary | local responsibility |
|---|---|
| protocol adapter | Classify traffic, form/parse packets, preserve channel order and requester/security metadata. |
| PAIF | Carry protocol-layer packet data and backpressure semantics into the link layer. |
| data-link | Build Flits, insert/check CRC/ECC, track retry/replay, expose link error counters. |
| CPIF | Carry PHY-facing data/control information without leaking protocol fields into physical planning. |
| PHY abstraction | Model training, lane repair, sideband readiness and link-up/down status at the right fidelity. |

## Data Type and Width Contract

| boundary object | semantic type | width authority | framing owner |
|---|---|---|---|
| PAIF TX/RX | complete protocol Packet slots | P2/P3 plus selected local profile | Protocol/Link boundary |
| Flit payload | 16/32/48/60 Byte payload | P3 | Link Layer |
| framed Flit | Header + Payload + Tail | P3 | Link Layer |
| CPIF data | Link-PHY parallel data | P4/P5 profile | CPIF wrapper |
| CPIF event | command/request/ack/status | P4/P5 profile | CPIF wrapper and PHY controller |
| sideband packet | cross-Die low-speed control | P4/P5 profile | PHY sideband controller |

PDF p.53 的 768-bit example 可容纳 `3 x 256-bit Packet`，也可把同一并行面解释为 `6 x 128-bit payload slices`。它不能证明六个完整 16B Flit，因为完整 Flit 还包含 Header/Tail。MAS 必须分别冻结 Packet slot、payload slot、framing storage 和 serialization mapping。

## PAIF Directional Contract

Based on the existing P3 summary:

| path | source -> destination | data/valid | flow control |
|---|---|---|---|
| TX | Protocol -> Link | `TXdata`, `TXvalid` | `TXready` from Link; current summary says `1=backpressure` |
| RX | Link -> Protocol | `rxdata`, `rxvalid` | `rxready` from Protocol; current summary says `1=backpressure` |
| low power | Protocol <-> Link | `lp_sw_cmd/req/ack/sts` | transaction-specific |

PDF p.58 uses conventional `paif_tx_valid/paif_tx_ready` wording and adds `paif_tx_credit_ret`/`paif_rx_credit_init`. Until the authorized P3 interface table is checked:

- Keep standard PAIF signals in one wrapper and local Credit extension in another interface.
- Rename the current-standard `ready` interpretation to internal `stop` or `backpressure` immediately at the boundary.
- Do not infer acceptance from signal name alone.
- Use an explicit handshake assertion for the selected polarity.
- Record Credit capacity, unit, direction and reset epoch in MAS.

### PAIF Stability and Atomicity

- While an offered Packet is blocked, all Packet bits and slot-valid metadata remain stable.
- A multi-slot beat identifies which Packet slots are valid; unused slots are deterministic.
- Backpressure cannot partially accept one Packet segment.
- Low-power request starts only at a committed Packet boundary.
- Profile mismatch or malformed Packet blocks local issue and records a layer-specific error.

## CPIF Directional Contract

The current P4/P5 summary identifies five groups:

| group | examples | integration rule |
|---|---|---|
| common control | `ResetN` | reset ownership and release order are explicit |
| TX data | `TXData`, `TXDataVld`, `TXDataClk`, `TXClk` | data and clock relationship constrained; LSB/byte ordering frozen |
| TX control | `TXMode`, `TXResetN`, `TXLPC`, `TXReady`, TX Event | no data issue until TXReady/profile/training gates pass |
| RX data | `RXData`, `RXDataVld`, `RXDataClk` | receive clock domain and CDC/reorder ownership declared |
| RX control | `RXMode`, `RXResetN`, `RXReady`, RX Event | reverse-direction Event support is not omitted |

Event transaction contract:

```text
producer presents EventCmd and one-cycle EventReq in EventClk domain
  -> consumer captures exactly once
  -> consumer executes or rejects deterministically
  -> EventAck and EventStatus return in the defined direction
  -> timeout/retry policy records duplicate or lost transaction
```

`EventClk` needed for wake, low-power exit or command completion remains active when data clocks are gated. `EventStatus=0x00` success and opcode encodings require final P4/P5 clause verification before compliance use.

## CPIF vs Sideband

```text
Local LINK <-> CPIF <-> Local PHY <-> package sideband/Lanes <-> Remote PHY
```

- CPIF is a local LINK-PHY interface.
- Sideband is the PHY control path across the chiplet boundary.
- CPIF Event may reuse a sideband opcode, but an Event transaction is not itself a cross-Die sideband packet.
- Clock, reset, retry and timeout ownership are separate for the two interfaces.
- Debug/firmware must identify where an error was first observed instead of reporting both as a generic link fault.

## Reset, CDC and Lifecycle

- Static profile data crosses through shadow registers plus commit handshake.
- PAIF/CPIF streaming data uses synchronous handshake or an explicit async FIFO if clocks differ.
- Event/low-power pulses use req/ack or toggle synchronization; independent bit synchronizers are prohibited for command buses.
- Reset assertion stops new acceptance; release waits for local synchronization and profile revalidation.
- Any Credit extension is reinitialized by epoch after reset/retrain.
- Link down blocks new data but preserves the minimum health/control path when the selected profile permits it.

## Implementation Rules

- Do not collapse Packet and Flit into one unnamed payload type in MAS.
- Do not use PHY lane terminology for protocol traffic classes.
- Do not treat PAIF/CPIF as simple AXI buses unless a local adapter explicitly maps semantics.
- Do not assume link-layer CRC/ECC makes upper-layer descriptor ownership correct; ownership still requires software/fence protocol.
- Do not carry debug/lifecycle bypasses through a generic data packet path.
- Do not call a 128-bit payload slice a complete 16B Flit without accounting for Header/Tail.
- Do not use the courseware `credit_ret/credit_init` names as standard ports without a profile declaration.
- Do not gate CPIF Event or sideband clocks needed to complete wake/recovery.

## Agent Checklist

When generating requirements or RTL wrappers, agents should ask:

1. Which layer owns this field?
2. Where is the first place an error is detectable?
3. Where is the error reported to the host?
4. Can the management/status path progress when the data path is retraining?
5. Does the MAS name both packet and Flit widths instead of using `payload_width` generically?

## Verification Hooks

- Packet parser rejects unsupported CN/profile without issuing local AXI.
- Flit error injection does not corrupt unrelated packet state.
- PAIF backpressure cannot deadlock with TC0 management status.
- CPIF/link-down status blocks new TC1/TC2 transactions.
- Layer-specific counters increment at the layer where the fault is observed.
- Boundary assertions prove the selected PAIF ready/backpressure polarity.
- 768-bit profile tests distinguish three Packet slots from six payload slices and verify Header/Tail handling.
- CPIF TX and RX Event request/ack/status both complete or time out deterministically.
- Reset/retrain rejects stale Credit/Event responses from an old epoch.
- Sideband faults and CPIF Event faults are independently attributable.

## Required Handoff Fields

```yaml
hipi_paif_cpif_profile:
  standard_part_revision:
  package_profile: 2D_or_2p5D
  packet_bits:
  paif_bits:
  packet_slots_per_cycle:
  flit_payload_bits_supported: []
  cpif_bits:
  framing_representation:
  byte_and_bit_order:
  ready_polarity:
  credit_extension_enabled:
  credit_unit_and_capacity:
  event_clock_hz:
  supported_event_opcodes: []
  timeout_cycles:
  reset_epoch_behavior:
```
