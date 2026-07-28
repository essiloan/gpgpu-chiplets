---
title: CBB Parameterization and Interface Style Contract
type: cbb-note
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/wrappers/cbb-parameterization-interface-style-contract.md"
  - "local:wiki/cbb/governance/cbb-reuse-governance-and-selection-matrix.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/comportability/index.html"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "url:https://github.com/lowRISC/style-guides"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags: [area/digital-ic-design, area/rtl, concept/coding-style, concept/interface-contract]
confidence: high
name: cbb-parameterization-interface-style
version: 0.1.0
---

# CBB Parameterization and Interface Style Contract

## Overview

This note defines naming, parameter, reset, and interface style rules for reusable CBBs in the harness. It exists so generated RTL can be searched, reviewed, constrained, and verified consistently.

The rules are intentionally conservative. A CBB with a smaller feature set and clear behavior is preferable to a highly configurable block whose illegal modes are unclear.

## Naming Rules

| item | rule |
|---|---|
| clocks | suffix `_i`; name by domain, e.g. `clk_i`, `clk_sys_i`, `clk_dst_i`. |
| active-low resets | suffix `_ni`, e.g. `rst_ni`, `rst_dst_ni`. |
| inputs/outputs | use `_i` and `_o` suffixes. |
| parameters | `UpperCamelCase`, e.g. `DataWidth`, `Depth`, `SyncStages`. |
| localparams | derive widths with named localparams, e.g. `AddrWidth`. |
| valid-ready | pair `valid` with `ready`; payload stable while valid high and ready low. |
| error/status | sticky status must have explicit clear, live status must be named as live. |

## Parameter Rules

- Parameters must have legal ranges.
- Illegal combinations should fail elaboration with clear assertions.
- Derived widths should use localparams, not repeated `$clog2` expressions in ports.
- Width-zero configurations are forbidden unless the CBB explicitly supports them.
- Depth values must state whether non-power-of-two depths are legal.
- Mode parameters must be enumerated by documentation and test coverage.

Example elaboration check:

```systemverilog
initial begin
  assert (Depth > 0) else $fatal(1, "Depth must be positive");
  assert (DataWidth > 0) else $fatal(1, "DataWidth must be positive");
end
```

## Reset Rules

- Valid bits, pointers, counters, and error state must reset.
- Large memory arrays should not be assumed reset unless the wrapper implements clearing.
- Reset assertion/deassertion style must be documented.
- Cross-domain reset release uses the reset synchronizer CBB.
- Reset during outstanding protocol activity must have a defined drain/drop/fault policy.

## Interface Rules

- Prefer explicit scalar/vector ports for small CBBs unless the project has a stable interface package.
- Do not hide clocks/resets inside SystemVerilog interfaces for generated CBBs unless tool flow support is proven.
- Do not mix unrelated protocols in one CBB port list.
- If a CBB has an optional sideband, document whether tying it off changes behavior.
- Every output valid/error/status signal must define reset value.

## Documentation Template

Every new CBB note should include:

```markdown
## Overview
## Interface
## Parameters
## Behavioral Contract
## Timing and CDC/RDC
## Verification Requirements
## GPGPU Chiplet Guidance
## Common Pitfalls
## Reuse Tag
```

## GPGPU Chiplet Guidance

Generated wrapper RTL should use these rules even when the frozen GPGPU core uses different historical naming. The wrapper may translate names at the boundary, but new top-level CBBs should remain consistent.

## Review Checklist

- Are all parameter legal ranges stated?
- Are reset values and reset style explicit?
- Is ready/valid stability stated?
- Are CDC/RDC crossings classified?
- Are error cases visible?
- Does the MAS reuse tag match the CBB note name?

## Reuse Tag

Set `mas.modules[i].reuse = "cbb-parameterization-interface-style"` for style-only helper artifacts.
