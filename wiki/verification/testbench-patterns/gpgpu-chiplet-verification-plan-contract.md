---
title: GPGPU Chiplet Verification Plan Contract
type: verification-pattern
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets verification plan
source_links:
  - "local:designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md"
  - "local:wiki/verification/coverage/requirement-functional-code-coverage-closure.md"
  - "url:https://opentitan.org/book/doc/contributing/dv/index.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, verification]
topic_tags: [area/verification, area/chiplet, concept/gpgpu, concept/verification-plan]
confidence: high
---

# GPGPU Chiplet Verification Plan Contract

## Scope

The verification plan for `designs/gpgpu_chiplets` verifies wrappers, adapters, shells, address maps, reset/fault behavior and harness integration around frozen GPGPU and DRAM cores. It does not attempt to re-verify or modify the frozen core microarchitecture.

## Plan Sections

| section | required content |
|---|---|
| Functional Coverage Groups | command, AXI adapter, DRAM window, security/fault, reset, management progress. |
| Code Coverage Targets | line 100, branch >= 95, toggle >= 90, plus review of P0 holes. |
| Functional Test Points | FTP IDs mapped to PRD/architecture/MAS requirements. |
| Corner Cases | reset during outstanding, decode miss, backpressure, bank boundary, lifecycle lock. |
| Random Constraints | only after directed P0 tests are stable. |
| Test Case List | each test names engine, TB file, checker, scoreboard and evidence path. |

## Mandatory FTP Families

| family | examples |
|---|---|
| boot/reset | reset defaults, status readable, no outstanding after reset. |
| host ingress | HIPI-side model writes CSR and memory windows through approved path. |
| command launch | descriptor pack, doorbell, busy/error/completion behavior. |
| memory path | raw GPU request to AXI, strobe, ID, response, data readback. |
| DRAM wrapper | bank boundary, decode error, two-bank wrapper if enabled. |
| security/RAS | denied debug, reserved aperture, sticky first-fault and clear. |
| stress | independent AW/W/AR/R/B stalls, management progress during memory saturation. |

## Frozen-Core Rule

Tests may observe frozen GPGPU/DRAM ports and drive wrapper-level legal transactions. Tests must not:

- edit frozen RTL;
- override core parameters;
- rely on internal hierarchy unless a bind/checker is explicitly marked non-signoff debug;
- inject faults by changing core internals.

## Review Gate

Before TB generation, the plan must answer:

- Which engine is selected?
- Which requirements map to C++ functional counters or SV covergroups?
- Which scoreboards are needed?
- Which assertions are bindable?
- Which results are required before `ready-for-synth`?

