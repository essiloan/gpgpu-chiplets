---
title: "Coding Style Enterprise Expansion Plan 2026-07-09"
type: design-note
status: reviewed
source_links:
  - "local:doc/cadence_harness/codingstyle-enterprise-expansion-plan-2026-07-09.md"
  - "local:wiki/codingstyle/source-digests/codingstyle-authoritative-source-map-2026-07-09.md"
topic_tags: [area/digital-ic-design, area/rtl, area/verification, concept/coding-style, concept/agent-workflow]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# Coding Style Enterprise Expansion Plan

## Objective

Reorganize `wiki/cbb`, `wiki/codingstyle`, and `wiki/protocols` root-level Markdown files into semantic subdirectories, then expand `wiki/codingstyle` into an enterprise-grade RTL/DV coding style knowledge surface.

## Migration Summary

Moved root-level Markdown files into semantic folders:

- CBB synchronization, FIFO/buffer, clock/reset, governance, and source digest subdirectories.
- Coding style SystemVerilog and Verilog subdirectories.
- Protocol bus and serial subdirectories.

## Added Coding Style Notes

- `wiki/codingstyle/source-digests/codingstyle-authoritative-source-map-2026-07-09.md`
- `wiki/codingstyle/systemverilog/systemverilog-1800-language-subset-for-rtl.md`
- `wiki/codingstyle/systemverilog/lowrisc-opentitan-rtl-style-contract.md`
- `wiki/codingstyle/systemverilog/dv-uvm-systemverilog-style-contract.md`
- `wiki/codingstyle/synthesizable-rtl/always-ff-comb-assignment-rules.md`
- `wiki/codingstyle/synthesizable-rtl/combinational-defaults-latch-avoidance.md`
- `wiki/codingstyle/reset-clock/reset-clock-cdc-rdc-coding-style.md`
- `wiki/codingstyle/naming/rtl-naming-port-suffix-and-package-conventions.md`
- `wiki/codingstyle/review-checklists/enterprise-rtl-code-review-checklist.md`
- `wiki/codingstyle/review-checklists/verible-lint-ci-gate.md`

## Source Strategy

Primary/high-quality sources:

- IEEE 1800 SystemVerilog standard entry.
- Accellera UVM standard portal.
- lowRISC Verilog and DV style guides.
- OpenTitan style guide and hardware methodology documentation.
- CHIPS Alliance Verible lint documentation.

Contextual sources:

- Existing Freescale HDL coding standard note.
- Existing SystemVerilog.io style guide note.

## Acceptance Criteria

- No root-level Markdown files remain directly under `wiki/cbb`, `wiki/codingstyle`, or `wiki/protocols`.
- Old path references are replaced with new semantic paths.
- `validate_wiki_frontmatter.py`, `validate_source_registry.py`, and catalog generation pass.
- Search queries for lowRISC/OpenTitan style, always_ff/always_comb, latch avoidance, reset/CDC coding, naming conventions, Verible lint, and UVM style return the new documents.
