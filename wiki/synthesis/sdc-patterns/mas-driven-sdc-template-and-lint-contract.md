---
title: MAS Driven SDC Template and Lint Contract
type: design-note
status: reviewed
scope: Babel/cadence_harness MAS-driven SDC generation
source_links:
  - "local:/home/s8/Babel/.claude/skills/bb-create-sdc/SKILL.md"
  - "local:/home/s8/Babel/.claude/skills/bb-create-sdc/scripts/render_sdc_py.py"
  - "local:/home/s8/Babel/.claude/skills/bb-create-sdc/scripts/validate_sdc.py"
  - "https://github.com/The-OpenROAD-Project/OpenSTA"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [mas, synthesis, timing]
topic_tags: [area/eda-tools, concept/sdc, concept/mas, concept/constraints]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# MAS Driven SDC Template and Lint Contract

## Decision

`bb-create-sdc` shall render SDC from MAS timing fields and validate it before Genus synthesis. The generated file is an artifact; hand edits are temporary debug only and must be back-propagated to MAS.

## Template Sections

| section | generated from | notes |
|---|---|---|
| header | design name, timestamp, spec hash | supports provenance. |
| clocks | `clock_domains[]` | `create_clock` for real top clocks. |
| generated clocks | MAS generated-clock records | require master clocks. |
| IO delays | `io_timing` | exclude clock/reset/test-only ports. |
| exceptions | `path_exceptions[]` | require source requirement and owner. |
| uncertainty | corner policy/default margin | after clocks are created. |
| groups | clock relationship records | avoid overlapping clock groups. |

## Minimal Output Pattern

```tcl
# Generated from MAS. Do not hand-edit as source of truth.
create_clock -name clk_sys -period 2.000 [get_ports clk_sys]
set_clock_uncertainty 0.050 [get_clocks clk_sys]
set_input_delay  -clock clk_sys -max 0.600 [get_ports {...}]
set_output_delay -clock clk_sys -max 0.600 [get_ports {...}]
set_false_path -from [get_ports rst_n]
```

## Lint Levels

| level | engine | purpose |
|---|---|---|
| syntax-only | Genus `read_sdc` path without full Liberty when configured. | Catch parsing and basic command errors quickly. |
| Liberty-aware | Genus with library loading. | Catch object binding issues against real design/lib context. |
| timing-engine | Innovus/Tempus/OpenSTA when available. | Catch scenario and timing analysis issues. |

## Fail Conditions

- SDC file missing or empty.
- No clocks generated for a sequential design.
- Any `Error:` from the selected validator.
- Clock group overlap.
- Generated clock missing master clock.
- Exception endpoint resolves to zero objects unless explicitly allowed.
- IO delay applied to clock ports.

## Review Output

The SDC generation report should expose:

```json
{
  "valid": true,
  "validator": "genus",
  "clocks": 1,
  "io_constraints": 42,
  "exceptions": 3,
  "warnings": []
}
```

## GPGPU-Chiplet Application

The default Phase A SDC should prioritize a clean `clk_sys` path through wrapper/adapter/AXI/CSR logic. HIPI PHY/link clocks, DRAM native TSV clocks and scan clocks are only constrained when the corresponding RTL and mode are present.

