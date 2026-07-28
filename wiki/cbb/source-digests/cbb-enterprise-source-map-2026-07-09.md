---
title: CBB Enterprise Source Map 2026-07-09
type: source-digest
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/cbb/source-digests/cbb-enterprise-source-map-2026-07-09.md"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://opentitan.org/book/"
  - "url:https://github.com/pulp-platform/common_cells"
  - "url:https://docs.amd.com/r/en-US/ug912-vivado-properties/ASYNC_REG"
  - "url:https://docs.altera.com/r/docs/683323/18.1/intel-quartus-prime-standard-edition-user-guide-design-recommendations/metastability-analysis-in-the-intel-quartus-prime-software"
  - "url:https://www.sunburst-design.com/papers/CummingsSNUG2002SJ_FIFO1.pdf"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, rtl, verification]
topic_tags:
  - "area/digital-ic-design"
  - "area/rtl"
  - "area/verification"
  - "concept/cbb"
  - "concept/provenance"
confidence: high
---

# CBB Enterprise Source Map

## Purpose

This source map records the external and local evidence used to expand `wiki/cbb/**` from a small primitive list into an enterprise-style reusable RTL common-building-block library. It is not a substitute for the original specifications or source repositories. It is a routing layer for local harness retrieval.

## Evidence Classes

| class | sources | use in CBB wiki |
|---|---|---|
| Protocol primary | Arm AMBA AXI/AXI4-Lite specification family | Valid/ready rules, channel decoupling, register-slice expectations, AXI-Lite adapter constraints. |
| Vendor primary | Intel Quartus metastability guidance; AMD Vivado `ASYNC_REG` property | Synchronizer-chain intent, metastability reasoning, synthesis/P&R preservation attributes. |
| Open silicon project | OpenTitan hardware primitives, comportability, methodology, register/tooling docs | Primitive wrappers, reset/clock/interface discipline, reusable IP documentation and verification culture. |
| Open hardware library | PULP `common_cells` | Practical SystemVerilog CBB implementations for stream registers, arbiters, CDC helpers, FIFOs, counters, and mux/demux cells. |
| Industrial technical notes | Clifford Cummings SNUG CDC/FIFO papers | Gray-pointer asynchronous FIFO, CDC taxonomy, and classic full/empty derivation guidance. |
| Local project authority | `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md`; existing HIPI/Ventus/AXI wiki entries | Keeps CBB recommendations within the Phase A constraints: one frozen GPGPU, HIPI-only D2D, AXI-based internal fabric, non-coherent software-managed memory. |

## Inclusion Criteria

- The source must be official, maintained open-source RTL, vendor documentation, a known industrial methodology paper, or a local project authority file.
- A source can guide a CBB only if its applicability boundary is clear. Example: FPGA vendor attributes can guide intent annotation but cannot define final ASAP7 physical signoff by themselves.
- Community/open-source RTL is used as implementation evidence and pattern inventory, not as proof that a block is automatically correct for this project.
- Marketing-only material is excluded from design contracts unless it points to a primary technical document.

## CBB Coverage Targets

| area | required local wiki coverage |
|---|---|
| CDC and reset | 2FF, reset synchronizer, pulse/toggle sync, request/ack handshake, async FIFO with Gray pointers. |
| Elastic buffering | sync FIFO, skid buffer, stream register, pipeline cut, credit/outstanding counter. |
| Arbitration | fixed-priority arbiter, round-robin arbiter, fairness and starvation assumptions. |
| Interconnect glue | valid-ready mux/demux/router, AXI-Lite register slice/decoupler, channel independence notes. |
| Memory | SRAM wrapper conventions, 1P/2P access rules, byte-enable semantics, ECC/parity/scrubbing. |
| Wrappers and verification | parameter style, interface naming, assertion harness, formal/lint/CDC deliverables. |

## Source Evaluation Notes

- Arm AMBA AXI is authoritative for AXI channel handshakes and channel-level protocol constraints. The public developer documentation may require account access for complete PDFs; cite exact local copies if later imported.
- Intel and AMD documentation are authoritative for their FPGA flows and useful for synchronizer intent, but ASIC flow mapping still needs Cadence/ASAP7 SDC and library-specific confirmation.
- OpenTitan is valuable because it is a documented open silicon project with primitive wrappers and design methodology. Its exact primitives should not be copied blindly unless license and integration checks are complete.
- PULP `common_cells` is useful for reusable SV CBB patterns. Treat it as implementation reference and testbench inspiration, not as a project source of truth.
- Cummings SNUG papers are widely used industrial references for asynchronous FIFO and CDC patterns. They should be cross-checked with local CDC tools and project SDC.

## Local Harness Usage

Agents should query this source map before designing or reviewing CBBs:

```bash
bb-search-knowledge --query "CBB source map CDC FIFO arbiter valid ready"
```

For design implementation, this source map should route the agent to the concrete CBB contract note first, then to the upstream source if a detail is ambiguous.

## Open Gaps

- No project-local Cadence CDC/RDC waiver template has been promoted into `wiki/cbb` yet.
- No formal proof collateral for these CBB contracts has been checked into `designs/gpgpu_chiplets` yet.
- No local mirror of complete AXI or vendor manuals is recorded in this source map; links are external references only.
