---
title: "CBB Enterprise Wiki Expansion Plan 2026-07-09"
type: design-note
status: reviewed
source_links:
  - "local:doc/cadence_harness/cbb-enterprise-wiki-expansion-plan-2026-07-09.md"
  - "local:wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md"
  - "local:designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
topic_tags: [area/digital-ic-design, area/rtl, area/verification, concept/cbb, concept/agent-workflow]
confidence: high
created: 2026-07-09
updated: 2026-07-09
---

# CBB Enterprise Wiki Expansion Plan

## Objective

Expand `~/Babel/wiki/cbb` from a minimal primitive set into a reusable enterprise-grade design-reference layer for generated RTL wrappers, adapters, and verification harnesses in `designs/gpgpu_chiplets`.

The expansion is scoped to reusable common building blocks. It does not change GPGPU/DRAM core architecture, does not introduce new chiplet protocols, and does not create RTL.

## Existing State

Before this expansion, `wiki/cbb` contained only:

- `2ff-sync.md`
- `clock-gate.md`
- `sync-fifo.md`

Subdirectories for arbiters, clock-reset, FIFO/buffer, interconnect, memory, sync, and wrappers were present but empty except for `.gitkeep`.

## Design Need

The current architecture requires a local retrieval surface for:

- CDC and reset release patterns used around wrapper boundaries;
- valid-ready buffers and timing cuts for generated adapters;
- arbitration and fairness contracts for local muxes/routers;
- AXI-Lite CSR timing isolation;
- SRAM wrapper and ECC/parity integrity conventions;
- assertion/formal collateral expected from CBB reuse;
- parameter and interface style rules for generated RTL.

## Added/Updated Documents

Updated existing:

- `wiki/cbb/sync/2ff-sync.md`
- `wiki/cbb/clock-reset/clock-gate.md`
- `wiki/cbb/fifo-buffer/sync-fifo.md`

Added:

- `wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md`
- `wiki/cbb/governance/cbb-reuse-governance-and-selection-matrix.md`
- `wiki/cbb/clock-reset/reset-synchronizer-release-contract.md`
- `wiki/cbb/clock-reset/reset-domain-controller-sequencing-contract.md`
- `wiki/cbb/sync/pulse-toggle-synchronizer-contract.md`
- `wiki/cbb/sync/req-ack-handshake-cdc-contract.md`
- `wiki/cbb/fifo-buffer/async-fifo-gray-pointer-cdc-contract.md`
- `wiki/cbb/fifo-buffer/skid-buffer-valid-ready-contract.md`
- `wiki/cbb/fifo-buffer/stream-register-pipeline-cut-contract.md`
- `wiki/cbb/fifo-buffer/credit-counter-outstanding-scoreboard-contract.md`
- `wiki/cbb/arbiters/round-robin-arbiter-contract.md`
- `wiki/cbb/arbiters/fixed-priority-arbiter-contract.md`
- `wiki/cbb/interconnect/stream-mux-demux-router-contract.md`
- `wiki/cbb/interconnect/axi-lite-register-slice-decoupler-contract.md`
- `wiki/cbb/memory/sram-wrapper-1p-2p-byte-enable-contract.md`
- `wiki/cbb/memory/ecc-parity-syndrome-scrubber-contract.md`
- `wiki/cbb/wrappers/cbb-assertion-and-formal-harness-contract.md`
- `wiki/cbb/wrappers/cbb-parameterization-interface-style-contract.md`

## Source Strategy

Primary and high-quality references were selected from:

- Arm AMBA AXI documentation for valid-ready/AXI-Lite protocol behavior.
- Intel and AMD vendor documentation for synchronizer intent and metastability-aware flow annotation.
- OpenTitan/lowRISC documentation for primitive libraries, hardware methodology, reset/power management, SRAM controller, and reusable IP style.
- PULP `common_cells` as a mature open-source SystemVerilog CBB library reference.
- Clifford Cummings SNUG CDC/asynchronous FIFO papers for industrial CDC/FIFO methodology.
- Existing local project authority files under `designs/gpgpu_chiplets` and `wiki/protocols`.

## Acceptance Criteria

- All CBB wiki files contain harness-compatible frontmatter.
- Source registry contains local-note records for the new expansion documents.
- Knowledge catalog can be rebuilt.
- Search queries for CDC FIFO, valid-ready skid buffer, round-robin arbiter, AXI-Lite decoupler, SRAM ECC, and CBB assertions return the new documents.

## Known Gaps

- No RTL CBB implementation package has been generated yet.
- No local Cadence CDC/RDC waiver template has been added yet.
- No generated bind-file or formal harness generator exists yet.
- External standards/vendor docs are linked, not mirrored locally.
