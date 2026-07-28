---
title: Verification Enterprise Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness verification architecture source map
source_links:
  - "url:https://standards.ieee.org/ieee/1800/7743/"
  - "url:https://standards.ieee.org/ieee/1800.2/7101/"
  - "url:https://www.accellera.org/downloads/standards/uvm"
  - "url:https://www.accellera.org/downloads/standards/ucis"
  - "url:https://www.accellera.org/downloads/standards/clock-domain-crossing"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html"
  - "url:https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification.html"
  - "url:https://verilator.org/guide/latest/"
  - "url:https://verilator.org/guide/latest/example_cc.html"
  - "url:https://opentitan.org/book/doc/contributing/dv/index.html"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "local:doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
  - "local:designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [verification, formal, cdc, rtl]
topic_tags: [area/verification, area/digital-ic-design, concept/source-quality, concept/provenance]
confidence: high
---

# Verification Enterprise Source Map 2026-07-09

## Purpose

This source map records the authority stack for `wiki/verification/**`. It is not a bibliography dump. Each source family is mapped to a concrete harness decision so future agents know which source can support which claim.

## Authority Stack

| rank | source family | use in this wiki | limits |
|---|---|---|---|
| P0 | Local `gpgpu_chiplets` idea, MAS seeds, RTL facts and harness skill contracts | Project constraints, frozen GPGPU/DRAM boundaries, current Chiplet_Server executable behavior. | Overrides generic methodology when there is a conflict. |
| P0 | Local IMC-free coverage investigation | Establishes that current runnable fallback is Verilator 5.050 plus C++ TB, not Xcelium TCL text coverage. | Evidence is local to 2026-07-09 server state. |
| P1 | IEEE 1800 SystemVerilog | SystemVerilog language, SVA, covergroups and synthesizable RTL context. | Do not copy standard text. Use as terminology and compliance anchor. |
| P1 | IEEE 1800.2 / Accellera UVM | UVM vocabulary and reuse model when full SV verification is justified. | UVM is a reference and future escalation path, not the default Phase A requirement. |
| P1 | Accellera UCIS | Coverage database interoperability concept and reason IMC/coverage parsing must be evidence-based. | Does not prove Cadence cov_work can be parsed without IMC. |
| P1 | Accellera CDC/RDC | CDC/RDC static methodology vocabulary and tool-contract framing. | Waivers still require project-local structural review. |
| P1 | Cadence Xcelium/JasperGold pages | Commercial simulation, coverage, formal and static verification product role. | Product pages do not replace local command probes and run logs. |
| P1 | Verilator official docs | C++ harness, generated model execution and Verilator coverage flow. | Verilator is limited to supported synthesizable/SystemVerilog subsets. |
| P2 | OpenTitan DV methodology | Practical patterns for plan, scoreboards, monitors, coverage and regression discipline. | Adapt patterns only; do not import OpenTitan-specific CIP assumptions. |
| P2 | Arm AMBA AXI official docs | AXI protocol terminology and response/ID/order risk framing. | Exact conformance requires the licensed/current spec and local RTL checks. |

## Project Decisions Driven by Sources

| decision | evidence anchor |
|---|---|
| Requirement-driven verification is mandatory. | Local architecture entry plus NASA/OpenTitan style traceability patterns. |
| Directed tests, assertions and scoreboards precede broad random testing. | Existing `wiki/verification/testbench-patterns/**` and OpenTitan DV discipline. |
| cocotb is not used for new harness work. | User policy and current Verilator+C++ skill availability. |
| Verilator+C++ is the IMC-free executable coverage path. | Local `imc_free_coverage_situation_2026-07-09.md` and Verilator official docs. |
| Xcelium+IMC remains the full-SV coverage path once IMC is available. | Cadence Xcelium product role plus local `bb-collect-coverage` contract. |
| JasperGold CDC/formal evidence is separate from simulation evidence. | Cadence formal/static product role plus local `bb-check-cdc` and `bb-invoke-jaspergold` contracts. |

## Retrieval Gaps

- Exact proprietary Cadence manuals were not redistributed into the wiki. Local command probes and harness skill contracts remain the executable truth.
- Public Arm AXI material supports terminology and risk categories; detailed clause-level AXI compliance should be checked against the official spec in the engineering environment.
- Verilator coverage can provide true code coverage, but functional coverage is still a TB-side accounting contract, not a replacement for covergroup semantics.

