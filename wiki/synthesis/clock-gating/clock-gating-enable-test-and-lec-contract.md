---
title: Clock Gating Enable Test and LEC Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness synthesis clock gating policy
source_links:
  - "local:/home/s8/Babel/wiki/design-patterns/chiplet/power-management-clock-reset-architecture.md"
  - "local:/home/s8/Babel/wiki/synthesis/verification/lec-cdc-rdc-and-netlist-simulation-contract.md"
  - "https://openroad.readthedocs.io/en/latest/main/src/cgt/README.html"
  - "https://www.cadence.com/en_US/home/resources/datasheets/joules-rtl-power-solution-ds.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, synthesis, verification, power]
topic_tags: [area/rtl, area/eda-tools, concept/clock-gating, concept/power]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Clock Gating Enable Test and LEC Contract

## Decision

Clock gating is allowed only when enable semantics, test bypass, CDC/RDC impact and LEC treatment are explicit. Power reduction is not enough justification to insert uncontrolled gating into frozen IP boundaries.

## Clock-Gating Classes

| class | allowed in Phase A | notes |
|---|---|---|
| local wrapper enable gating | yes, if enable is stable and test bypass exists. | Preferred for idle CSR/adapter blocks. |
| GPGPU core internal gating changes | no. | Frozen core boundary. |
| automatic synthesis gating | conditional. | Requires review of inserted gates and LEC setup. |
| HIPI/link gating | only at modeled wrapper boundary. | Must not break link lifecycle. |
| scan/test gating override | required when DFT mode exists. | Avoids untestable gated clocks. |

## Enable Requirements

Each gated clock domain needs:

- enable source and reset value;
- enable stability relative to source clock;
- test/scan bypass or force-on mechanism;
- debug visibility for gate state;
- assertion that clocks are not gated while outstanding transactions require progress;
- LEC setup for integrated clock-gating cells or equivalent transforms.

## SDC and CDC Impact

| impact | required treatment |
|---|---|
| generated/gated clock object | define only if the tool requires explicit clock object. |
| enable crossing domains | CDC/RDC review. |
| clock-gate test enable | mode-scoped timing constraints. |
| latch-based ICG | library cell semantics and LEC support. |

## Verification Requirements

| requirement | method |
|---|---|
| gate never disables active transaction progress | assertions and directed idle/active tests. |
| wake latency is bounded | scoreboard or trace check. |
| reset releases with clock available | RDC/reset tests. |
| test mode can force clocks | DFT inspection or simulation. |
| netlist equivalent | Conformal LEC with clock-gating setup. |

## GPGPU-Chiplet Guidance

Start with coarse wrapper-level idle gating around CSR/debug, command queue and non-critical management logic. Do not gate the raw GPGPU pipeline clock through synthesis-only inference until there is dedicated power-intent, test and equivalence evidence.

