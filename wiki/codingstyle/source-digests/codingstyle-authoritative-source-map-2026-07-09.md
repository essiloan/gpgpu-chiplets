---
title: Coding Style Authoritative Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/source-digests/codingstyle-authoritative-source-map-2026-07-09.md"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://github.com/lowRISC/style-guides/blob/master/DVCodingStyle.md"
  - "url:https://opentitan.org/book/doc/contributing/style_guides/index.html"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
  - "url:https://www.accellera.org/downloads/standards/uvm"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, formal, synthesis]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "area/verification"
  - "concept/coding-style"
  - "concept/provenance"
confidence: high
---

# Coding Style Authoritative Source Map

## Purpose

This source map defines the evidence base for `wiki/codingstyle/**`. It separates normative language references, project-grade style rules, lint/tool enforcement, and legacy/contextual guides so agents do not treat all style material as equally authoritative.

## Source Hierarchy

| class | sources | use in this wiki |
|---|---|---|
| Language authority | IEEE 1800 SystemVerilog standard entry; Accellera standards portal | Syntax, language constructs, and semantic boundaries. Do not paraphrase compliance-critical clauses without checking the standard text. |
| Open silicon project rules | lowRISC Verilog/DV style guides; OpenTitan style/methodology docs | Primary project-style reference for naming, reset/clock convention, RTL structure, DV discipline, lint/formal integration. |
| Tool-enforced style | CHIPS Alliance Verible lint documentation and rules | CI/lint gate design, waiver policy, automated style enforcement. |
| Verification methodology | Accellera UVM standard; lowRISC DV style guide; OpenTitan DV methodology | Testbench/UVM naming, sequence/scoreboard style, assertions and coverage handoff. |
| Legacy/secondary context | Freescale HDL coding standard, SystemVerilog.io guide, Doulos tutorials | Useful background and comparison, not the final source of truth when newer project-specific guidance exists. |
| Local project constraints | `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md`, CBB/MAS/CDC wiki | Converts generic style rules into local wrapper/adaptor constraints. |

## Inclusion Rules

- Prefer official standards, maintained open-source project guides, and tool documentation.
- Use older corporate standards for historical practice only unless the rule is still compatible with SystemVerilog and local tools.
- Do not copy entire style guides into the wiki. Extract stable project rules and cite the original.
- Any rule that affects signoff, CDC/RDC, synthesis, or formal must be traceable to local flow behavior or a primary/tool source.

## Enterprise Coverage Targets

| area | required local wiki coverage |
|---|---|
| Language subset | Which SystemVerilog constructs are allowed for synthesizable RTL and which are testbench-only. |
| Naming and ports | `_i/_o/_io`, `_ni`, `_q/_d`, package/type naming, generated RTL consistency. |
| Procedural blocks | `always_ff`, `always_comb`, `always_latch`, blocking/nonblocking assignment rules. |
| Combinational safety | Defaults, full assignment, latch avoidance, X-prop awareness. |
| Reset and clock | Reset style, sync release, clock gating, generated clocks, CDC/RDC coding. |
| Lint and CI | Verible/Jasper/Xcelium lint rule profile, waivers, severity policy. |
| DV style | UVM/SVA and Verilator+C++ structure, sequence naming, scoreboard and coverage expectations. |
| Review checklist | Enterprise RTL review gate before lint/CDC/formal/synthesis handoff. |

## Local Policy Summary

- New wrapper/adaptor RTL should follow the lowRISC/OpenTitan style family unless a frozen imported IP requires a boundary adapter.
- Generated CBB RTL should use explicit parameter ranges, `_i/_o/_ni` suffixes, `always_ff`/`always_comb`, and bindable SVA hooks.
- Imported frozen GPGPU/DRAM RTL is not reformatted for style compliance. Style rules apply at the wrapper boundary.
- Lint waivers must be local, named, justified, and reviewed; broad waiver files are not coding style.

## Open Gaps

- The exact Cadence Jasper/Xcelium lint rule profile for `gpgpu_chiplets` has not yet been converted into a checked-in project rule file.
- No autoformatter configuration is recorded yet.
- Style compliance has not been run across the frozen GPGPU tree and should not be used to force churn in frozen RTL.
