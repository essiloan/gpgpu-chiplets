---
title: "Protocols Enterprise Source Map 2026-07-09"
type: source-digest
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets protocols wiki
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:wiki/protocols/chiplet/hipi-protocol.md"
  - "local:wiki/protocols/chiplet/hipi-courseware-evidence-and-gap-audit-2026-07-14.md"
  - "local-pdf:D:/obsidian-notes/Research/Chiplet/Lecture/HIPI协议与实现.pdf"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2646756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2656756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2666756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2676756E06397BE0A0A5991"
  - "url:https://std.samr.gov.cn/gb/search/gbDetailed?id=3CF02E88F2686756E06397BE0A0A5991"
  - "url:https://www.arm.com/architecture/system-architectures/amba/amba-specifications"
  - "url:https://developer.arm.com/documentation/ihi0022/latest/"
  - "url:https://www.uciexpress.org/specifications"
  - "url:https://www.computeexpresslink.org/spec-landing"
  - "url:https://pcisig.com/specifications"
  - "url:https://www.jedec.org/"
  - "url:https://docs.kernel.org/core-api/dma-api-howto.html"
  - "url:https://github.com/pulp-platform/axi"
  - "url:https://opentitan.org/book/hw/ip/tlul/"
source_quality: mixed-primary
last_verified: 2026-07-14
flow_stages: [architecture, mas, rtl, verification, physical-design]
topic_tags:
  - "area/chiplet"
  - "area/digital-ic-design"
  - "concept/protocol"
  - "concept/provenance"
  - "status/design-relevant"
confidence: high
created: 2026-07-09
updated: 2026-07-14
---

# Protocols Enterprise Source Map 2026-07-09

## Purpose

This source map tells agents which protocol references are authoritative for `wiki/protocols` and how those references may be used in `gpgpu_chiplets`. It is not a substitute for the full standards. It is a routing document for local learning, MAS extraction, RTL wrapper planning and verification evidence.

## Project Authority

| authority | role in this project | hard boundary |
|---|---|---|
| `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md` | Architecture authority for protocol selection. | HIPI-only external path, internal AXI fabric, software-managed non-coherent Phase A, frozen GPGPU and DRAM VIP cores. |
| `wiki/protocols/chiplet/hipi-protocol.md` | Local HIPI / GB/T 46280 agent reference derived from already uploaded project material. | Use for local architecture and verification planning; return to authorized standard PDFs for formal compliance claims. |
| `wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md` | Local AXI contract for the Phase A 2M x 3S fabric. | AXI is internal only; it does not imply coherency, CXL, CHI, PCIe or host cache snooping. |
| `wiki/protocols/memory/dram-stack-tsv-and-phase-a-vip-contract.md` | Boundary between Phase A DRAM AXI VIP and the product 3D DRAM/TSV target. | DRAM_AXI_VIP is not an HBM controller, HBM PHY, TSV PHY or JEDEC compliance artifact. |

## Source Tiers

| tier | sources | use |
|---|---|---|
| P0 local architecture | `idea/gpgpu-chiplets.md`, local interface/design-pattern wiki notes, frozen RTL tree boundaries. | Defines what this project is allowed to implement. |
| P1 primary protocol standards | Arm AMBA AXI/CHI, GB/T 46280 HIPI, JEDEC HBM public standard material, CXL/UCIe/PCI-SIG public specifications. | Defines vocabulary, compliance boundaries and non-adopted protocol exclusions. |
| P2 official implementation docs | Linux DMA API, OpenTitan TL-UL/UART docs, Cadence/Synopsys/Siemens verification IP pages. | Practical verification and software/RTL integration context. |
| P3 high-quality community/open hardware | PULP AXI, Chipyard TileLink docs, SiFive/CHIPS Alliance TileLink material. | Design patterns and cautionary references, not direct compliance authorities. |

## Adopted Protocol Set

