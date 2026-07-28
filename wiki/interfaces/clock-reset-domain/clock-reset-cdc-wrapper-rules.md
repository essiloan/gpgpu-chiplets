---
title: Clock Reset CDC Wrapper Rules for GPGPU Chiplet
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets clock reset CDC
source_links:
  - "https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "local:/home/s8/Babel/wiki/cbb/sync/2ff-sync.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "architecture"
  - "rtl"
  - "verification"
  - "cdc"
  - "synthesis"
topic_tags:
  - "area/rtl"
  - "area/verification"
  - "concept/cdc"
  - "concept/reset"
  - "status/design-relevant"
confidence: high
---

# Clock Reset CDC Wrapper Rules for GPGPU Chiplet

## Decision

Phase A should minimize clock domains. Use one primary `clk_sys` for wrapper, AXI crossbar, GPGPU wrapper and DRAM VIP where practical. Model HIPI sideband/test clocks only when needed, and mark every crossing explicitly. Do not introduce DVFS, dynamic clock ratios or partial reset recovery before the minimal architecture is stable.

## Clock Domains

| Domain | Phase A status | Notes |
|---|---|---|
| `clk_sys` | required | Main wrapper/fabric/GPGPU/DRAM VIP clock target, 500 MHz architecture goal. |
| `mgmt_clk` | optional model | Use only if sideband management must survive `clk_sys` stop. |
| `d2d_link_clk` | optional model | HIPI logic PHY or behavioral link model. |
| `debug_test_clk` | optional model | JTAG/IJTAG/test access behavior. |

Each optional clock must add a CDC checklist entry and test. If no independent behavior is required, keep it synchronous to `clk_sys`.

## Reset Rules

- Reset assertion may be asynchronous, but deassertion must be synchronized per clock domain.
- Release order: local controller -> management/sideband -> DRAM wrapper init -> firewall default deny -> GPGPU wrapper release.
- Reset during outstanding transactions must drain, cancel or poison; it must not silently drop requests.
- Security/lifecycle reset state cannot be controlled by untrusted firmware.
- Every reset cause must be readable in `RESET_CAUSE` after release.

## CDC Rules

- Use named synchronizer CBBs such as `2ff-sync` for single-bit control/status crossings.
- Use async FIFO or handshake bridge for multi-bit payload crossings.
- Gray-code counters only when their decode and sampling rules are documented.
- Do not cross raw AXI buses without an explicit CDC bridge.
- Do not rely on "slow changing" multi-bit buses unless accompanied by stable qualifier and assertion.

## Required Static Checks

| Check | Expected evidence |
|---|---|
| Clock list | `arch_spec` and MAS list every clock and reset. |
| Reset polarity | Consistent naming, for example `rst_n` or documented active-high reset. |
| CDC path inventory | Every crossing has synchronizer/bridge or waiver. |
| SDC alignment | Clock/reset assumptions appear in SDC constraints. |
| Assertion coverage | Reset and ready/valid properties cover adapter boundaries. |

## Verification Tests

1. Reset release reaches operational state.
2. Reset asserted during AXI read/write outstanding.
3. Optional sideband status read before data path ready.
4. Synchronizer output does not glitch in directed toggle test.
5. CDC lint/JasperGold CDC run has no unreviewed crossing.

## Deferred Features

DVFS, multi-PLL ratios, clock-domain power gating, retention, arbitrary partial reset and dynamic link retrain clocks are deferred until Phase A functional and timing closure evidence shows they are necessary.

