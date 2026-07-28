---
title: "Memory Subsystem Contract (non-coherent device-local; hierarchy + ownership + firewall)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/03-memory-and-dram-architecture.md §Memory subsystem, §Coherency decision, §Address model"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-006, SYS-007, SYS-008, SYS-009, SYS-010, SYS-024, SYS-029, SYS-030, SYS-031, SYS-032"
owning_sys_ids: [SYS-006, SYS-007, SYS-008, SYS-009, SYS-010, SYS-024, SYS-029, SYS-030, SYS-031, SYS-032]
owner_role: memory_architect
verification_method:
  - "architecture gate: non-coherent, software-managed, static aperture"
  - "driver tests + ownership/fence litmus tests"
  - "generated address-map equality across RTL/header/RAL/doc"
  - "negative aperture/boundary tests"
  - "fault injection + status-log validation"
implementation_status: authoritative
evidence_status: architecture-target
---

# Memory Subsystem Contract

## 1. Hierarchy

| Level | Location | Purpose | Notes |
|---|---|---|---|
| Register file / local buffer | compute tile | intra-op reuse | compiler/runtime knows capacity, bank conflict, barrier |
| L1 / shared / scratchpad | compute tile (frozen GPGPU) | tile-local reuse | ECC/parity, banking, warp arbitration; frozen |
| L2 / SLC slice | GPGPU subsystem | tile-miss aggregation | 128 KiB total; frozen |
| AXI4 data fabric | logic die | GPGPU/HIPI bulk → DRAM | 2M×1S, 1024-bit, 24-entry OS budget |
| AXI4-Lite control fabric | logic die | host/JTAG control → GPGPU CSR + system CSR | 1M×2S, 32-bit, independent of DRAM backpressure |
| DRAM controller | logic die | AXI slave → wide-TSV native | scheduling/refresh/ECC/scrub/repair/QoS |
| 3D stacked DRAM | above logic die | 1 GiB backing store | weights + KV + activation; not direct HIPI/AXI |

## 2. Coherency decision (SYS-006, SYS-007, SYS-008)

- Software-managed non-coherent GPGPU accelerator memory.
- Host interaction via HIPI on fixed apertures; explicit fence.
- CPU cache maintenance is external driver/runtime responsibility (pinned/non-cacheable host buffer).
- Static address firewall: reset-default-deny; opened only after compatibility + policy.
- Atomics: only frozen GPGPU internal; no fabric-local or cross-host coherent atomics.
- NO I/O coherency, snoop, directory, host cache home, shared page table, full IOMMU/PASID/SVM.

## 3. Address model (SYS-008, SYS-032)

- 64-bit system PA generated from single source (`ID/address_map.yaml`).
- 32-bit GPU DPA via `gpgpu_mem_window_base[63:32] + GPU_addr[31:0]` (1-4 static windows).
- Default-deny reserved regions.
- NO IOVA / page-table translation.

## 4. Transaction metadata (SYS-005)

Every cross-D2D transaction carries or maps to: `requester_id`, `context_tag` (=0/static), `order_domain`, `qos_class`, `security_attr`, `poison`/`error`.

## 5. Static access matrix (SYS-009)

See `dual_axi_fabric_contract.md §5`. All regions non-overlapping; decode priority cannot mask overlap.

## 6. ECC/scrub/poison/repair (SYS-010)

- ECC: SECDED per 128-bit slice; 9 check bits/slice; 72 check bits/1024-bit payload.
- Scrub: idle-priority background; shared first-fault taxonomy.
- Poison: uncorrectable → error/poison; cannot become valid inference output.
- Repair: 2 spare rows/bank; 1 modeled spare TSV path/slice; BIRA→BISR at init; modeled only (no fuse/NVM).

## 7. Memory stack geometry (SYS-024, SYS-030)

See `dram_stack_geometry_and_address_map.yaml`. Frozen: 1 stack, 1 base/interface (no user capacity), 4 × 256 MiB data dies, 64 banks, 1024-bit TSV payload, 1 GiB.

## 8. Test architecture (SYS-014)

See `multidie_test_access_and_tsv_bist.md`. Address uniqueness, walking 1/0, checkerboard, March-C, per-layer/per-bank coverage, byte-mask, row-hit/miss, refresh collision, ECC injection, scrub, spare-row remap, TSV slice walking, base-die loopback, reset-with-outstanding.

## 9. Synthesis boundary (SYS-063)

Only logic-die `dram_stack_controller` + digital ECC/RAS/DFT shells enter ASAP7 synthesis/P&R. Storage arrays + base/data-die physical behavior + TSV/package models are blackboxes excluded from area/timing closure.
