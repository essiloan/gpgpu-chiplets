---
title: RTL Verification and Power Standards Digest 2026-07-09
type: source-digest
status: reviewed
scope: SystemVerilog, UVM, assertions, low-power intent
source_links:
  - "https://www.accellera.org/downloads/standards/systemverilog"
  - "https://www.accellera.org/downloads/standards/uvm"
  - "https://www.accellera.org/downloads/standards/pss"
  - "https://www.accellera.org/downloads/standards/upf"
  - "https://www.globenewswire.com/news-release/2025/03/19/3045618/0/en/accellera-announces-ieee-standard-1801-2024-is-available-through-ieee-get-program.html"
  - "local:/home/s8/Babel/wiki/verification/source-digests/verification-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/wiki/codingstyle/source-digests/codingstyle-authoritative-source-map-2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages:
  - "rtl"
  - "verification"
  - "formal"
  - "synthesis"
  - "power"
  - "signoff"
topic_tags: [area/rtl, area/verification, concept/systemverilog, concept/upf]
confidence: high
---

# RTL Verification and Power Standards Digest

## Purpose

This digest routes agents to official standards families for RTL, verification, assertions, portable stimulus, and low-power intent. It is intended to strengthen vocabulary and review discipline for Babel while preserving the local tool and phase boundaries.

## Source Families

| Source family | Use in Babel | Boundary |
|---|---|---|
| SystemVerilog / IEEE 1800 family | RTL and testbench language concepts, synthesizable coding vocabulary, assertions | Exact clause interpretation requires licensed standard/manual access and local tool support checks. |
| UVM / IEEE 1800.2 family | Reusable SV verification methodology, components, sequences, scoreboards, reports | Phase A may use simpler directed SV/C++ tests; UVM is not mandatory. |
| Portable Stimulus / PSS | Scenario-level stimulus planning and reuse vocabulary | Do not introduce PSS tooling unless explicitly adopted. |
| UPF / IEEE 1801 family | Power intent concepts: power domains, isolation, retention, level shifting, supply sets | Do not claim low-power implementation or signoff unless local UPF and tool evidence exist. |
| Local verification source map | Current Babel verification rules and cocotb retirement | Local policy wins over generic methodology. |
| Local coding style source map | Style, lint, reset, naming, review checklist | Local style decisions are project-specific. |

## Babel-Specific Interpretation

| Topic | Recommended use |
|---|---|
| Synthesizable RTL | Use SystemVerilog vocabulary but keep to locally supported constructs and coding style. |
| Assertions | Treat SVA as a reviewable contract layer around wrappers, AXI/HIPI adapters, reset, and outstanding transaction behavior. |
| Verification methodology | Prefer Verilator + C++ and directed SV tests for IMC-free Phase A; use Xcelium/SV/UVM where tool availability supports it. |
| Low-power intent | Maintain an architecture-level UPF/power-domain policy before claiming any power-aware simulation or implementation. |
| Coverage | Use coverage terms carefully; a source says what coverage mechanisms are, local reports show achieved coverage. |

## Non-Substitution Rules

- Accellera/IEEE standards define concepts; local simulator/synthesizer behavior must be verified with local tools.
- UVM examples do not require Babel to adopt full UVM in Phase A.
- UPF documents do not imply any power-gated implementation exists.
- PSS should remain background unless a project decision introduces it.
- cocotb is not a new Babel default; current project policy is Verilator + C++ for the IMC-free path.

## Search Keywords

`SystemVerilog`, `IEEE 1800`, `SVA`, `assertion`, `UVM`, `IEEE 1800.2`, `PSS`, `UPF`, `IEEE 1801`, `power domain`, `isolation`, `retention`, `level shifter`.

