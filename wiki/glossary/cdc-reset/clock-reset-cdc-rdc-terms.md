---
title: Clock Reset CDC and RDC Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/interfaces/clock-reset-domain/clock-reset-cdc-wrapper-rules.md"
  - "local:wiki/cbb/clock-reset/reset-synchronizer-release-contract.md"
  - "local:wiki/cbb/sync/2ff-sync.md"
  - "local:wiki/cbb/fifo-buffer/async-fifo-gray-pointer-cdc-contract.md"
  - "url:https://www.sunburst-design.com/papers/CummingsSNUG2002SJ_FIFO1.pdf"
  - "url:https://docs.amd.com/r/en-US/ug912-vivado-properties/ASYNC_REG"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification, signoff]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "area/verification"
  - "concept/cdc"
  - "concept/reset"
  - "concept/glossary"
confidence: high
---

# Clock Reset CDC and RDC Terms

This glossary supports clock/reset-domain reviews and CDC/RDC harness checks. Local CBB notes are the implementation authority.

## Clock and Reset Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| clock domain | domain | Set of sequential elements clocked by the same clock or by a clock treated as synchronous. | Boundary for CDC analysis and reset synchronization. | Power domain. |
| reset domain | reset island | Set of elements controlled by a common reset behavior. | Boundary for RDC review and reset sequencing. | Clock domain. A reset can cross or cover multiple clocks. |
| CDC | clock-domain crossing | Signal or data transfer between asynchronous or unrelated clock domains. | Must use approved synchronizer/handshake/FIFO CBBs. | Timing path within one synchronous domain. |
| RDC | reset-domain crossing | Interaction where reset assertion/release relationship can corrupt logic across reset domains. | Review reset release, outstanding transactions and isolation behavior. | Ordinary CDC. RDC can occur even within one clock. |
| metastability | metastable state | Unresolved state of a sampled signal near a clock edge. | Drives synchronizer and CDC design rules. | X-propagation only. Simulation X is not the same as physical metastability. |
| 2FF synchronizer | two-flop sync | Two or more serial flops used to reduce metastability risk for single-bit level signals. | Default CBB for slow single-bit status/control crossings. | Pulse synchronizer or multi-bit bus crossing. |
| pulse synchronizer | toggle sync | CDC circuit that preserves an event pulse across domains, often through a toggle. | Use for sparse events when event rate is bounded. | Level synchronizer. |
| req-ack handshake | request/acknowledge CDC | Multi-cycle handshake transferring control or data between domains. | Use when sender must know receiver acceptance. | Valid-ready within one clock. |
| async FIFO | dual-clock FIFO | FIFO with independent write/read clocks and synchronized pointers. | Default CBB for ordered data flow across clock domains. | Sync FIFO or skid buffer. |
| Gray code pointer | reflected code pointer | Pointer coding where adjacent values differ by one bit. | Used by async FIFO CBB for pointer CDC. | Binary pointer crossing. |
| reset synchronizer | async assert sync release | Circuit that allows reset assertion but releases reset on destination clock edges. | Required at destination reset boundary. | Reset controller. |
| reset controller | reset sequencer | Logic deciding reset cause, ordering and release policy. | Separates policy from reset synchronizer primitive. | 2FF synchronizer. |
| clock gate | ICG | Cell or idiom suppressing clock toggles under a safe enable. | Use approved clock-gate CBB and DFT/test enable policy. | Data enable mux. |
| generated clock | divided/derived clock | Clock derived from another clock by logic or clocking resource. | Must be represented in timing and CDC constraints. | Clock enable. |
| asynchronous reset | async reset | Reset that can assert independently of destination clock. | Must have controlled release behavior. | Synchronous reset. |
| reset during outstanding | reset with in-flight work | Reset event while protocol transactions or FIFO entries are active. | Requires drain, forced reset policy or fault recording. | Power-on reset only. |

## Project Guardrails

- Do not cross multi-bit data with independent 2FF synchronizers unless the protocol tolerates incoherent samples.
- Do not release reset into a stopped clock and assume local logic has initialized.
- Do not use clock gating to implement protocol backpressure.
- Treat CDC/RDC waivers as review artifacts, not proof that the design is correct.

## Read Next

| topic | local note |
|---|---|
| wrapper clock/reset rules | `wiki/interfaces/clock-reset-domain/clock-reset-cdc-wrapper-rules.md` |
| reset synchronizer | `wiki/cbb/clock-reset/reset-synchronizer-release-contract.md` |
| 2FF synchronizer | `wiki/cbb/sync/2ff-sync.md` |
| async FIFO | `wiki/cbb/fifo-buffer/async-fifo-gray-pointer-cdc-contract.md` |
| reset sequencing | `wiki/cbb/clock-reset/reset-domain-controller-sequencing-contract.md` |
