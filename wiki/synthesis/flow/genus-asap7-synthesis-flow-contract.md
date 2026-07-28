---
title: Genus ASAP7 Synthesis Flow Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness Genus synthesis flow for gpgpu_chiplets
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/references/genus_tcl_template.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_assets.md"
  - "local:/home/s8/Babel/wiki/pdk/asap7/flow/asap7-cadence-harness-flow-binding-contract.md"
  - "https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [synthesis, timing, physical-design]
topic_tags: [area/eda-tools, area/digital-ic-design, concept/synthesis, pdk/asap7]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Genus ASAP7 Synthesis Flow Contract

## Decision

`gpgpu_chiplets` synthesis shall use the local `bb-invoke-genus` contract: Cadence Genus 25.12, ASAP7 NLDM Liberty, multi-VT read, PLE enabled, MAS-derived SDC, and canonical output path `designs/<name>/synth/netlist.v`.

## Local Flow

```text
rtl/file_list.f
  + designs/<name>/constraints/<name>.sdc
  + ASAP7 Liberty/LEF assets
  -> bb-invoke-genus
  -> designs/<name>/synth/netlist.v
  -> timing/area/power reports
  -> synth_report fragment
```

## Required Genus Setup

| item | required policy | rationale |
|---|---|---|
| Genus version | 25.12 family on `Chiplet_Server`. | Avoids legacy API assumptions. |
| Liberty | read SLVT, LVT and RVT variants for the chosen TT synthesis corner. | Lets the tool trade timing and leakage. |
| PLE | enabled for ASAP7 synthesis. | Keeps synthesis less detached from physical implementation. |
| SDC | generated from MAS by `bb-create-sdc`. | Prevents RTL-inferred clocks and manual constraint drift. |
| Top module | exactly from MAS/RTL artifact. | Prevents synthesizing testbench or stale top. |
| Output | `synth/netlist.v` plus reports and JSON. | Single PD consumer path. |

## Allowed Synthesis Scope

| module class | synthesis treatment |
|---|---|
| Wrapper/adapter/shell RTL | May be optimized by Genus. |
| GPGPU frozen RTL tree | May be elaborated/mapped as an implementation dependency, but no source-level microarchitecture changes are allowed. |
| DRAM AXI VIP | Phase A model boundary; do not reinterpret as product DRAM controller. |
| Assertions/testbench | Excluded from synthesis file list. |
| blackboxes/macros | Must have explicit blackbox/library policy and LEC handling. |

## Minimal TCL Shape

The canonical local template is:

```tcl
read_lib ...
read_lef ...
read_tech_lef ...
read_hdl -sv ...
elaborate <top>
set_attr -module <top> enable_ple true
read_sdc constraints/<name>.sdc
syn_gen
syn_map
syn_opt
write_verilog -hierarchical synth/netlist.v
write_sdf synth/<top>.sdf
report_timing
report_area
report_power
```

## Failure Classification

| symptom | classification | action |
|---|---|---|
| `LICENSE_CHECKOUT_FAILED` | environment/license | escalate; do not edit RTL. |
| `VERSION_MISMATCH` | environment/tool binding | update harness reference or environment. |
| unresolved RTL/module | RTL/filelist issue | return `rtl-needs-fix` with log lines. |
| invalid SDC | MAS/constraint issue | fix MAS-derived SDC; do not add ad hoc RTL clocks. |
| WNS < 0 at TT | synthesis QoR issue | controlled iteration: effort, hierarchy, local pipeline review. |
| missing netlist | hard fail | no handoff. |

## GPGPU-Chiplet Guardrails

- Do not solve wrapper timing by changing raw `GPU` port semantics.
- Do not resize or reparameterize `DRAM_AXI_VIP` internals.
- Do not replace HIPI-only external policy with a timing workaround.
- Do not hide ASAP7 physical-license failures as synthesis success.

## Evidence Required

Before a synthesis run is accepted, the run directory shall contain:

- rendered Genus TCL;
- Genus log with version/license/tool exit;
- `netlist.v`;
- timing, area and power reports;
- parsed JSON fragment;
- input SHA records for RTL, MAS and SDC.

