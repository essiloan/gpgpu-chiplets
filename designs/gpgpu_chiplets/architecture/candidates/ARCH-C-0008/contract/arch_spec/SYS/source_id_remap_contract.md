---
title: "Source ID Remap Contract (16-entry scoreboard; raw source preserved)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "gpgpu_tl_to_axi_adapter_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/gpgpu-chiplets.md §5.2"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-046"
owning_sys_ids: [SYS-046, SYS-051]
owner_role: gpgpu_integration_owner
verification_method:
  - "scoreboard assertion: raw source preserved across full transaction lifetime"
  - "random source/backpressure test"
  - "reset-with-outstanding test"
  - "ID-reuse-before-terminal negative test"
implementation_status: authoritative
evidence_status: architecture-target
---

# Source ID Remap Contract

The frozen `GPU` exposes `source[15:0]` (16-bit) on its TL-like A/D ports. The downstream AXI4 data fabric uses `ID_WIDTH=8`. Direct truncation would lose information and break response routing. Baseline uses a 16-entry remap scoreboard.

## 1. ID allocation pools (SYS-046, SYS-047)

| Master | AXI IDs | Outstanding budget |
|---|---|---|
| GPGPU memory adapter (M08) | `0x00..0x0F` | 16 |
| HIPI bulk adapter (M11) | `0x10..0x17` | 8 |
| Illegal / unused | `0x18..0xFF` | 0 (any occurrence = fatal first-fault) |
| Total fabric budget | `0x00..0x17` | 24 |

## 2. Scoreboard semantics

- 16-entry table inside M08 `gpgpu_subsystem_wrapper`.
- Each entry stores: full 16-bit raw `source`, read/write type, size, error context, reset_epoch.
- Allocate on accepted raw request → assign one AXI ID in `0x00..0x0F` not currently in flight.
- On terminal response (`RVALID/RLAST` for reads, `BVALID` for writes) → deallocate entry, restore raw source to raw response channel.
- Full table → ready=0 backpressure; never coalesce, drop, or truncate.

## 3. Invariants (SYS-046)

- `source[15:0]` preserved end-to-end through the scoreboard.
- AXI ID not reused before terminal response.
- No truncation, no aliasing.
- Per-allocated-ID ordering: at most one transaction per ID in flight.

## 4. Failure handling

- Unexpected/stale RID/BID (no live entry) → fatal first-fault; data-plane block new requests.
- Reset_epoch mismatch on late response → fatal (stale response after reset).

## 5. Verification

- Assertions: `source_in == source_out` for every transaction pair.
- Random source + random backpressure directed test.
- Reset-with-outstanding: outstanding transactions at reset; post-reset late responses detected as stale/fatal.
- Saturation: 16-entry full → backpressure observed; no drop.

## 6. Future promotion (evidence-gated; not baseline)

Wider ID pool, deeper outstanding, cross-ID reorder — only if P0/P1 KPI bottleneck evidence traces to scoreboard occupancy; requires new architecture/profile revision.
