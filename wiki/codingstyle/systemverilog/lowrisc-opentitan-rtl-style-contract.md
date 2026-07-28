---
title: lowRISC and OpenTitan RTL Style Contract
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/systemverilog/lowrisc-opentitan-rtl-style-contract.md"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://opentitan.org/book/doc/contributing/style_guides/index.html"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, synthesis]
topic_tags: [area/digital-ic-design, area/rtl, concept/coding-style, concept/opentitan]
confidence: high
---

# lowRISC and OpenTitan RTL Style Contract

## Purpose

This note adapts the lowRISC/OpenTitan style family into local rules for `gpgpu_chiplets` generated RTL. The source guides are maintained by an open silicon project and are therefore a strong practical reference for reusable SystemVerilog IP.

## Local Rule Set

| topic | local rule |
|---|---|
| file structure | One primary module per file for generated wrapper RTL unless the file is an intentional small CBB library. |
| module naming | Use lower_snake_case or stable project prefix for generated modules; imported frozen modules keep their names. |
| ports | Use `_i`, `_o`, `_io`; active-low reset uses `_ni`. |
| registered signals | Use `_q` for flop output and `_d` for next-state signal where next-state style is used. |
| combinational blocks | Use `always_comb` and default assignments at the top. |
| sequential blocks | Use `always_ff`; nonblocking assignment only. |
| FSMs | Use `typedef enum logic` for states and split next-state/output logic when complexity grows. |
| parameters | Use `parameter` for user configuration and `localparam` for derived values. |
| packages | Put stable shared typedefs/params in packages; do not hide hardware behavior in packages. |
| comments | Explain architectural intent, protocol corner cases, and non-obvious constraints, not obvious assignments. |

## Reset and Clock Policy

- Use explicit reset polarity in the signal name.
- Prefer wrapper-level reset synchronizer CBB for async reset release into each clock domain.
- Do not gate clocks through combinational logic.
- Prefer clock enable before introducing integrated clock gating unless a power/signoff plan exists.
- Every derived/gated clock must be named and represented in constraints.

## Generated RTL Policy

Generated RTL should be boring and reviewable:

- stable port ordering;
- deterministic formatting;
- no implicit nets;
- no hidden latches;
- no mixed blocking/nonblocking assignment in the same sequential intent;
- no broad lint waivers emitted with the code;
- comments linking generated modules back to MAS/CBB source records.

## Boundary with Frozen IP

Frozen imported RTL can violate local style without being rewritten. The style contract applies to:

- new top-level wrappers;
- adapters around frozen GPGPU/DRAM RTL;
- CBB starter library;
- CSR/debug/reset/security/DFx shells;
- generated verification harness code.

## Verification Hooks

Every reusable generated module should identify:

- protocol assertions;
- reset assertions;
- CDC class, if any;
- lint waiver expectations;
- testbench smoke requirements.

## References

- lowRISC Verilog Coding Style Guide.
- OpenTitan style guides and hardware methodology.
