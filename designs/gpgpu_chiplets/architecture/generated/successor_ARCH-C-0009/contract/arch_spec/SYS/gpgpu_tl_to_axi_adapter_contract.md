---
title: "GPGPU TL-like→AXI4 Memory Adapter Contract (1024-bit, source-preserving)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "gpgpu_subsystem_wrapper_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §Baseline source/ID 与 transaction invariant"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-028, SYS-046, SYS-055"
owning_sys_ids: [SYS-028, SYS-046, SYS-055]
owner_role: gpgpu_integration_owner
verification_method:
  - "scoreboard assertions: source preserved; ID not reused before terminal response"
  - "random traffic + backpressure test"
  - "reset-with-outstanding test"
  - "combinational-loop lint: no input→output path through adapter"
implementation_status: authoritative
evidence_status: architecture-target
---

# GPGPU TL-like → AXI4 Memory Adapter Contract

Sub-component of M08 `gpgpu_subsystem_wrapper`. Translates `GPU.io_out_a_0_*` (request) / `io_out_d_0_*` (response) TL-like 1024-bit A/D traffic into AXI4 master traffic on the data fabric. Frozen-core raw ports are NEVER modified.

## 1. Port mapping (raw → AXI4)

| Raw GPU field | Width | AXI4 mapping |
|---|---|---|
| io_out_a_0.opcode | — | ARVALID/AWVALID (read/write dispatch); param/error mapping |
| io_out_a_0.size | — | ARSIZE/AWSIZE (fixed to 128-byte/2^7) |
| io_out_a_0.source[15:0] | 16 | scoreboard-allocated AXI ID[7:0] in `0x00..0x0F`; full 16-bit raw source retained in scoreboard |
| io_out_a_0.address[31:0] | 32 | static windowing: `gpgpu_mem_window_base[63:32]` concat → ARADDR/AWADDR[63:0] |
| io_out_a_0.mask[127:0] | 128 | WSTRB[127:0] directly (per-beat, partial-write support) |
| io_out_a_0.data[1023:0] | 1024 | WDATA[1023:0] (single beat per request) |
| io_out_a_0.param | — | sideband/error propagation to first-fault record |
| io_out_d_0.opcode | — | R/B response decode → raw response |
| io_out_d_0.source[15:0] | 16 | scoreboard lookup by AXI RID/BID → restore original 16-bit source |
| io_out_d_0.data[1023:0] | 1024 | RDATA[1023:0] |
| io_out_d_0.param | — | error/poison propagation |

## 2. Transfer policy (baseline; evidence-gated for changes)

- One accepted raw request → exactly one 128-byte AXI beat.
- ARLEN/AWLEN=0; WLAST=1 always.
- No write-combine, no read-modify-write, no burst aggregation, no cross-ID reorder.
- ID reuse forbidden before terminal `RVALID/RLAST` (reads) or `BVALID` (writes).
- Scoreboard full → ready=0 backpressure to raw core; must NOT drop or coalesce.

## 3. Source/ID remap (SYS-046)

- 16-entry scoreboard; each allocated entry stores: full 16-bit raw source, read/write type, size, error context.
- AXI ID = `0x00..0x0F`; one allocated ID ↔ one in-flight transaction.
- Truncation, aliasing, reuse-before-terminal = forbidden (fatal first-fault).

## 4. Error mapping

| Event | Response |
|---|---|
| unsupported opcode/size/alignment | deterministic raw error response; first-fault logged |
| decode error / aperture violation | raw error/poison; first-fault logged |
| AXI SLVERR | raw error response; first-fault logged |
| AXI DECERR | raw error response; first-fault logged |
| poison (from DRAM ECC uncorrectable) | propagate poison to raw core; mark result non-valid |

No silent drop is permitted.

## 5. Timing / pipeline budget (SYS-055)

- Boundary `WPB-01` (raw GPGPU → adapter input): project-owned skid/register; 1 cycle budget for request acceptance + source scoreboard allocation; frozen-core raw port must NOT be modified (see `wide_datapath_pipeline_budget.yaml`).
- No input-to-output combinational path (lint-enforced).
- Added register stages must be reflected in timeout, performance, reset, depth reports.

## 6. Reset/recovery

- Stop allocation → drain → timeout cancel/poison → clear table → re-open.
- Stale late response (reset_epoch mismatch) = fatal.

## 7. Evidence-gated future promotion (not baseline)

Burst aggregation, deeper outstanding, wider ID pool, cross-ID reorder — only if adapter occupancy / DRAM utilization trace proves 16-entry single-beat cannot meet P0/P1 KPI; requires new architecture/profile revision.
