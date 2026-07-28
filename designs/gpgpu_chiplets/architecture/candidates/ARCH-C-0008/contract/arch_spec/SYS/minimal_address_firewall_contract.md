---
title: "Minimal Address Firewall Contract (default-deny; 1-4 static windows; no IOMMU)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-12
revision: "arch-v3-g3-round-c1-2026-07-12-fatal-cause-enum-mapping"
parent_authority: "memory_ownership_and_firewall_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/03-memory-and-dram-architecture.md §Address model"
  - "designs/gpgpu_chiplets/idea/01-product-scope-and-compute-architecture.md §Memory/I/O subsystem 规范"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-008, SYS-009, SYS-032"
owning_sys_ids: [SYS-008, SYS-009, SYS-032]
owner_role: security_owner
verification_method:
  - "address-map generation equality across RTL/header/RAL/doc"
  - "address-alias scan"
  - "negative aperture/boundary tests"
  - "static access matrix enforcement assertions"
implementation_status: authoritative
evidence_status: architecture-target
---

# Minimal Address Firewall Contract

## 1. Policy (SYS-008, SYS-009)

- Reset-default-DENY.
- Opened only after compatibility + modeled host policy pass.
- Static apertures only (1-4 fixed windows); no dynamic remapping.
- NO IOVA / page-table / ASID / PASID / IOTLB translation (SYS-032).
- All regions non-overlapping; decode priority MUST NOT mask overlap.
- Firewall does NOT depend on software correctness to be safe.

## 2. Static access matrix (SYS-009)

| Initiator | DRAM aperture | GPGPU command CSR | System CSR/debug | Reserved/unknown |
|---|---|---|---|---|
| GPGPU memory adapter | R/W within `gpgpu_mem_window` | deny | deny | deterministic error/poison |
| HIPI bulk adapter | R/W in lifecycle-allowed host aperture only | deny | deny | AXI DECERR + first-fault |
| HIPI control / authorized JTAG mux | deny | R/W by lifecycle | R/W by lifecycle/debug | AXI-Lite DECERR + audit |
| Local system controller | direct local control signals | direct ownership | direct ownership | n/a |

## 3. Address windows (from ID/address_map.yaml)

| Window | System PA base | Size | Initiator | Notes |
|---|---|---|---|---|
| DRAM aperture | 0x0000_0000_0000_0000 | 1 GiB (0x0..0x3FFF_FFFF DPA) | GPGPU + HIPI bulk | static; GPGPU via `gpgpu_mem_window_base`; HIPI lifecycle-allowed sub-aperture |
| GPGPU command CSR | (per `address_map.yaml` MMIO region) | (per RDL) | HIPI control / authorized JTAG | AXI-Lite only |
| System CSR/debug | (per `address_map.yaml` MMIO region) | (per RDL) | HIPI control / authorized JTAG | AXI-Lite only |
| Debug | (per `address_map.yaml` MMIO region) | (per RDL) | JTAG DBG_ACCESS (DEV only) | lifecycle-gated |
| Reserved/unknown | all other | n/a | none | deterministic DECERR + first-fault |

## 4. GPGPU DPA → system PA mapping (SYS-032)

- 32-bit GPU DPA via static `gpgpu_mem_window_base[63:32] + GPU_addr[31:0]`.
- Baseline: single static window (`gpgpu_mem_window_base = 0x0000_0000`).
- Optional: up to 4 static windows (evidence-gated).

## 5. Host aperture sub-policy (SYS-009, SYS-048)

- HIPI bulk may only access the lifecycle-allowed host aperture (subset of DRAM).
- DEVICE_OWNED regions reject HIPI bulk R/W (fail closed).
- Aperture opens only in OPERATIONAL state after compatibility + policy.

## 6. Verification

- Generated address-map equality: RTL decode ↔ software header ↔ RAL ↔ doc.
- Address-alias scan.
- Negative aperture/boundary tests: every reserved hole returns DECERR.
- Access matrix assertions: GPGPU→CSR denied; control→DRAM denied.
- Overlap negative tests.

## 7. Prohibited (SYS-032)

- Full IOMMU / PASID / SVM / demand paging / page-fault replay.
- Dynamic remapping.
- Coherent atomics / snoop / directory / shared page table.

## 8. Firewall decision → fabric fatal-cause enum mapping (SYS-008, SYS-009; Round C1 2026-07-12; canonical 5-value form G3 Round C1 reconciliation 2026-07-12 Decision 1)

