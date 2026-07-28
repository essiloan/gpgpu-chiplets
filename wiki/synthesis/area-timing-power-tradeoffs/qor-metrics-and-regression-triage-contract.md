---
title: QoR Metrics and Regression Triage Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness synthesis QoR metrics and triage
source_links:
  - "local:/home/s8/Babel/.claude/schemas/synth_report.schema.json"
  - "local:/home/s8/Babel/.claude/agents/bba-guru-synthesis.md"
  - "https://openroad.readthedocs.io/en/latest/main/src/rsz/README.html"
  - "https://www.synopsys.com/implementation-and-signoff/rtl-synthesis-test/dc-ultra.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [synthesis, timing, power]
topic_tags: [area/eda-tools, concept/qor, concept/ppa, concept/synthesis]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# QoR Metrics and Regression Triage Contract

## Decision

Synthesis QoR shall be tracked with stable metrics and comparable baselines. A single improved number is not success if timing, LEC, CDC/RDC, constraints or activity assumptions changed.

## Required Metrics

| metric | meaning | gate use |
|---|---|---|
| `wns_ns` | worst negative slack. | must be >= 0 for claimed closed scenarios. |
| `tns_ns` | total negative slack. | triage severity. |
| `area_um2` | cell area. | compare against baseline and budget. |
| `cell_count` | mapped cells. | must be > 0 on success. |
| `corners[]` | scenario timing records. | cannot be empty. |
| `cdc_clean` | CDC/RDC status. | required true for handoff. |
| `lec_match` | RTL/netlist equivalence. | required true for handoff. |
| warnings | tool warnings and parser limitations. | review before handoff. |

## Baseline Rules

| comparison | required constant inputs |
|---|---|
| timing regression | same SDC, library corner, top and tool version. |
| area regression | same elaborated hierarchy and feature set. |
| power regression | same activity, library, clock gating and mode. |
| cell-count regression | same library family and blackbox policy. |

## Triage Matrix

| observation | likely cause | action |
|---|---|---|
| WNS worsens, area stable | constraint/path issue or critical logic depth. | inspect top paths, consider local pipeline. |
| area grows, WNS improves | sizing/Vt tradeoff. | check budget and leakage. |
| power grows, toggle same | cell selection or clock gating loss. | inspect VT/capacitance/gating. |
| cell count drops sharply | blackbox/elaboration/filelist issue. | block handoff until explained. |
| timing passes but LEC fails | illegal transform or mismatched setup. | debug LEC before QoR claims. |
| CDC fails after synthesis change | moved/optimized synchronizer. | restore structure or update CDC handling. |

## GPGPU-Chiplet Baselines

The first credible baseline should be a full wrapper-level synthesis with:

- frozen GPGPU filelist;
- DRAM VIP/model treatment explicitly stated;
- HIPI/AXI/CSR wrapper logic included;
- MAS-derived SDC;
- Genus TT report;
- CDC/RDC and LEC status.

Until that exists, smoke QoR from tiny examples is tool-readiness evidence only.

