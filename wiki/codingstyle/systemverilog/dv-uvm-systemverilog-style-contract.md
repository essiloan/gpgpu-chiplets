---
title: DV UVM SystemVerilog Style Contract
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/systemverilog/dv-uvm-systemverilog-style-contract.md"
  - "url:https://www.accellera.org/downloads/standards/uvm"
  - "url:https://github.com/lowRISC/style-guides/blob/master/DVCodingStyle.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [verification, formal, rtl]
topic_tags: [area/verification, area/rtl, concept/uvm, concept/coding-style]
confidence: high
---

# DV UVM SystemVerilog Style Contract

## Purpose

This note defines local style expectations for SystemVerilog verification code. It is aligned with Accellera UVM as the methodology standard and lowRISC/OpenTitan style as practical open silicon guidance.

## Scope

Applies to:

- UVM components, sequences, monitors, drivers, scoreboards, and coverage;
- SVA bind modules;
- transaction classes and reference models;
- generated testbench skeletons;
- verification-only packages.

Does not apply to synthesizable RTL except where SVA modules are bound into RTL verification.

## Naming and Structure

| item | rule |
|---|---|
| transaction class | suffix `_item` or `_txn` by local convention. |
| sequence | suffix `_seq`. |
| driver | suffix `_driver`. |
| monitor | suffix `_monitor`. |
| scoreboard | suffix `_scoreboard`. |
| agent/env/test | suffix `_agent`, `_env`, `_test`. |
| config object | suffix `_cfg`. |
| coverage collector | suffix `_cov` or `_coverage`. |

## DV Coding Rules

- Keep stimulus, checking, and coverage separated.
- Do not hide protocol checks only in waveform inspection.
- Scoreboards must define ordering assumptions.
- Monitors should observe, not drive.
- Drivers should implement backpressure and reset behavior explicitly.
- Coverage points must map to verification plan IDs.
- Random constraints must be named and reviewable.

## SVA Rules

- Separate assumptions from assertions.
- Bind protocol assertions near interfaces.
- Use reset disable conditions consistently.
- Do not use assertions to mask invalid RTL behavior.
- A formal harness should record environmental assumptions explicitly.

## GPGPU Chiplet Guidance

For Phase A, directed tests plus assertions and scoreboards are preferred before a heavy full-UVM environment. UVM-style naming still helps future migration. Generated CBB assertions should be included through bind decks, not synthesis file lists.

## References

- Accellera UVM standard downloads.
- lowRISC DV Coding Style Guide.
- OpenTitan hardware methodology documentation.
