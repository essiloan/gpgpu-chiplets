# Local Knowledge Taxonomy

Status: reviewed
Last updated: 2026-07-09
Scope: `cadence_harness` local learning mode.

## Wiki Roots

| Root | Purpose | Typical type |
|---|---|---|
| `wiki/cbb/` | Reusable common building blocks and interface signatures. | `cbb-note` |
| `wiki/protocols/` | Bus, serial, memory, and chiplet protocol notes. | `protocol-note` |
| `wiki/interfaces/` | Handshake, register, interrupt, clock/reset, and chiplet boundary contracts. | `interface-note` |
| `wiki/verification/` | Testbench, UVM, Verilator/C++ harness, SVA, coverage, formal, CDC/RDC, lint, scoreboard patterns. | `verification-pattern` |
| `wiki/synthesis/` | SDC, constraints, retiming, clock gating, and area/timing/power tradeoffs. | `synthesis-note` |
| `wiki/physical-design/` | Floorplan, pin placement, PDN, MMMC, CTS, route, extraction, STA, IR/power, signoff checklists. | `pd-pattern` |
| `wiki/pdk/asap7/` | ASAP7 local digest: cells, corners, LEF/LIB/QRC, decks, limitations. | `pdk-note` |
| `wiki/tools/cadence/` | Local Cadence tool usage notes, error patterns, and report interpretation. | `tool-note` |
| `wiki/design-patterns/` | GPGPU, chiplet, NoC, DMA, cache/memory, and AI accelerator patterns. | `design-pattern` |
| `wiki/codingstyle/` | SystemVerilog style, naming, reset/clock, synthesizable RTL, review checklists. | `coding-style` |
| `wiki/glossary/` | Controlled terms, acronyms, aliases. | `glossary` |
| `wiki/source-digests/` | Curated summaries of local sources. | `source-digest` |
| `wiki/lessons/` | Reusable lessons captured from pipeline runs — the write-back half of the learning loop (see `wiki/lessons/README.md`). Kinds: `reuse-promotion`, `pitfall`, `pattern`, `tool-recipe`; one subdir per stage (`architecture/`, `rtl/`, `verification/`, `synthesis/`, `pd/`). | `lesson-note` |

## Status Values

`raw`, `draft`, `reviewed`, `verified`, `superseded`, `deprecated`, `planned`.

## Confidence Values

`low`, `medium`, `high`.

## Flow Stage Tags

`idea`, `architecture`, `mas`, `rtl`, `verification`, `formal`, `cdc`, `synthesis`, `lec`, `physical-design`, `sta`, `power`, `physverify`, `gdsii`, `signoff`.

## Source Quality Values

`primary`, `high-quality-secondary`, `internal-derived`, `community`, `generated-cache`, `unknown`.

## Minimal Wiki Front Matter

```yaml
---
title: "Short searchable title"
type: protocol-note
status: draft
scope: "Babel/cadence_harness"
source_links:
  - "local:path-or-source-id"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl]
topic_tags: [area/digital-ic-design]
confidence: medium
---
```
