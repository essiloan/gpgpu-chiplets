---
title: Cadence Toolchain Stage Map and Ownership
type: design-note
status: reviewed
scope: Babel/cadence_harness Cadence tool stage ownership
source_links:
  - "local:/home/s8/Babel/.claude/references/cadence_flow_overview.md"
  - "local:/home/s8/Babel/doc/cadence_harness/cadence-harness-guide.md"
  - "local:/home/s8/Babel/.claude/references/cadence_tool_versions.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [tools, cadence, flow]
topic_tags: [area/eda-tools, concept/flow, concept/cadence]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Cadence Toolchain Stage Map and Ownership

## Decision

`cadence_harness` uses Cadence tools as leaf engines under Babel-style agents and `bb-*` skills. The tool wiki shall describe each tool by its harness ownership, accepted inputs, produced evidence and failure contract.

## Flow Topology

```text
RTL/MAS/SDC
  -> lint and CDC: slang/JasperGold/Xcelium lint plus JasperGold CDC
  -> simulation: Xcelium xrun
  -> coverage: Xcelium cov_work, IMC when available
  -> synthesis: Genus
  -> post-synthesis equivalence: Conformal LEC
  -> implementation: Innovus
  -> extraction: Quantus/QRC via Innovus extractRC
  -> timing: Innovus integrated timing, standalone Tempus upgrade path
  -> rail/power: Innovus rail-analysis, standalone Voltus upgrade path
  -> physical verification: Innovus verify_* commands, Pegasus/Calibre upgrade path
  -> final evidence: JSON reports, logs, DEF/SPEF/GDS, handoff gates
```

## Agent Ownership

| stage | owning agent | primary skill | Cadence engine | blocking evidence |
|---|---|---|---|---|
| RTL lint | `bba-guru-rtl` | `bb-check-lint` | JasperGold checklint, xrun fallback, slang precheck | lint JSON, zero blocking source errors. |
| Verification sim | `bba-guru-verification` | `bb-invoke-xcelium` | Xcelium `xrun` | sim summary, log, waveform and optional coverage database. |
| Coverage collection | `bba-guru-verification` | `bb-collect-coverage` | IMC when installed | coverage JSON and test report; fail-closed if IMC missing. |
| CDC/RDC | `bba-guru-synthesis` | `bb-check-cdc` | JasperGold CDC | `cdc_report.json`, no unwaived violations. |
| Synthesis | `bba-guru-synthesis` | `bb-invoke-genus` | Genus | `netlist.v`, SDF, QoR and parsed synthesis JSON. |
| LEC | `bba-guru-synthesis`, `bba-guru-pd` | `bb-invoke-conformal` | Conformal `lec` | equivalence report with zero non-equivalent points. |
| P&R | `bba-guru-pd` | `bb-invoke-innovus` | Innovus | `.enc`, DEF, GDS, DRC/timing/area JSON. |
| SPEF | `bba-guru-pd` | `bb-invoke-quantus` | QRC through Innovus | SPEF and RC summary. |
| STA | `bba-guru-synthesis`, `bba-guru-pd` | `bb-invoke-tempus` | Innovus timing now; Tempus later | per-corner WNS/TNS JSON. |
| Rail and power | `bba-guru-pd` | `bb-invoke-voltus` | Innovus rail-analysis now; Voltus later | IR, power and current-density evidence. |
| Physical verify | `bba-guru-pd` | `bb-invoke-physverify` | Innovus verify_* now; Pegasus/Calibre later | DRC/connectivity reports and parsed JSON. |

## Ownership Invariants

- Agents own decisions and iterations; skills only render scripts, run tools and parse evidence.
- A tool page must not instruct agents to edit RTL, SDC or physical scripts outside the skill contract.
- All tool calls must source `.claude/scripts/cadence_env.sh` or the caller-provided `BB_CAD_ENV`.
- Missing license, missing binary and version mismatch are environment failures, not design-quality failures.
- Parsed JSON is the machine gate input; logs and native reports are the audit trail.

## GPGPU-Chiplet Constraints

Tool iteration must respect these project constraints:

- no modification of frozen `rtl/gpgpu` core semantics;
- no modification of frozen `rtl/dram/DRAM_AXI_VIP` core parameters;
- HIPI-only external protocol path;
- AXI internal fabric only, not coherency;
- wrapper/adapter/shell/harness changes only;
- no tapeout claim from ASAP7 research-flow evidence.

