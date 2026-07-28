---
title: Cadence Verification Formal and Simulation Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: Cadence simulation formal debug and verification management
source_links:
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/simulation-and-testbench-verification/xcelium-simulator.html"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/formal-and-static-verification/jasper-gold-verification-platform.html"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/verification-management/vmanager-verification-management.html"
  - "https://www.cadence.com/en_US/home/tools/system-design-and-verification/debug-analysis/indago-debug-platform.html"
  - "local:/home/s8/Babel/wiki/verification/source-digests/verification-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [rtl, verification, formal, signoff]
topic_tags: [area/verification, area/eda-tools, concept/cadence, concept/formal-verification]
confidence: high
---

# Cadence Verification Formal and Simulation Source Digest

## Purpose

This digest groups Cadence public verification product pages relevant to Babel. It is useful for naming and scoping simulation/formal/debug/management capabilities, while local verification policy controls the actual project path.

## Source Families

| Cadence source | Use in Babel | Boundary |
|---|---|---|
| Xcelium | SystemVerilog simulation and testbench context | Local license, version, command, and logs determine whether Xcelium is available for a task. |
| JasperGold | Formal/static verification context | Local app availability and property setup required for any formal result. |
| vManager | Verification management vocabulary | No project adoption implied unless local workflow adds it. |
| Indago | Debug platform context | Debug methodology only; not current evidence of debug database availability. |
| Local verification source map | Babel testbench, assertion, coverage, cocotb retirement, Verilator/C++ path | Local policy wins over generic product capability. |

## Babel-Specific Policy

- Current IMC-free verification path is Verilator + C++ where appropriate.
- Xcelium/SV/UVM can be documented and used when local tool availability supports the work.
- Formal/JasperGold content should be phrased as "formal-ready property planning" unless local formal runs exist.
- Do not resurrect cocotb. The project explicitly removed the cocotb directory and uses Verilator + C++ as the replacement path.

## Evidence Matrix

| Verification statement | Acceptable evidence |
|---|---|
| "Xcelium supports SV simulation as a product family" | Cadence public page. |
| "This Babel test passed in Xcelium" | Local command, seed, log, run directory, test list. |
| "This property is formal-ready" | SVA/property file, assumptions, bounded/unbounded intent, local review. |
| "JasperGold proved this property" | Local formal run report and tool version. |
| "Coverage is adequate" | Coverage report plus coverage model and exclusions. |

## Search Keywords

`Xcelium`, `JasperGold`, `vManager`, `Indago`, `SystemVerilog simulation`, `formal verification`, `assertion`, `coverage`, `IMC-free`, `Verilator C++`.

