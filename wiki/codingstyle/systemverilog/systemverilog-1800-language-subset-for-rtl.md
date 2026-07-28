---
title: SystemVerilog 1800 Language Subset for Synthesizable RTL
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/systemverilog/systemverilog-1800-language-subset-for-rtl.md"
  - "url:https://standards.ieee.org/ieee/1800/7743/"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, synthesis]
topic_tags: [area/digital-ic-design, area/rtl, concept/systemverilog, concept/synthesizable-rtl]
confidence: high
---

# SystemVerilog 1800 Language Subset for Synthesizable RTL

## Purpose

This note defines the local SystemVerilog subset for generated wrapper/adaptor RTL. It is not a replacement for IEEE 1800. It is a project policy for writing RTL that can pass lint, simulation, formal checks, and synthesis with fewer tool-dependent surprises.

## Allowed by Default

| construct | policy | notes |
|---|---|---|
| `logic` | preferred signal type | Use for nets and variables unless tri-state or multi-driver behavior is intentional. |
| `always_ff` | required for sequential logic | One clock edge; optional reset edge; nonblocking assignments only. |
| `always_comb` | required for combinational logic | Complete assignments; no storage intent. |
| `always_latch` | allowed only for explicit latch/ICG modeling | Requires design review and lint justification. |
| `typedef enum logic` | preferred FSM state type | State encodings must match MAS/FSM docs when specified. |
| `struct packed` | allowed for local bundles | Use stable package/interface only after tool support is proven. |
| `localparam` | required for derived widths | Avoid repeated `$clog2` expressions in ports/body. |
| `unique case` / `priority case` | allowed with care | Use only when priority/parallel semantics are intended and verified. |
| assertions | allowed in RTL under guard or bind | Synthesis exclusion policy must be clear. |

## Restricted or Review-Only

| construct | policy |
|---|---|
| implicit nets | forbidden; use ``default_nettype none`` for new reusable files. |
| unsized constants in width-sensitive logic | avoid; size or cast explicitly. |
| `casex` | forbidden for synthesizable control unless explicitly waived. |
| `casez` | review-only; document wildcard semantics. |
| `force/release`, delays, event controls outside clock/reset | testbench-only. |
| dynamic arrays, queues, classes, mailboxes | testbench-only. |
| `initial` blocks | allowed for elaboration assertions and simulation-only code; not for hardware state initialization unless flow-specific. |
| generated clocks in RTL | review-only; prefer clock enables or approved clock-gate CBB. |

## Synthesizable RTL Contract

- A module must state its clock and reset ownership.
- Every register must be assigned in exactly one sequential block.
- Every combinational output must be assigned on every path.
- No inferred latch is allowed unless the module is explicitly a latch/ICG CBB.
- No combinational loop is allowed across valid-ready paths.
- Width conversions must be explicit when truncation or extension is intended.
- Testbench-only SystemVerilog must not appear in synthesis file lists.

## Local GPGPU Chiplet Guidance

For `gpgpu_chiplets`, this subset applies to new wrappers, adapters, CBB starter RTL, CSR/debug shell, reset/clock shell, and verification harness RTL. It does not authorize reformatting or rewriting frozen imported GPGPU/DRAM core RTL.

## Review Questions

- Does every `always_ff` have a single clear clocking intent?
- Does every `always_comb` assign all outputs by default?
- Are all parameter-derived widths stable for edge cases such as depth 1 or width 1?
- Is any testbench-only construct present in files that synthesis will read?
- Are assertions bound or guarded so synthesis behavior is deterministic?

## References

- IEEE 1800 SystemVerilog standard entry, IEEE Standards Association.
- lowRISC Verilog Coding Style Guide.
- OpenTitan hardware methodology documentation.
