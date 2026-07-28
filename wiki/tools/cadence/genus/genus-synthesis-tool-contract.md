---
title: Genus Synthesis Tool Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence Genus synthesis tool use
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/references/genus_tcl_template.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/Gotcha/genus_pitfalls.md"
  - "local:/home/s8/Babel/wiki/synthesis/flow/genus-asap7-synthesis-flow-contract.md"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/synthesis/genus-synthesis-solution.html"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [tools, cadence, synthesis]
topic_tags: [area/eda-tools, concept/genus, concept/synthesis, pdk/asap7]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Genus Synthesis Tool Contract

## Role

Genus is the harness RTL synthesis engine. In this project it maps SystemVerilog RTL to ASAP7 gate-level netlist evidence through `bb-invoke-genus`.

Cadence official sources establish Genus as a synthesis product. The local skill defines how this server invokes it.

## Local Execution Contract

| item | local policy |
|---|---|
| Version | Genus 25.12 family on `Chiplet_Server`. |
| Invocation | `genus -files <rendered_tcl>` after sourcing `.claude/scripts/cadence_env.sh`. |
| Inputs | `file_list.f`, MAS-derived SDC, top module, ASAP7 Liberty/LEF collateral. |
| Physical awareness | PLE enabled by local contract. |
| VT policy | SLVT/LVT/RVT libraries are read where available. |
| Outputs | `synth/netlist.v`, SDF, timing, area, power reports and parsed JSON. |

## Required Evidence

- rendered Genus Tcl;
- Genus version evidence in log;
- license behavior without sensitive endpoint disclosure;
- non-empty `netlist.v`;
- SDF if gate simulation is expected;
- timing/area/power report paths;
- parsed cell count, area, WNS/TNS and warnings.

## Blocking Conditions

| symptom | classification | action |
|---|---|---|
| `VERSION_MISMATCH` | environment drift | update tool inventory or environment, not RTL. |
| license failure | site/license | escalate. |
| unresolved module | RTL/filelist | return to RTL/filelist owner. |
| invalid SDC | constraint | regenerate MAS-derived SDC. |
| negative WNS | QoR | bounded synthesis iteration, then architecture review. |
| missing netlist | hard fail | no PD handoff. |

## GPGPU-Chiplet Guardrails

- Do not fix synthesis QoR by changing frozen GPGPU internals.
- Do not reparameterize DRAM AXI VIP.
- Do not add non-HIPI external interfaces for timing convenience.
- Do not treat Genus TT slack as final routed timing closure.

## Review Checklist

- Does `top_module` match MAS and downstream Innovus?
- Are assertion/testbench files excluded from synthesis file list?
- Is SDC generated from MAS, not inferred ad hoc from RTL?
- Are Genus warnings triaged before handoff?

