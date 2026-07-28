---
title: "Retrieval Log: Protocols Enterprise Expansion 2026-07-09"
type: reading-log
status: reviewed
source_link: "wiki/protocols/source-digests/protocols-enterprise-source-map-2026-07-09.md"
date_read: 2026-07-09
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/protocol"
  - "concept/retrieval-log"
confidence: high
---

# Retrieval Log: Protocols Enterprise Expansion 2026-07-09

## Task

Enrich `wiki/protocols` with authoritative, professional and detailed protocol architecture references for `gpgpu_chiplets`, without drifting existing content.

## Existing Notes Checked

- `wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md`
- `wiki/protocols/bus/axi4-lite.md`
- `wiki/protocols/chiplet/hipi-protocol.md`
- `wiki/protocols/memory/dram-stack-tsv-and-phase-a-vip-contract.md`
- `wiki/protocols/serial/uart.md`
- Related interface/design-pattern notes for AXI, HIPI endpoint, non-coherent DMA, register map, security and RAS.

## Queries

- `Arm AMBA AXI AXI4 AXI4-Lite protocol specification IHI0022 latest official`
- `Arm AMBA CHI Architecture Specification IHI0050 official documentation`
- `GB/T 46280.1-2025 芯粒互联接口规范 全国标准信息公共服务平台`
- `UCIe Consortium specifications official UCIe specification`
- `Compute Express Link CXL Specification official CXL Consortium`
- `PCI-SIG PCI Express specifications official`
- `Open Compute Project Bunch of Wires specification chiplet official`
- `JEDEC HBM4 JESD270-4 standard release official`
- `Linux kernel DMA API HOWTO non coherent DMA official`
- `pulp-platform axi GitHub SystemVerilog AXI crossbar documentation`
- `OpenTitan TL-UL Comportability Specification official`
- `OpenTitan UART hardware interface documentation`
- `TI PC16550D UART datasheet official PDF`
- `Cadence Verification IP AMBA AXI official datasheet`
- `Synopsys VC Verification IP AMBA AXI official`
- `Siemens Questa Verification IP AMBA AXI official`

## Sources Used

| source | type | status | reason |
|---|---|---|---|
| Project `idea/gpgpu-chiplets.md` | internal architecture authority | used | Freezes HIPI-only, AXI internal, non-coherent Phase A and frozen core boundaries. |
| Local HIPI protocol note | internal extracted standard/lecture note | used | Existing server-side HIPI knowledge base; no need to recreate PDF corpus. |
| Arm AMBA AXI/ACE and CHI pages | primary vendor specification family | used | AXI/AXI-Lite/CHI vocabulary and boundary control. |
| GB/T 46280 public standard metadata | primary standards metadata | used | HIPI standard family status and authority pointer. |
| UCIe/CXL/PCI-SIG/OCP public pages | primary/consortium references | used as boundary | Useful for non-adopted protocol comparison and exclusions. |
| JEDEC HBM public materials | primary standards organization | used as boundary | HBM/stacked-memory source family and claim control. |
| Linux kernel DMA API docs | official project documentation | used | Non-coherent DMA/address/ownership terminology. |
| PULP AXI, OpenTitan TL-UL/UART, Chipyard/TileLink | high-quality community/open hardware docs | used | Practical open RTL/documentation patterns; not local compliance authorities. |
| Cadence/Synopsys/Siemens VIP pages | vendor tool references | used | Evidence gate vocabulary for protocol checking. |

## Gaps

- Exact HIPI clause-level references require re-checking the authorized PDF standard texts.
- Exact JEDEC HBM controller/PHY fields are not public enough for implementation detail and were intentionally not inferred.
- No RTL protocol checker was run in this task; verification documents define evidence requirements only.
- No PRD/arch_spec/MAS regeneration was performed in this task.

