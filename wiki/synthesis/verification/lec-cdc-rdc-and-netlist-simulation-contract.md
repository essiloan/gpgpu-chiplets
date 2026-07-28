---
title: LEC CDC RDC and Netlist Simulation Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness post-synthesis verification contract
source_links:
  - "local:/home/s8/Babel/.claude/agents/bba-guru-synthesis.md"
  - "local:/home/s8/Babel/wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md"
  - "https://www.cadence.com/en_US/home/resources/datasheets/conformal-equivalence-checker-ds.html"
  - "https://www.synopsys.com/implementation-and-signoff/signoff/formality-equivalence-checking.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, synthesis, signoff]
topic_tags:
  - "area/verification"
  - "area/eda-tools"
  - "concept/lec"
  - "concept/cdc"
  - "concept/gate-level-simulation"
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# LEC CDC RDC and Netlist Simulation Contract

## Decision

Post-synthesis verification is mandatory. A mapped netlist is not handoff-ready until equivalence, CDC/RDC and at least the agreed netlist-level smoke strategy are addressed.

## Required Checks

| check | purpose | handoff rule |
|---|---|---|
| LEC RTL vs post-synth netlist | proves legal synthesis transformation. | required true. |
| CDC/RDC | checks clock/reset crossing correctness. | required zero unwaived violations. |
| SDC lint | verifies constraints can be consumed. | required true. |
| netlist compile smoke | catches missing cells/includes/blackboxes. | required when GLS path is enabled. |
| SDF annotate smoke | catches delay file and hierarchy mismatch. | recommended; best effort until stable. |

## LEC Setup Requirements

- Same RTL file list used for synthesis as golden.
- Same top module as MAS and Genus elaboration.
- Revised netlist is `synth/netlist.v`.
- Library cells are mapped or blackboxed with explicit policy.
- Clock-gating/retiming setup matches synthesis transforms.
- Constant/tieoff assumptions are listed.

## CDC/RDC Requirements

- Run after SDC generation and before synthesis handoff.
- Treat reset release as RDC, not only CDC.
- Preserve synchronizer structures through synthesis.
- Do not waive violations only to move the pipeline forward.

## Netlist Simulation Scope

| level | target |
|---|---|
| compile-only | all cells and modules resolve. |
| reset smoke | reset releases without X explosion at top status outputs. |
| CSR smoke | basic register access path works if modeled. |
| AXI adapter smoke | basic read/write or backpressure sequence. |
| full workload | later milestone, not required for first synthesis handoff. |

## Failure Routing

| failure | likely owner |
|---|---|
| LEC mismatch in optimized wrapper | synthesis/RTL joint debug. |
| LEC mismatch in frozen core | likely setup or illegal boundary change; escalate. |
| CDC violation in adapter | RTL architecture boundary. |
| netlist compile missing cell | library/filelist/tool setup. |
| SDF annotate mismatch | hierarchy or write_sdf setup. |

## GPGPU-Chiplet Constraint

LEC and CDC/RDC shall reinforce the frozen-IP rule: if an optimization changes externally visible GPGPU, DRAM VIP, HIPI, AXI, CSR or lifecycle behavior, the correct result is a failure, not a waiver.

