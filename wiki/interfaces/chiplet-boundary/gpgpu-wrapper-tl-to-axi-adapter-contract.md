---
title: GPGPU Wrapper TL-like to AXI Adapter Contract
type: interface-note
status: reviewed
scope: Babel/cadence_harness gpgpu_chiplets wrapper boundary
source_links:
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/rtl/gpgpu/filelist.f"
  - "https://chipyard.readthedocs.io/en/latest/TileLink-Diplomacy-Reference/"
  - "https://sifive.cdn.prismic.io/sifive/928d6a82-77a9-4291-8b60-5e815429b1ab_tilelink_spec_1.9.3.pdf"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [architecture, mas, rtl, verification]
topic_tags:
  - "area/chiplet"
  - "area/rtl"
  - "concept/gpgpu"
  - "concept/interface-contract"
  - "status/design-relevant"
confidence: high
---

# GPGPU Wrapper TL-like to AXI Adapter Contract

## Purpose

This note defines the allowed wrapper boundary around the frozen `rtl/gpgpu` tree. The local RTL top is treated as a raw `GPU` IP, not as a native AXI subsystem. The wrapper may translate command, memory, status and debug interfaces; it must not rewrite the compute core.

## Frozen Facts

From `designs/gpgpu_chiplets/idea/gpgpu-chiplets.md` and local RTL inventory:

- The compute block is exactly one GPGPU subsystem.
- `rtl/gpgpu` is a frozen IP tree and includes hundreds of generated/split SystemVerilog files.
- Raw `GPU` exposes host request/response and TL-like A/D memory traffic.
- Memory data width is 1024 bit, byte mask is 128 bit, source ID is 16 bit, and raw address is 32 bit.
- Allowed modifications are wrapper, adapter, top-level connectivity, CSR/debug/status, reset/clock shell and verification harness.

TileLink/Chipyard/SiFive material is only background for interpreting A/D channel patterns. The exact local `GPU` ports remain authoritative.

## Wrapper Structure

```text
gpgpu_subsystem_wrapper
  gpgpu_cmd_csr_adapter
    AXI4-Lite or CSR command descriptor
    -> GPU.io_host_req
    GPU.io_host_rsp -> completion/fault
  gpgpu_tl_to_axi_mem_adapter
    GPU.io_out_a_0 -> AXI4 AW/W or AR
    AXI4 B/R -> GPU.io_out_d_0
  gpgpu_status_perf_adapter
    inst/cycle counters, icache invalidate, watchdog/drain
  frozen GPU instance
```

## Adapter Requirements

| Requirement | Rule | Check |
|---|---|---|
| Source/ID preservation | Every raw source ID must map to a live AXI ID or scoreboard entry until response. | No response without outstanding request; no double allocation. |
| Beat width | Preserve 1024-bit beats in Phase A unless a separately reviewed width adapter is introduced. | Static width assertion. |
| Byte mask | Translate 128-bit mask to AXI strobe without losing partial write semantics. | Masked write/readback tests. |
| Ordering | Per-source/per-ID ordering must be deterministic. Do not add aggressive cross-ID reordering in Phase A. | Scoreboard ordering property. |
| Error mapping | AXI DECERR/SLVERR must generate fault/poison/status visible to host/debug. | Fault injection. |
| Backpressure | valid/ready on both sides must not create combinational loops. | Lint, formal ready/valid stability assertions. |
| Reset | Outstanding requests must be drained, poisoned, or canceled by explicit policy. | Reset-during-outstanding tests. |

## Command Descriptor Boundary

Host/HIPI must not directly drive raw host_req wires. Use one packed launch descriptor in Phase A:

```text
wg_id
num_wf
wf_size
start_pc
kernel_asid
kernel_size_3d_0/1/2
csr_knl
vgpr_size_total
sgpr_size_total
lds_size_total
vgpr_size_per_wf
sgpr_size_per_wf
pds_size_per_wf
pds_baseaddr
gds_baseaddr
gds_size_total
asid
```

Phase A operations should be limited to `SUBMIT_ONE_KERNEL`, `POLL_COMPLETION`, `READ_FAULT`, `RESET_OR_DRAIN`, and `ICACHE_INVALIDATE`.

## Banned Changes

- Do not modify SM array, CTA scheduler, L1/L2 cache, pipeline, FPU/TensorCore, SRAM templates or generated Chisel helper modules.
- Do not override raw `GPU` port semantics to make integration easier.
- Do not introduce a new AXI-native GPGPU core unless it is only an external wrapper.
- Do not add full IOMMU, PASID or coherent atomics in Phase A.

## Search Terms

`gpgpu_subsystem_wrapper`, `TL-like A channel`, `D channel`, `source ID`, `AXI adapter`, `host_req`, `completion queue`, `filelist checksum`.

