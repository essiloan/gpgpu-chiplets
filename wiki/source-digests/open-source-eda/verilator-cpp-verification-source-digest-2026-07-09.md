---
title: Verilator C++ Verification Source Digest 2026-07-09
type: source-digest
status: reviewed
scope: Verilator and C++ testbench verification path
source_links:
  - "https://verilator.org/guide/latest/"
  - "https://github.com/verilator/verilator"
  - "local:/home/s8/Babel/wiki/verification/source-digests/verification-enterprise-source-map-2026-07-09.md"
  - "local:/home/s8/Babel/doc/cadence_harness/imc_free_coverage_situation_2026-07-09.md"
source_quality: mixed-primary-and-internal
last_verified: 2026-07-09
flow_stages: [rtl, verification]
topic_tags: [area/verification, area/rtl, concept/verilator, concept/cpp-testbench]
confidence: high
---

# Verilator C++ Verification Source Digest

## Purpose

This digest records the official/community sources used for the IMC-free Verilator + C++ verification path. It exists because Babel explicitly retired cocotb for this harness and needs a durable replacement evidence path.

## Source Families

| Source | Use in Babel | Boundary |
|---|---|---|
| Verilator official guide | Build/run concepts, supported usage model, C++/SystemC integration vocabulary, warning model | Exact support depends on installed Verilator version and local RTL features. |
| Verilator GitHub repository | Current open-source project source and issue context | Issues are debug leads, not project requirements. |
| Local verification source map | Babel verification policy, testbench architecture, cocotb retirement | Local policy is authoritative. |
| Local IMC-free coverage note | Current project-specific coverage/tool availability context | Time-specific; update when local tool availability changes. |

## Babel-Specific Policy

- Use Verilator + C++ for fast directed tests, protocol scoreboards, reset/outstanding behavior checks, and wrapper-level regressions where supported.
- Use SystemVerilog assertions and carefully selected lint/warnings as executable interface contracts where practical.
- Use Xcelium/SV/UVM only when local availability supports it and the additional methodology cost is justified.
- Do not add cocotb for new work in this harness.

## Evidence Expectations

| Evidence | Required details |
|---|---|
| Test pass | Command, seed/config, RTL filelist, generated executable path, log. |
| Warning waiver | Warning ID, file/line or module scope, rationale, owner. |
| Scoreboard result | Observed/expected transaction definition and mismatch reporting. |
| Regression summary | Test list, pass/fail counts, runtime, version. |
| Unsupported feature | Verilator version, failing construct, minimized repro if needed. |

## Search Keywords

`Verilator`, `C++ testbench`, `IMC-free`, `cocotb retired`, `scoreboard`, `directed test`, `SystemVerilog assertion`, `warning waiver`, `regression`.

