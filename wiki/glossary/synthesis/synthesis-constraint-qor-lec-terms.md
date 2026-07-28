---
title: Synthesis Constraint QoR and LEC Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/synthesis/flow/genus-asap7-synthesis-flow-contract.md"
  - "local:wiki/synthesis/constraints/synthesis-constraint-governance-and-sdc-contract.md"
  - "local:wiki/synthesis/area-timing-power-tradeoffs/qor-metrics-and-regression-triage-contract.md"
  - "local:wiki/synthesis/clock-gating/clock-gating-enable-test-and-lec-contract.md"
  - "local:wiki/synthesis/verification/lec-cdc-rdc-and-netlist-simulation-contract.md"
  - "local:wiki/tools/cadence/genus/genus-synthesis-tool-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, synthesis, lec, physical-design]
topic_tags:
  - "area/digital-ic-design"
  - "area/eda-tools"
  - "concept/synthesis"
  - "concept/qor"
  - "concept/glossary"
confidence: high
---

# Synthesis Constraint QoR and LEC Terms

This glossary normalizes synthesis-stage vocabulary for Genus/ASAP7 harness work. It is a retrieval layer; tool reports and local flow notes remain the evidence for actual results.

## Synthesis Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| logic synthesis | synthesis | Transformation from RTL to technology-mapped or generic gate-level netlist under constraints. | Genus-based stage after RTL lint/verification readiness. | Place-and-route. |
| elaboration | RTL elaboration | Resolving parameters, generate blocks and hierarchy before synthesis/analysis. | Fails if RTL/filelist/package order is incomplete. | Simulation stimulus execution. |
| constraint governance | SDC ownership | Policy controlling how clocks, IO delays and timing exceptions are authored and reviewed. | MAS-driven SDC should not be invented from tool defaults. | Post-hoc timing patching. |
| SDC | timing constraints | Constraint file describing clocks, IO timing, exceptions and timing intent. | Shared vocabulary with synthesis and STA notes. | RTL parameter list. |
| generated clock | derived clock | Clock defined as a function of another clock source. | Must be represented consistently in synthesis, STA and CDC/RDC reviews. | Clock enable. |
| false path | timing exception | Constraint telling STA/synthesis to ignore a path for timing. | Requires review evidence and should not mask real CDC/RDC paths. | Slow but real timing path. |
| multicycle path | MCP | Timing path allowed more than one cycle under defined launch/capture behavior. | Must include setup and hold intent. | Latency pipeline automatically inferred. |
| max delay | datapath constraint | Constraint limiting delay independent of a normal clock relationship. | Use sparingly for asynchronous/control paths with documented intent. | Generic QoR preference. |
| library set | Liberty set | Collection of timing/power libraries for a corner or scenario. | Must match ASAP7/Cadence asset notes. | RTL library package. |
| scenario | mode/corner view | Combination of mode, process, voltage, temperature and constraints. | Reduced synthesis scenarios must not be called full MCMM signoff. | Single typical smoke run. |
| PLE | physical layout estimation | Early physical estimation for timing/capacitance before full placement. | Genus PLE support depends on local assets and tool behavior. | Post-route SPEF. |
| wireload model | WLM | Older abstract estimate of interconnect load. | Generally weaker than physical-aware estimation for modern nodes. | Real routed parasitics. |
| Vt class | threshold-voltage class | Standard cell threshold option trading speed, leakage and power. | ASAP7 cell selection policy should define allowed classes. | Voltage domain. |
| sizing | gate sizing | Changing drive strength to meet timing/power targets. | QoR iteration term. | Architectural throughput change. |
| retiming | sequential optimization | Moving registers across logic while preserving sequential behavior under assumptions. | Must respect frozen IP, interface, CDC and LEC boundaries. | Adding protocol pipeline stage manually. |
| dont_touch | preserve directive | Constraint preventing optimization of specified hierarchy or objects. | Required around frozen RTL and sensitive wrappers when justified. | Waiver for bad RTL. |
| clock gating | ICG insertion | Reducing dynamic power by disabling clock toggles with safe enable/test behavior. | Must preserve test enable and LEC expectations. | Data-path enable mux. |
| QoR | quality of results | Area, timing, power and related implementation metrics. | Compare only with same tool version, constraints, libraries and design scope. | Functional correctness. |
| area report | cell/utilization report | Report summarizing mapped cell area or instance categories. | Evidence for synthesis triage, not final floorplan utilization alone. | Die area. |
| power report | dynamic/leakage estimate | Tool estimate based on libraries, switching activity and assumptions. | Requires activity source and corner context. | Silicon power measurement. |
| LEC | logical equivalence check | Formal comparison between RTL and transformed netlist. | Required after synthesis/retiming/clock-gating transformations. | Simulation regression. |
| netlist simulation | gate-level simulation | Simulation of synthesized or mapped netlist, optionally with timing annotation. | Useful for reset/X and integration smoke, not a replacement for STA/LEC. | RTL simulation. |
| ready for PD | synthesis handoff | Handoff state where netlist, constraints, reports and known limitations are complete enough for physical design. | Must follow local synthesis-to-PD contract. | "Synthesis finished" log line. |

## Project Guardrails

- Do not infer timing closure from synthesis success; closure requires named scenarios and reports.
- Do not insert or accept timing exceptions without local rationale and CDC/RDC impact review.
- Retiming and clock gating cannot cross frozen core boundaries without explicit approval and equivalence evidence.
- QoR comparisons must pin tool version, constraints, library set, RTL scope and report date.

## Read Next

| question | local note |
|---|---|
| What is the Genus flow contract? | `wiki/synthesis/flow/genus-asap7-synthesis-flow-contract.md` |
| How are constraints governed? | `wiki/synthesis/constraints/synthesis-constraint-governance-and-sdc-contract.md` |
| How should QoR be compared? | `wiki/synthesis/area-timing-power-tradeoffs/qor-metrics-and-regression-triage-contract.md` |
| How is clock gating reviewed? | `wiki/synthesis/clock-gating/clock-gating-enable-test-and-lec-contract.md` |
| What checks are needed after synthesis? | `wiki/synthesis/verification/lec-cdc-rdc-and-netlist-simulation-contract.md` |
