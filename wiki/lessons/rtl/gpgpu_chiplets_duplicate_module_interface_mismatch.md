---
title: "Inline duplicate module with different port interface not caught by duplicate check"
stage: rtl
design: gpgpu_chiplets
flow_id: RTL-gpgpu_chiplets-1784122203
date: 2026-07-16
---
# Inline duplicate module with different port interface not caught by duplicate check

## Context
gpgpu_chiplets RTL run 2026-07 (INTEG-F-002).
gpgpu_mem_cdc_bridge.sv had an inline cbb_async_fifo_gray definition with
en/full/empty ports, while the CBB library version uses valid/ready handshake.
The integrator duplicate_modules check did NOT flag this (it detects only same-interface duplicates).

## Rule
When a module contains an inline copy of a CBB under the same name but with a
DIFFERENT port interface, the duplicate check will not flag it — the inline copy
silently shadows the CBB library version.

## Prevention
Before writing any module, grep the source tree and CBB library for existing
definitions of any module you plan to instantiate or define:
  grep -r "module cbb_async_fifo_gray" designs/ wiki/
If a CBB provides the functionality, instantiate it; never define an inline copy.
