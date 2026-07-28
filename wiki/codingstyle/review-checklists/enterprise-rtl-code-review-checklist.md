---
title: Enterprise RTL Code Review Checklist
type: coding-style
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/review-checklists/enterprise-rtl-code-review-checklist.md"
  - "url:https://opentitan.org/book/doc/contributing/hw/methodology.html"
  - "url:https://github.com/lowRISC/style-guides/blob/master/VerilogCodingStyle.md"
  - "url:https://chipsalliance.github.io/verible/verilog_lint.html"
  - "local:wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages:
  - "rtl"
  - "verification"
  - "formal"
  - "cdc"
  - "synthesis"
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "area/verification"
  - "concept/code-review"
  - "concept/signoff"
confidence: high
---

# Enterprise RTL Code Review Checklist

## Purpose

This checklist defines the minimum manual review surface before generated or handwritten wrapper RTL moves into lint, CDC/RDC, simulation, formal, and synthesis gates.

## Architecture Traceability

- Module purpose matches PRD/arch_spec/MAS.
- Top module, clocks, resets, interfaces, address map, register map, and interrupt/error signals match MAS.
- No banned Phase A features are introduced.
- Frozen GPGPU/DRAM core behavior is not modified.

## Interface and Protocol

- Ports use local suffix conventions.
- Valid-ready data is stable under backpressure.
- AXI/AXI-Lite channels preserve independent handshake rules.
- FIFOs define overflow, underflow, latency, and clear/reset behavior.
- Arbiters define fairness or starvation assumptions.
- Error responses are explicit and testable.

## RTL Structure

- No implicit nets.
- `always_ff`/`always_comb` used correctly.
- No unintended latches.
- All widths and casts are intentional.
- Parameters have legal ranges.
- Derived widths are localparams.
- No simulation-only constructs in synthesis file lists.

## Reset Clock CDC RDC

- Reset polarity and domain are visible.
- Reset release uses reset synchronizer where needed.
- CDC crossings use CBB patterns.
- Multi-bit CDC is not implemented as per-bit 2FF.
- Clock gating uses approved CBB or clock-enable style.
- CDC/RDC waiver intent is narrow and named.

## Verification Hooks

- Assertions cover protocol safety, reset safety, overflow/underflow, one-hot grants, and data stability where applicable.
- Testbench plan includes normal, boundary, reset, backpressure, and error cases.
- Coverage points map to requirements or CBB contracts.
- Formal assumptions are separated from guarantees.

## Tool Handoff

- File list is complete and deterministic.
- Lint waiver file is local, justified, and reviewed.
- CDC/RDC intent file is updated.
- SVA bind deck is included only in verification/formal runs.
- Synthesis constraints reflect generated/gated clocks and false paths.

## Review Outcome Labels

| label | meaning |
|---|---|
| pass | Ready for automated gates. |
| pass-with-waivers | Ready only if named waivers are approved. |
| block | Must fix before automated gates. |
| defer | Issue is real but outside current phase; create tracked follow-up. |