| protocol family | adopted role | local profile |
|---|---|---|
| HIPI / GB/T 46280 | Only external host/chiplet D2D path. | Fixed Phase A profile with explicit traffic classes, lifecycle, error/status and management/debug gating. |
| AXI4 | Internal bulk fabric between GPGPU memory adapter, HIPI host ingress and DRAM VIP/controller wrapper. | Constrained local subset with fixed widths, bounded outstanding depth, deterministic error response and no coherency. |
| AXI4-Lite / CSR | Register, command, status, debug and control plane. | Single-beat CSR protocol with side-effect rules, WSTRB behavior and decode-error reporting. |
| Valid/ready streams | Local wrapper FIFOs, command/event streams and adapter staging. | Not a system protocol; must define payload, backpressure, reset and ordering per use. |
| UART/16550-style serial | Optional bring-up/debug console only. | Not a primary host ABI and not a replacement for HIPI management/debug access. |

## Non-Adopted Boundary References

| protocol | why it is still referenced | local rule |
|---|---|---|
| UCIe | Useful public chiplet stack, manageability and D2D vocabulary. | Not a fallback, future option or alternate D2D path unless the architecture authority is reopened. |
| CXL | Useful for host/device memory semantics and coherent attach vocabulary. | Phase A does not implement CXL.io, CXL.cache, CXL.mem, PASID/SVM or coherent host memory. |
| PCIe | Useful for common host I/O vocabulary and debug comparisons. | No PCIe endpoint, root complex, DMA model or MSI-X-style ABI is introduced. |
| AMBA CHI | Useful coherent interconnect contrast. | No CHI C2C, ACE, snoop filter, directory, coherent atomics or shared virtual memory in Phase A. |
| OCP BoW/AIB-class interfaces | Useful physical D2D context and open chiplet ecosystem references. | Not part of the selected HIPI-only implementation path. |

## Retrieval Gaps and Claim Control

- Public pages do not replace licensed or purchased standards. If exact field encodings, electrical limits, conformance language or certification claims matter, the owning standard document must be checked directly.
- HIPI source material is already staged locally in the server wiki. This expansion does not recreate the HIPI PDF corpus.
- JEDEC public announcements establish HBM as a standards family and release context; they do not provide enough detail for controller or PHY compliance.
- Vendor VIP pages show tool availability patterns. They do not prove local compliance unless an actual checker run and report is attached to the harness artifacts.

## HIPI Courseware Re-Audit 2026-07-14

The user-provided `HIPI协议与实现.pdf` was re-audited across all 100 physical PDF pages. Its SHA-256 is `521F85C7F0C5EDBAA52A189A532C7B09073804A60F3045F1F7934A3A34CFEC25`. The PDF has no verifiable author, issuing organization or formal version field, so it is classified as `internal-courseware`, not a primary standard.

| source family | authority after re-audit |
|---|---|
| GB/T 46280.1-.5-2025 official metadata/text | Current HIPI standard family authority; exact compliance still requires the formal text and clause/table references. |
| HIPI courseware protocol overview | Useful corroborating explanation for Packet, Flit and layer boundaries; not a substitute for P1-P5. |
| HIPI courseware Controller/Credit/UDI/768-bit content | Implementation-profile input only. |
| HIPI courseware Logic PHY/PI/DCDL/PAM3/Debug/timing content | Engineering background and candidate architecture, with explicit claim controls. |
| Project `idea` and MAS | Authority for HIPI-only Phase A, NRZ, internal AXI, no fallback and frozen core boundaries. |

Key controls introduced by the audit:

- `6 x 128 bit` is six payload slices, not six complete Header+Payload+Tail Flits.
- Dual Credit and `credit_ret/credit_init` are not asserted as mandatory HIPI ports.
- Logic PHY PRBS/Data Check is separated from Link Layer Flit CRC/ECC.
- PAM3/PAM4, 10/50 ms training, BER, DFT coverage and timing closure values remain non-normative examples.
- Digital trace cannot be used as analog eye/BER compliance evidence.
- Courseware UVM guidance does not replace the project Verilator+C++ verification path.

The official platform also lists a 3D PHY Part 6 plan and chiplet compatibility/DFT/test-file plans. They are watchlist sources only until published and adopted by project architecture.

## Agent Routing

When answering protocol questions:

1. Start with the project authority and adopted protocol set.
2. Use primary standards only for vocabulary and compliance boundaries.
3. Use local wiki contracts for actual Phase A MAS/RTL/verification planning.
4. Mark any UCIe/CXL/PCIe/CHI/BoW reference as non-adopted context.
5. Preserve uncertainty when exact standard clauses or licensed PDFs were not rechecked in the current task.
