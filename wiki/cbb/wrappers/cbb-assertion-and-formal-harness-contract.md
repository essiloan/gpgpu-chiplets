---
title: CBB Assertion and Formal Harness Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md"
  - "local:wiki/verification/testbench-patterns/architecture-to-verification-traceability.md"
  - "url:https://www.accellera.org/downloads/standards/sva"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "url:https://verilator.org/guide/latest/example_cc.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification, formal]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "area/verification"
  - "concept/assertions"
  - "concept/formal"
confidence: high
name: cbb-assertion-formal-harness
version: 0.1.0
---

# CBB Assertion and Formal Harness Contract

## Overview

Every reusable CBB should ship with a small verification contract: interface assertions, reset assertions, safety properties, optional bounded liveness properties, and a reference scoreboard when ordering matters. This note defines the minimum verification collateral expected for `wiki/cbb/**`.

The goal is not to require full formal signoff for every small module. The goal is to prevent CBB reuse from depending only on visual code inspection.

## Assertion Classes

| class | examples | required for |
|---|---|---|
| protocol safety | valid-ready stability, no overflow, no underflow, one-hot grant | all CBBs with handshakes or arbitration |
| reset safety | no X after reset, empty after reset, synchronizer release order | all sequential CBBs |
| structural intent | one-hot, Gray one-bit transition, no duplicate ID | arbiters, async FIFO, scoreboards |
| bounded liveness | request eventually granted under assumptions | arbiters and handshakes |
| error policy | illegal access raises sticky error or defined response | memories, decouplers, scoreboards |

## Harness Deliverables

| deliverable | description |
|---|---|
| `*_sva.sv` | Bindable assertion module or inline assertion block. |
| `*_tb.sv` or `tb_<top>.cpp` | Directed sanity tests for reset and boundary cases. |
| formal assumptions | Clock/reset, legal producer/consumer behavior, fairness assumptions. |
| coverage list | Functional points that must be hit before accepting generated RTL. |
| waiver notes | Any CDC/RDC/lint warning that is expected and justified. |

## Property Style

- Assertions should be parameterized by width, depth, and mode where practical.
- Assumptions must be visibly separated from guarantees.
- A property must not assume away the failure it is supposed to catch.
- Backpressure stability properties are required for every valid-ready CBB.
- FIFO/scoreboard ordering should be checked with a small reference model or bounded formal queue.
- CDC structural intent should be checked by CDC tools; simulation assertions are not a replacement for metastability analysis.

## Example Valid-Ready Property Set

```systemverilog
assert property (@(posedge clk_i) disable iff (!rst_ni)
  valid_o && !ready_i |=> valid_o && $stable(data_o));

assert property (@(posedge clk_i) disable iff (!rst_ni)
  accepted_count_q >= completed_count_q);
```

## CBB Verification Matrix

| CBB family | minimum checks |
|---|---|
| synchronizer | structural chain, reset, no X, legal use-case review |
| async FIFO | overflow, underflow, ordering, Gray transition, reset, CDC report |
| sync FIFO | overflow, underflow, ordering, backpressure stability |
| skid/register slice | stability, no loss/duplication, latency mode |
| arbiter | one-hot, grant legality, priority/fairness, lock mode |
| memory wrapper | byte-enable, read latency, read-under-write, reset content policy |
| ECC/parity | syndrome classification, counter/fault path, poison/correction |
| AXI-Lite decoupler | per-channel handshake, AW/W ordering, response legality |

## GPGPU Chiplet Guidance

When MAS emits a CBB instance, it should also emit assertion bind metadata. For Phase A, prioritize safety properties around wrappers/adapters rather than attempting to formally prove the frozen GPGPU core.

## Open Gaps

- A project-local SVA naming convention and bind-file generator should be added once RTL generation starts.
- CDC/RDC waiver templates should be created under verification references.

## Reuse Tag

Set `mas.modules[i].reuse = "cbb-assertion-formal-harness"` for verification-only helper modules.
