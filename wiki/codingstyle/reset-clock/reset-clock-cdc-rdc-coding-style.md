---
title: Reset Clock CDC RDC Coding Style
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/reset-clock/reset-clock-cdc-rdc-coding-style.md"
  - "local:wiki/cbb/sync/2ff-sync.md"
  - "local:wiki/cbb/clock-reset/reset-synchronizer-release-contract.md"
  - "local:wiki/cbb/clock-reset/clock-gate.md"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "rtl"
  - "verification"
  - "cdc"
  - "synthesis"
  - "physical-design"
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "area/verification"
  - "concept/reset"
  - "concept/clocking"
  - "concept/cdc"
confidence: high
---

# Reset Clock CDC RDC Coding Style

## Purpose

This note defines local style for reset, clock, CDC, and RDC sensitive RTL. These rules are design-signoff relevant: naming and structure must help CDC/RDC tools recognize intent.

## Naming Rules

| signal class | rule | example |
|---|---|---|
| clock input | suffix `_i`, include domain when multiple clocks exist | `clk_sys_i`, `clk_hipi_i` |
| active-low reset input | suffix `_ni` | `rst_sys_ni` |
| synchronized reset | suffix `_sync_ni` or domain-qualified `_ni` | `rst_hipi_sync_ni` |
| clock enable | suffix `_en` or `_ce` by local convention | `cmd_fifo_en` |
| gated/generated clock | explicit domain name | `clk_csr_gated` |

## Reset Rules

- Reset polarity must be visible in the name.
- Async assertion and sync release must use the reset synchronizer CBB.
- Do not fan out one synchronized reset into unrelated clock domains.
- Reset during outstanding transactions must be handled through drain/drop/fault policy.
- Large memory arrays are not assumed reset unless wrapper implements clearing.

## Clock Rules

- Do not gate clocks with combinational `clk & en`.
- Prefer clock enable for early RTL unless power intent and DFT are ready.
- If clock gating is used, use the clock-gate CBB and include test bypass.
- Generated/gated clocks must be represented in constraints and CDC/RDC intent.

## CDC Rules

| crossing | required CBB |
|---|---|
| single-bit level | `wiki/cbb/sync/2ff-sync.md` |
| reset release | `wiki/cbb/clock-reset/reset-synchronizer-release-contract.md` |
| bounded event pulse | `wiki/cbb/sync/pulse-toggle-synchronizer-contract.md` |
| exactly-once rare control transfer | `wiki/cbb/sync/req-ack-handshake-cdc-contract.md` |
| multi-bit ordered data | `wiki/cbb/fifo-buffer/async-fifo-gray-pointer-cdc-contract.md` |

## Tool Handoff

Every CDC/RDC-sensitive module should provide:

- source and destination clocks;
- reset domains;
- CBB reuse tag;
- instance path pattern for waiver/intention;
- assertion/bind deck path if available;
- justification for any non-CBB crossing.

## GPGPU Chiplet Guidance

For Phase A, prefer one `CLK_SYS` where possible. Add CDC structures only when clock domains are actually independent. Do not use CDC CBBs to hide a poorly specified clocking architecture.
