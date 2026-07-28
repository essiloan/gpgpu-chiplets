---
title: RTL Naming Port Suffix and Package Conventions
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/naming/rtl-naming-port-suffix-and-package-conventions.md"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://opentitan.org/book/doc/contributing/style_guides/index.html"
  - "local:wiki/cbb/wrappers/cbb-parameterization-interface-style-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, synthesis]
topic_tags: [area/digital-ic-design, area/rtl, concept/naming, concept/interface-contract]
confidence: high
---

# RTL Naming Port Suffix and Package Conventions

## Purpose

Consistent naming is a design aid, not cosmetics. It lets humans, linters, CDC tools, generators, and review scripts infer intent from the code.

## Port Suffixes

| suffix | meaning | example |
|---|---|---|
| `_i` | input | `valid_i` |
| `_o` | output | `ready_o` |
| `_io` | bidirectional/inout | `pad_gpio_io` |
| `_ni` | active-low input, usually reset | `rst_ni` |
| `_no` | active-low output | `reset_req_no` |

## Internal Signal Suffixes

| suffix | meaning | example |
|---|---|---|
| `_q` | registered/flop output | `state_q` |
| `_d` | next-state/data before flop | `state_d` |
| `_en` | enable | `counter_en` |
| `_valid`, `_ready` | valid-ready protocol | `cmd_valid`, `cmd_ready` |
| `_req`, `_ack` | request/ack protocol | `halt_req`, `halt_ack` |
| `_err` | error indication | `decode_err` |

## Type and Package Names

- Package names use lower_snake_case with `_pkg` suffix.
- Typedef names use lower_snake_case with `_t` suffix.
- Enum values use a stable prefix or UpperCamelCase by project convention; do not mix styles inside one enum.
- Shared protocol structs must live in a package only if the package is stable and included by file lists.
- Do not hide stateful behavior inside packages.

## Module and File Names

- New generated module names should be stable, searchable, and domain-specific.
- Imported frozen module names are preserved.
- One primary module per file is preferred except intentional CBB library files.
- File names should match the primary module when practical.

## GPGPU Chiplet Guidance

Wrapper modules should translate frozen IP naming into local style at the boundary. Do not propagate historical naming inconsistencies into new CBB, CSR, CDC, or top-level glue modules.

## Review Checklist

- Are reset polarities visible?
- Can valid-ready pairs be found by search?
- Do `_q/_d` names match actual flop/next-state intent?
- Are package/type names stable enough for generated code?
- Does MAS use the same names as RTL, SVA, and CDC intent?
