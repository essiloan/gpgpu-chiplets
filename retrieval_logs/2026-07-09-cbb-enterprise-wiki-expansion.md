---
title: "Retrieval Log: CBB Enterprise Wiki Expansion"
type: reading-log
status: reviewed
source_links:
  - "local:retrieval_logs/2026-07-09-cbb-enterprise-wiki-expansion.md"
  - "local:wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md"
topic_tags: [area/digital-ic-design, area/rtl, area/verification, concept/cbb, concept/retrieval-log]
confidence: high
date_read: 2026-07-09
---

# Retrieval Log: CBB Enterprise Wiki Expansion

```yaml
retrieval_log:
  task: "Expand ~/Babel/wiki/cbb with enterprise-grade reusable RTL common-building-block design notes."
  date: "2026-07-09"
  local_existing_notes_checked:
    - "wiki/cbb/sync/2ff-sync.md"
    - "wiki/cbb/clock-reset/clock-gate.md"
    - "wiki/cbb/fifo-buffer/sync-fifo.md"
    - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
    - "wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md"
    - "wiki/design-patterns/chiplet/power-management-clock-reset-architecture.md"
    - "wiki/design-patterns/chiplet/enterprise-ras-telemetry-observability-architecture.md"
  web_queries:
    - "OpenTitan prim_fifo_sync prim_fifo_async prim_flop_2sync documentation"
    - "PULP common_cells cdc_fifo_gray rr_arb_tree stream_register documentation"
    - "Cliff Cummings asynchronous FIFO design SNUG 2002 PDF gray code"
    - "Cliff Cummings clock domain crossing CDC design verification techniques paper SystemVerilog"
    - "Intel Quartus metastability synchronizers design recommendations HDL attributes async_reg"
    - "AMD Vivado Design Suite ASYNC_REG synchronizer documentation"
    - "Arm AMBA AXI protocol specification valid ready handshake"
    - "OpenTitan SRAM controller ECC primitive documentation"
  sources_checked:
    - title: "Arm AMBA AXI and ACE Protocol Specification / public developer documentation"
      type: "standard/specification"
      status: "used"
      reason: "Protocol authority for AXI/AXI-Lite channel valid-ready semantics."
    - title: "Intel Quartus metastability analysis documentation"
      type: "vendor manual"
      status: "used"
      reason: "Vendor primary source for synchronizer-chain/metastability flow reasoning."
    - title: "AMD Vivado ASYNC_REG property documentation"
      type: "vendor manual"
      status: "used"
      reason: "Vendor primary source for synchronizer-register preservation intent."
    - title: "OpenTitan hardware primitives and methodology documentation"
      type: "open silicon project documentation"
      status: "used"
      reason: "Reusable IP primitive, reset/clock, style, SRAM, and verification methodology reference."
    - title: "PULP common_cells repository"
      type: "open hardware repository"
      status: "used"
      reason: "Community implementation reference for arbiters, stream registers, CDC helpers, and FIFOs."
    - title: "Cummings SNUG asynchronous FIFO and CDC papers"
      type: "industry technical paper"
      status: "used"
      reason: "Classic industrial methodology source for Gray-pointer async FIFO and CDC design patterns."
    - title: "Cadence/Siemens/Synopsys CDC product pages"
      type: "vendor product documentation"
      status: "background"
      reason: "Useful context for CDC/RDC signoff existence, but not used as sole design evidence due product-page level detail."
  rejected_or_deferred:
    - title: "Informal blog posts about skid buffers or arbiters"
      reason: "Potentially useful implementation hints, but not needed because stronger protocol/spec/open-RTL references were available."
    - title: "Full standards PDFs behind access controls"
      reason: "Not mirrored into local wiki; external public URLs are recorded and should be replaced by local controlled copies if needed."
  gaps:
    - "Project-local CDC/RDC waiver templates are still missing."
    - "No CBB RTL package or bind-file generator has been implemented."
    - "Exact Cadence Genus/Innovus treatment of synchronizer/ICG attributes must be validated in flow when RTL exists."
```

## Resulting Local Notes

The expansion produced a CBB source map, CBB reuse governance note, and contract notes for CDC/reset, valid-ready buffering, arbitration, interconnect glue, SRAM/ECC, and CBB verification/style.
