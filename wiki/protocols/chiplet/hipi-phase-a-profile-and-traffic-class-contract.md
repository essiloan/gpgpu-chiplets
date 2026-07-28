---
title: "HIPI Phase A Profile and Traffic Class Contract"
type: protocol-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets HIPI endpoint profile
source_links:
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-controller-packet-flit-credit-implementation-contract.md"
  - "local:wiki/protocols/chiplet/hipi-top-integration-clock-reset-power-dft-contract.md"
  - "local:wiki/interfaces/chiplet-boundary/hipi-endpoint-to-internal-fabric-interface-contract.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf#pages=5-23,47-65"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2646756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2656756E06397BE0A0A5991"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "concept/hipi"
  - "concept/die-to-die-interconnect"
  - "concept/traffic-class"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-14
aliases: [HIPI Phase A profile, HIPI traffic class contract]
---

# HIPI Phase A Profile and Traffic Class Contract

## Decision

HIPI is the only external host/chiplet interface for Phase A. The harness shall define one fixed HIPI profile instead of offering UCIe/CXL/PCIe fallback, dynamic profile selection or multiple D2D protocol modes.

## Profile Objects to Freeze

| object | Phase A requirement |
|---|---|
| package profile | Select and document whether the modeled endpoint follows a 2D or 2.5D HIPI physical-layer profile; do not leave it implicit in MAS. |
| protocol adaptation | Host CSR, command and memory load/readback operations translate into local AXI4/AXI4-Lite profiles. |
| data width adaptation | HIPI AXI packet granularity may differ from 1024-bit internal AXI; split/coalesce explicitly. |
| traffic classes | Management, command, model load/readback, debug and error/status are named classes. |
| error visibility | Unsupported operation, profile mismatch, decode miss and link error become host-visible status plus local fault log. |
| lifecycle gating | Debug/test/security-sensitive traffic is blocked unless lifecycle policy permits it. |

## PDF-Derived Profile Decisions Still Open

The courseware provides useful candidates, but none of the following becomes a Phase A fact until MAS and architecture authority freeze it:

| candidate | PDF location | current status |
|---|---:|---|
| PAIF/CPIF 768-bit internal plane | p.53 | `TBD`; distinguish 3 Packet slots from 6 payload slices and framed Flit storage |
| Packet Credit and Flit Credit extensions | p.27-p.31, p.55-p.58 | optional implementation profile; reset epoch and capacity required |
| UDI direct Packet ingress | p.57 | optional; must not bypass requester/security/ordering policy |
| Protocol/Remote Loopback | p.62 | optional DFT/debug profile with lifecycle gating |
| PAM3 or PAM4 | p.72-p.79, p.100 | explicitly not adopted; Phase A remains NRZ |
| 10 ms/50 ms initialization/training | p.79, p.82 | example only; real cycle/time budgets remain TBD |
| Debug FIFO/depth/outstanding values | p.92-p.94 | example only; separate debug MAS required |

The selected profile shall advertise only implemented and verified capabilities. Reserved or not-adopted modes read as unsupported and cannot be enabled by software.

## Traffic Classes

| class | purpose | local target | priority rule |
|---|---|---|---|
| TC0 management | link status, lifecycle, fatal fault, basic health. | CSR/status registers. | Must make progress under data-plane saturation. |
| TC1 command | descriptors, doorbells, completion polling, fault queue. | CSR plus DRAM descriptor aperture. | Higher priority than bulk load/readback. |
| TC2 bulk host memory | model load, input/output buffers, readback. | DRAM aperture through AXI4. | Throughput-oriented, bounded by aperture and QoS policy. |
| TC3 debug/DFx | trace, test access, controlled debug operations. | Debug/DFx CSR or trace buffer. | Gated and auditable; never production-open by default. |
| TC_ERR | unsupported/reserved/poison. | error responder and fault log. | Deterministic response, no fabric hang. |

## Width and Packet Adaptation

The local HIPI note records that the protocol layer can carry AXI-family packetized traffic and that AXI Packet granularity is smaller than the internal 1024-bit DRAM path. Therefore the endpoint needs a real adapter:

```text
HIPI packet/flit stream
  -> HIPI protocol adapter
  -> TC decode and requester/security stamping
  -> width split/coalesce and ordering buffer
  -> AXI4 / AXI4-Lite local issue
```

Do not directly wire HIPI payload fields to the 1024-bit DRAM VIP bus. The adapter must preserve byte enables, last-beat semantics, response ordering and error attribution.

## MAS Fields

```yaml
hipi_phase_a_profile:
  external_protocol: HIPI
  non_adopted_protocols: [UCIe, CXL, PCIe, CHI_C2C, BoW, AIB]
  package_profile: TBD_2D_OR_2P5D
  traffic_classes: [TC0_management, TC1_command, TC2_bulk, TC3_debug, TC_ERR]
  local_targets:
    csr: axi4_lite
    dram_load_readback: axi4
    debug: axi4_lite_or_trace_stream
  width_adaptation_required: true
  requester_id: host_hipi_m
  encoding: NRZ
  paif_bits: TBD
  cpif_bits: TBD
  credit_extension: TBD_DISABLED_UNTIL_PROFILED
  udi_ingress: TBD_DISABLED_UNTIL_PROFILED
  loopback_modes: TBD
  profile_version: TBD
```

## Verification Hooks

- Supported TC0/TC1/TC2 operation reaches the correct local target.
- Unsupported or reserved class produces TC_ERR and no unintended local transaction.
- Bulk traffic saturation does not starve TC0 health/status.
- Width coalescing preserves WSTRB and response order.
- Lifecycle lock blocks TC3 debug traffic.
- Unsupported PAM3/PAM4/UDI/Credit/Loopback capability requests fail closed and remain host-visible.
- Profile width tests distinguish Packet slots, Flit payload slices and complete framed Flits.
- Reset/retrain invalidates old profile/Credit epochs before new traffic acceptance.
