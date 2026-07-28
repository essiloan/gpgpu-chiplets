---
title: Synthesis Enterprise Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness wiki/synthesis enterprise expansion
source_links:
  - "local:/home/s8/Babel/.claude/agents/bba-guru-synthesis.md"
  - "local:/home/s8/Babel/.claude/skills/bb-invoke-genus/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-create-sdc/SKILL.md"
  - "local:/home/s8/Babel/.claude/references/asap7_cadence_corners.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "https://www.cadence.com/en_US/home/resources/datasheets/genus-synthesis-solution-ds.html"
  - "https://www.cadence.com/en_US/home/resources/datasheets/conformal-equivalence-checker-ds.html"
  - "https://www.cadence.com/en_US/home/resources/datasheets/joules-rtl-power-solution-ds.html"
  - "https://www.cadence.com/en_US/home/tools/digital-design-and-signoff/silicon-signoff/tempus-timing-signoff-solution.html"
  - "https://standards.ieee.org/ieee/1801/7466/"
  - "https://standards.ieee.org/ieee/1800/7743/"
  - "https://openroad.readthedocs.io/en/latest/main/src/rsz/README.html"
  - "https://github.com/The-OpenROAD-Project/OpenSTA"
  - "https://yosyshq.net/yosys/documentation.html"
  - "https://github.com/berkeley-abc/abc"
source_quality: mixed-primary-and-community
last_verified: 2026-07-09
flow_stages:
  - "synthesis"
  - "timing"
  - "power"
  - "verification"
  - "physical-design"
topic_tags: [area/eda-tools, area/digital-ic-design, concept/synthesis, concept/provenance]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Synthesis Enterprise Source Map 2026-07-09

## Purpose

This source map defines which materials are allowed to support `wiki/synthesis` design notes for `gpgpu_chiplets`. The notes are local engineering synthesis, not copies of vendor manuals or standards.

## Local Authority

| source | use in this wiki area | boundary |
|---|---|---|
| `.claude/agents/bba-guru-synthesis.md` | Stage owner, artifact contract, CDC/RDC, Genus, Conformal, timing, handoff gates. | Workflow authority for this harness only. |
| `.claude/skills/bb-invoke-genus/SKILL.md` | Genus invocation, PLE, multi-VT Liberty, output contract and failure classes. | Command truth only for the installed harness version. |
| `.claude/skills/bb-create-sdc/SKILL.md` | MAS-driven SDC generation, Genus lint, SDC traceability. | SDC source of truth is MAS, not RTL inference. |
| `.claude/references/asap7_cadence_corners.md` | Canonical ASAP7 corner names and stage usage. | ASAP7 has limited public/research corner coverage; do not claim foundry signoff. |
| `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md` | Architecture constraints: frozen GPGPU/DRAM cores, wrapper-only edits, 500 MHz ASAP7 target, no-tapeout scope. | Higher priority than generic EDA methodology. |

## External Source Tiers

| tier | representative sources | allowed use |
|---|---|---|
| P0 vendor official | Cadence Genus, Conformal, Joules, Tempus public datasheets/pages. | Identify tool class, methodology role and evidence category. |
| P0 standards | IEEE 1801 UPF, IEEE 1800 SystemVerilog, IEEE 1481/Liberty-family public metadata. | Power intent, language semantics and library model provenance. |
| P1 peer vendor official | Synopsys Design Compiler NXT, Formality, PrimeTime. | Cross-check industry terminology: synthesis, LEC and STA. |
| P1 open tooling | OpenROAD Resizer/Clock Gating, OpenSTA, Yosys, ABC. | Community implementation references and fallback mental model, not Cadence command truth. |
| P2 security/open silicon | OpenTitan clock/power/security guidance. | Clock gating and CDC/RDC review patterns when consistent with local constraints. |
| P3 forum/blog | EDA forums, informal tutorials. | Search leads only unless independently verified. |

## Project-Specific Interpretation

The current `cadence_harness` synthesis stage is not a generic RTL-to-GDS flow. It is a constrained stage that must:

- consume PRD/architecture/MAS-derived RTL and SDC;
- preserve frozen `rtl/gpgpu` and `rtl/dram/DRAM_AXI_VIP` boundaries;
- synthesize wrapper/adapter/shell logic with Cadence Genus 25.12;
- keep PLE enabled and load ASAP7 multi-VT Liberty/LEF assets where supported;
- produce a schema-valid `synth_report.json`;
- require CDC/RDC and LEC evidence before `ready-for-pd`;
- keep Innovus/ADN license limitations visible instead of converting them into RTL or SDC changes.

## Claim-Control Rules

| claim type | required evidence |
|---|---|
| "Genus command works on Chiplet_Server" | local run log or harness skill implementation. |
| "timing closed" | `corners[]` with WNS/TNS and timing engine source. |
| "LEC clean" | Conformal report or explicit unavailable/fail-closed status. |
| "CDC/RDC clean" | JasperGold CDC/RDC report with zero unwaived violations. |
| "low power intent complete" | UPF/CPF or explicit no-UPF Phase A statement; clock gating alone is insufficient. |
| "PD-ready" | netlist, constraints, synth report, CDC/RDC, LEC and timing evidence, plus known license caveats. |

## Non-Transferable Sources

- FPGA constraint guides can explain SDC-like concepts, but cannot set ASIC signoff policy.
- Synopsys command syntax cannot be copied into Cadence Genus/Tempus flows.
- OpenROAD/Yosys/ABC behavior cannot be used as a claim about Genus QoR or legal transforms.
- Vendor marketing PPA numbers are not local QoR evidence.

## Follow-Up Sources

- Authorized Cadence Genus/Conformal/Tempus/Joules manuals should be summarized into local notes if license access allows.
- Actual `gpgpu_chiplets` Genus logs and timing reports should be attached once first full-wrapper synthesis exists.
- If standalone Tempus or Joules becomes available on `Chiplet_Server`, update this source map and the handoff notes.

