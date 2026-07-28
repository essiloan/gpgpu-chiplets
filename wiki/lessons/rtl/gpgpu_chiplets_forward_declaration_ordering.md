---
title: "Declare all regs/wires before the always_ff block that references them"
stage: rtl
design: gpgpu_chiplets
flow_id: RTL-gpgpu_chiplets-1784122203
date: 2026-07-16
---
# Declare all regs/wires before the always_ff block that references them

## Context
gpgpu_chiplets RTL run 2026-07 (BF-001: slang error on ff_clear_hipi_sync).
When inserting the M13 CDC Option-C fix (a new always_ff block in clk_hipi domain),
the reg [1:0] ff_clear_hipi_sync declaration was placed after the always_ff block
that referenced it. slang 11.0.0 enforces IEEE 1800-2017 declaration-before-use.

## Rule
When adding new always_ff/assign blocks to an existing module:
1. Place all new reg/wire/logic declarations at the TOP of the module scope
   (or in the existing declaration cluster), NOT inline adjacent to the block.
2. Run slang --lint-only after every edit to catch forward-declaration errors
   before committing.

## Why this matters
Xcelium and verilator silently accept module-scope forward references,
so the bug is invisible until slang runs. slang is authoritative for
IEEE 1800-2017 compliance and is the first static tool to run.