> **Round C1 2026-07-12; canonical 5-value form (G3 Round C1 reconciliation 2026-07-12 Decision 1).**
> The M10 fabric exposes a single 3-bit mutually-exclusive fatal-cause enum
> `fabric_fatal_cause_o[2:0]` (M10 MAS §1, M10 FSM §11) frozen as NONE=000, SECURITY=001,
> PROTOCOL=010, TIMEOUT=011, RESERVED=100 (3'b101/3'b110/3'b111 reserved-illegal). This section
> fixes how each cell of the static access matrix (§2) and the M04 firewall decision enum map
> into that cause enum, so that firewall events are **distinguishable from timeout / stale-epoch /
> late-real / B-without-AW events** at M05 first-fault, with **no bit reuse**. The earlier Round
> C1 wider 8-value form (STALE_EPOCH / DECODE_OR_FIREWALL / SERVICE_TIMEOUT / WLAST_STALL) is
> collapsed into PROTOCOL and TIMEOUT by Decision 1.

### 8.1 M04 `firewall_decision_i[1:0]` → M10 `fabric_fatal_cause_o[2:0]`

| `firewall_decision_i[1:0]` | M10 synth action | `fabric_fatal_cause_o[2:0]` | Symbolic | Category |
|---|---|---|---|---|
| `2'b00` ALLOW | forward | `3'b000` | NONE | not a fault |
| `2'b01` DENY_DEVERR | DECERR (BRESP=3), BID=AW ID+epoch | `3'b010` | PROTOCOL | deterministic firewall-deny terminal-cause (not a timeout, not SECURITY) |
| `2'b10` DENY_SLVERR | SLVERR (BRESP=2), BID=AW ID+epoch | `3'b010` | PROTOCOL | deterministic firewall-deny terminal-cause (not a timeout, not SECURITY) |
| `2'b11` reserved / illegal | latch slot.frozen; M03 LOCKED_FAIL_STOP via M05 | `3'b001` | SECURITY | fail-closed FATAL — only the reserved/illegal firewall encoding is SECURITY |

### 8.2 Static access matrix cell → cause category (SYS-009)

| Access-matrix cell (§2) | Initiator → target | M04 decision emitted | M10 cause |
|---|---|---|---|
| allowed R/W within lifecycle aperture | GPGPU/HIPI bulk → DRAM | ALLOW | NONE |
| deny (CSR / debug / system CSR) | GPGPU/HIPI bulk → CSR | DENY_DEVERR (DECERR) | PROTOCOL |
| deny (GPGPU → DRAM outside `gpgpu_mem_window`) | GPGPU → reserved DRAM hole | DENY_DEVERR | PROTOCOL |
| deny (HIPI bulk on DEVICE_OWNED) | HIPI bulk → DEVICE_OWNED DRAM | DENY_SLVERR (recoverable rejection) | PROTOCOL |
| reserved/unknown aperture | any → all-other | DENY_DEVERR (DECERR) + first-fault | PROTOCOL |
| illegal firewall encoding (2'b11) | n/a (M04 bug / unauthorized) | (2'b11 itself) | SECURITY (FATAL, M03 LOCKED_FAIL_STOP) |

### 8.3 No-bit-reuse invariants (canonical 5-value form, Decision 1)

- The firewall-cause values map as: `NONE` (ALLOW), `PROTOCOL` (deterministic DENY_DEVERR /
  DENY_SLVERR terminal-cause), `SECURITY` (reserved `2'b11` / strap-invalid / security-class).
  These are disjoint from `TIMEOUT=3'b011` (service-timeout / WLAST-stall — formerly the
  wider-form SERVICE_TIMEOUT and WLAST_STALL buckets, collapsed by Decision 1). No bit reuse.
  Enum values `3'b100` (RESERVED), `3'b101`, `3'b110`, `3'b111` are reserved / reserved-illegal
  per the canonical 5-value enum and never emitted. No two causes share a bit position meaning
  (M10 FSM §11).
- Late-real-after-synth (would-be double completion for an already-frozen slot) is reported as
  `PROTOCOL` (`3'b010`) — a B-without-accepted-AW-context integrity violation. It does NOT
  consume a reserved enum slot and is NOT SECURITY under the canonical 5-value form.
- Orphan-W is withdrawn entirely (G3 Round C1 reconciliation 2026-07-12 Decision 2 —
  W-without-AW is a progress path, not a fault, M10 FSM §10). The withdrawn Round B cause value
  is NOT reused by any firewall entry above; `3'b100` (RESERVED), `3'b101`, `3'b110`, `3'b111`
  stay reserved.
- A security-flagged access (e.g., a forbidden-initiator attempt surfaced by the static matrix)
  carries SECURITY at M05 first-fault even when the deterministic terminal that the master
  observes is DECERR/SLVERR (`PROTOCOL` on the fabric enum). The two layers do not collide: the
  fabric enum reports the deterministic-terminal category; the M05 first-fault tag carries the
  SYS-009 security classification. Only the firewall `2'b11` reserved encoding itself is
  SECURITY on the fabric enum.
