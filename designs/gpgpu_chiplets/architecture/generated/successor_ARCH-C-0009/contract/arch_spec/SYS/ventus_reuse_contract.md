---
title: "Ventus GPGPU Frozen Reuse Contract (rtl/gpgpu/** hard boundary)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md §3.1"
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §GPGPU RTL reuse and wrapper contract"
  - "designs/gpgpu_chiplets/idea/llm-workload-dram-ventus-fixed-profile.md §8, §9"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-021, SYS-031, SYS-070"
owning_sys_ids: [SYS-021, SYS-031, SYS-046, SYS-070]
owner_role: gpgpu_integration_owner
verification_method:
  - "frozen filelist digest check: rtl/gpgpu/filelist.f sha256 vs frozen baseline"
  - "forbidden-path scan: no edits to rtl/gpgpu/top/, rtl/gpgpu/pipeline/, rtl/gpgpu/cache/, rtl/gpgpu/scheduler/"
  - "parameter-override scan: parameters.scala values match frozen profile"
  - "Chisel-to-SystemVerilog regeneration: deterministic, one module per file, top=GPU"
  - "Verilator 5.050 full-top lint pass on 287-file filelist"
implementation_status: authoritative (frozen)
evidence_status: RTL-regression build verified per parameter annex §16
---

# Ventus GPGPU Frozen Reuse Contract

## 1. Frozen facts

| Fact | Value |
|---|---|
| RTL root | `designs/gpgpu_chiplets/rtl/gpgpu` (read-only black box) |
| Top module | `GPU` (located at `rtl/gpgpu/top/GPU.sv`) |
| Filelist | `rtl/gpgpu/filelist.f` (287 unique non-empty SystemVerilog source files; 287 source-level module declarations) |
| Source authority | `/home/s8/Babel/ventus-gpgpu/ventus/src/top/parameters.scala` @ commit `681172541a8a34ffb43c483a19c075acbc11a4eb` |
| SM instances | 2 (`SM_wrapper`, `SM_wrapper_1`) |
| Module count | 287 |
| Frozen profile | 2 SM, 1 cluster, 8 warps/SM, 32 threads/warp, single issue, FP32-oriented core |
| L1D/L1I per SM | 64 KiB each (256 sets × 2 ways × 32 words × 4 bytes) |
| LDS per SM | 128 KiB (1024 entries × 32 words × 4 bytes) |
| L2 total | 128 KiB (1 slice × 64 sets × 16 ways × 32 words × 4 bytes) |
| Cache line | 128 bytes (32 words × 4 bytes) |
| TensorCore dim | `Seq(4,8,4)` (32-thread) |
| MMU | disabled (`MMU_ENABLED=false`) |
| Build flavor | `rtl-regression` (SPIKE_OUTPUT=false, GVM_ENABLED=false, CTA_SCHE_CONFIG.DEBUG=false) |

## 2. Host command interface (decoupled)

`io_host_req_valid/ready/bits` ↔ `io_host_rsp_valid/ready/bits`. Fields in `io_host_req.bits`: workgroup id, wavefront count/size, start_pc, kernel_asid/asid, kernel_size_3d, VGPR/SGPR/LDS/PDS/GDS sizes and base addresses. Baseline freezes `kernel_asid`/`asid` to a single static context tag of 0; MMU disabled; no translation semantics (SYS-032).

## 3. Memory request/response interface (TL-like A/D)

| Channel | Fields | Width |
|---|---|---|
| `io_out_a_0_*` (request) | opcode, size, source, address, mask, data, param | data=1024, mask=128, source=16, address=32 |
| `io_out_d_0_*` (response) | opcode, size, source, data, param | data=1024, source=16 |

## 4. Status/perf interface

`io_inst_cnt_0[31:0]`, `io_inst_cnt_1[31:0]`, `io_cycle_cnt[19:0]` (input), `io_icache_invalidate` (input).

## 5. Allowed vs prohibited changes

| Category | Prohibited | Allowed (wrapper layer only) |
|---|---|---|
| GPGPU core | GPU top raw port semantics, SM/CTA/L1/L2/pipeline/FPU/TensorCore, 1024-bit TL-like A/D beat, source/address widths, host_req/rsp semantics | `gpgpu_subsystem_wrapper`, cmd/CSR field packer, AXI4-Lite CSR shell, TL→AXI4 adapter, source/ID scoreboard, reset/clock-gating shell, status/perf/debug exposure, top-level instance naming, filelist binding |
| Generated SV | manual edit of generated modules, lost elaboration warnings, top rename, bypass profile validation | deterministic Chisel→SV regeneration from parameters.scala; one module per file; functional subdirectory storage; manifest + filelist + log |
| DRAM blackbox | (separate; see dram_stack_controller_contract.md / dram_blackbox_model.md) | full refactor permitted within MEM1G_4H contract |

## 6. Reuse rule (SYS-021, SYS-031)

> Preserve raw port semantics and the frozen 2-SM/1-cluster/8-warp/32-thread cache/pipeline/FPU/TensorCore profile. Deterministic Chisel-to-SystemVerilog regeneration is authorized; architectural redesign, parameter override and manual mutation of generated modules are prohibited.

## 7. Known warnings / debt (do NOT close by editing core)

- R-ELAB-WIDTH: 26 Chisel/CIRCT dynamic-index width warnings (CTA allocator, operand collector, scoreboard, L1/L2 structures). Must be proven unreachable/benign per case or fixed in Chisel source; not hand-edited in generated SV.
- R-IVERILOG: Icarus 13.0 incompatible with CIRCT variable-index packed-array select (652 errors in 3 pipeline files). Current SV gate = Verilator 5.050; Icarus path logged only.
- Verilator full-top lint: PASS (287-file filelist, top=GPU, user `/home/s8/.local/bin/verilator` 5.050).

## 8. Evidence

implementation_status: authoritative (frozen). evidence_status: RTL-regression verified per parameter annex §16 (Chisel compile PASS, object init PASS, split-SV generation PASS, Verilator lint PASS). Not LLM-converter-ready, not kernel-complete, not performance-verified.
