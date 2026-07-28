---
title: "DRAM Stack wide-TSV Contract (project-defined logical boundary; not JEDEC)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-12
revision: "arch-v3-g3-directed-fix-A-write-completion-and-1228-1114-rework"
parent_authority: "dram_stack_controller_contract.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/03-memory-and-dram-architecture.md §Controller、base die 与 data-die 职责"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-024, SYS-063"
owning_sys_ids: [SYS-024, SYS-063]
owner_role: memory_architect
verification_method:
  - "TSV slice walking pattern test (8 × 128 bit)"
  - "open/short abstraction test"
  - "base-die loopback test"
  - "repair/degrade status check"
  - "claim audit: no HBM/Wide I/O naming"
  - "direction/handshake audit: no inout/time-mux at logical boundary"
  - "write-completion handshake audit: no AXI B emitted without matching wr_rsp_tag"
  - "address canonicality audit: addr[47:30]==0 enforced as fatal"
implementation_status: authoritative (logical)
evidence_status: model-only (no real TSV PHY/package)
---

# DRAM Stack wide-TSV Contract

The wide-TSV boundary is a **project-defined logical interface** between M14 `dram_stack_controller` (synthesizable logic die) and M15 `dram_stack_blackbox` (1 base/interface + 4 data dies). It is NOT JEDEC HBM/Wide I/O PHY.

> **REVISION 2026-07-12 (G3 Directed Fix Round A — CRITICAL C-02 closure)**:
> the 2026-07-11 revision closed the time-mux defect (separate unidirectional
> wdata+rdata, total 2280 bits) but left two further defects open:
>
>   (1) **NO WRITE-COMPLETION HANDSHAKE** — there was no mechanism for the
>       blackbox to signal that a write had reached its durability point, and
>       therefore no defined rule for when M14 may emit AXI B. Any B emission
>       would have been speculative / fabricated.
>
>   (2) **UNDER-SIZED ecc_status (8) and thermal (8)** — ecc_status could not
>       carry the agreed 2-bit-per-slice encoding (H-03), and thermal could
>       not carry the agreed 5-die × 8-bit Celsius layout (M-01).
>
> Both are closed in this revision. A tagged write-completion group is added
> in BOTH directions (`wr_rsp_ready` controller→blackbox; `wr_rsp_valid` /
> `wr_rsp_tag` / `wr_rsp_code` / `wr_rsp_poison` blackbox→controller), and
> the per-channel ready bits on the controller→blackbox direction
> (`cmd_valid` / `wvalid` / `rready`) are made explicit so every bundle has
> a real, per-beat valid/ready handshake. `ecc_status` is widened 8→16,
> `thermal` is widened 8→40, and `rresp`/`rpoison` are added on the read
> channel for AXI R resp propagation. Aggregate total is now **2342 bits**
> (1228 controller→blackbox + 1114 blackbox→controller).

## 1. Logical signal groups (frozen per-field; machine-readable manifest)

Authoritative field manifest: `mas/interfaces/wide_tsv.yaml`. Field summary:

### controller → blackbox (1228 bits)

| Group | Direction | Width | Handshake |
|---|---|---|---|
| cmd | controller → blackbox | 16 | valid/ready (cmd_valid / cmd_ready) |
| cmd_tag | controller → blackbox | 8 | rides with cmd beat |
| addr | controller → blackbox | 48 | rides with cmd beat; canonical DPA in [29:0], [47:30] must be zero |
| cmd_valid | controller → blackbox | 1 | VALID side of cmd channel |
| wdata | controller → blackbox | 1024 | SEPARATE valid/ready (wvalid / wready) |
| wmask | controller → blackbox | 128 | rides with wdata beat |
| wvalid | controller → blackbox | 1 | VALID side of wdata channel |
| rready | controller → blackbox | 1 | READY side of rdata channel |
| wr_rsp_ready | controller → blackbox | 1 | READY side of write-completion channel |
| **subtotal** | | **1228** | 16+8+48+1+1024+128+1+1+1 = 1228 |

### blackbox → controller (1114 bits)

| Group | Direction | Width | Handshake |
|---|---|---|---|
| cmd_ready | blackbox → controller | 1 | READY side of cmd channel |
| wready | blackbox → controller | 1 | READY side of wdata channel |
| rdata | blackbox → controller | 1024 | SEPARATE valid/ready (rvalid / rready) |
| rdata_tag | blackbox → controller | 8 | rides with rdata beat |
| rvalid | blackbox → controller | 1 | VALID side of rdata channel |
| rresp | blackbox → controller | 2 | rides with rdata beat; maps to AXI R resp |
| rpoison | blackbox → controller | 1 | rides with rdata beat; UCE poison marker |
| ecc_status | blackbox → controller | 16 | rides with rdata beat; 8 slices × 2b {clean,CE,UCE,reserved} |
| bist_repair_status | blackbox → controller | 8 | level (sampled at init) |
| thermal | blackbox → controller | 40 | level (sampled periodically); 5 dies × 8-bit signed °C |
| wr_rsp_valid | blackbox → controller | 1 | VALID side of write-completion channel |
| wr_rsp_tag | blackbox → controller | 8 | rides with wr_rsp beat; matches cmd_tag |
| wr_rsp_code | blackbox → controller | 2 | rides with wr_rsp beat; maps to AXI B resp |
| wr_rsp_poison | blackbox → controller | 1 | rides with wr_rsp beat; UCE / unrecoverable write poison |
| **subtotal** | | **1114** | 1+1+1024+8+1+2+1+16+8+40+1+8+2+1 = 1114 |

**Machine-computed total bundle width** (from `mas/interfaces/wide_tsv.yaml`):
- controller → blackbox: **1228 bits**
- blackbox → controller: **1114 bits**
- aggregate total (separate unidirectional; NO time-mux): **2342 bits**

> Superseded totals (withdrawn):
> - 1328 (time-mux defect; under-summed) — withdrawn 2026-07-11.
> - 2280 (time-mux fixed but no write-completion; ecc_status=8; thermal=8) —
>   withdrawn 2026-07-12 by this C-02 closure round.
>
> The forward/canonical value everywhere (top_level_interface_inventory.yaml,
> M01/M14/M15 MAS, mas.json) is now **2342 bits** as the sum of the frozen
> field manifest with the tagged write-completion group.

## 2. Slice / lockstep

8 × 128-bit slices operate in lockstep for a full 1024-bit beat. All eight slices participate in every beat. `ecc_status` carries 2 bits per slice (16 total).

## 3. Physical realization (SYS-024)

- Logical payload: 1024 bit (per wdata/rdata beat).
- Logical byte mask: 128 bit.
- Logical ECC check bits: 72 (9 per slice × 8 slices) — computed in M14; per-slice 2-bit status rides `ecc_status`.
- Physical data + repair map: package-gated (OI-PKG-001..010).
- Modeled spare TSV paths: 1 per slice.
- **clk_mem register-slice (M-10)**: the 2342-bit TSV bundle crosses the clk_mem clock-domain boundary between the synthesizable logic die and the model-only DRAM stack. PPA budget must account for a wide register-slice at this boundary — one pipeline FF stage on each sub-bundle (1228-bit controller→blackbox and 1114-bit blackbox→controller) — for DRAM-side timing closure and feedthrough isolation. Estimated cost: 2342 FFs of register-slice + ~2.3k cells of buffering (reported as PPA delta).

## 4. Handshake contract (FROZEN 2026-07-12 — adds write-completion)

- **cmd channel**: `cmd_valid` / `cmd_ready`; one cmd per beat. `cmd_tag` + `addr` ride with the cmd beat.
- **wdata channel**: SEPARATE `wvalid` / `wready`; one 1024-bit wdata beat per W-cycle. `wmask` rides with wdata.
- **rdata channel**: SEPARATE `rvalid` / `rready`; one 1024-bit rdata beat per R-cycle. `rdata_tag` + `rresp` + `rpoison` + `ecc_status` ride with rdata.
- **write-completion channel**: `wr_rsp_valid` / `wr_rsp_ready`; `wr_rsp_tag` + `wr_rsp_code` + `wr_rsp_poison` ride with the beat. **M14 emits AXI B ONLY after observing `wr_rsp_valid` with matching `wr_rsp_tag`.** No B is synthesized speculatively. AXI B resp ← `wr_rsp_code`; AXI B poison ← `wr_rsp_poison`.
- **status signals**: `bist_repair_status` + `thermal` are level-sampled (no per-beat valid/ready; `bist_repair_status` sampled at init / quiescent thereafter; `thermal` sampled periodically).
- **FORBIDDEN**: internal tri-state / inout; undefined time-mux of wdata/rdata; combinational M14→M15→M14 roundtrip path; speculative AXI B emission without a matching `wr_rsp_tag`.

## 5. Write-completion semantics (NEW — C-02 closure)

- **By tag**: M14 assigns a `cmd_tag` to each AW it issues. The blackbox returns `wr_rsp_valid` with the matching `wr_rsp_tag` once the write reaches its durability point (row written, ECC computed, refresh collision avoided). M14 then — and only then — emits the corresponding AXI B beat.
- **No speculation**: a missing `wr_rsp_valid` does NOT cause M14 to fabricate a B; the AW stays outstanding and `first_fault` is raised if the response window expires.
- **Mapping to AXI B resp**: `wr_rsp_code` 00→OKAY, 01→EXOKAY, 10→SLVERR (UCE), 11→DECERR (refresh-collision unrecoverable / illegal).
- **Poison propagation**: `wr_rsp_poison` asserted → AXI B SLVERR + `first_fault` + records first-failing slice from `ecc_status`.

## 6. ECC status semantics (H-03)

- 16 bits = 8 slices × 2 bits/slice, encoding `{00 clean, 01 CE (correctable), 10 UCE (uncorrectable), 11 reserved}`.
- Slice `s` status occupies `ecc_status[2s+1 : 2s]`.
- CE: M14 corrects the single-bit error and passes the beat; logs the syndrome in the ECC CSR.
- UCE: M14 asserts `rpoison` (read) or `wr_rsp_poison` (write), propagates to AXI R/B SLVERR, raises `first_fault`, and records the first-failing slice.

## 7. Thermal semantics (M-01)

- 40 bits = 5 dies × 8-bit signed Celsius. Die `d` temperature occupies `thermal[8d+7 : 8d]`.
- Five dies: die 0 = base/interface; dies 1–4 = data dies.
- M14 compares each die reading against:
  - **85 °C** → warn: `thermal_throttle_o = level 1`; scheduler QoS downshift.
  - **95 °C** → throttle + fatal: `thermal_throttle_o = level 2`; scheduler stalls new issues; persistent violation → `first_fault`.

## 8. Address canonicality (M-02)

- `addr[29:0]` is the canonical DPA, in 1:1 bijection with the geometry in `dram_stack_geometry_and_address_map.yaml` (64 banks / 4 layers / 32 contexts).
- `addr[47:30]` MUST be zero. M14 raises `first_fault` + aborts the transaction on any non-zero high-bit pattern. No address alias / implicit mapping permitted.

## 9. Synthesis boundary (SYS-063)

The wide-TSV bundle is a logical top-level boundary between `dram_stack_controller` (synthesizable) and `dram_stack_blackbox` (model-only). It MAY be represented as a port bundle + placement note in P&R. Physical TSV implementation is out of scope (no-tapeout).

## 10. Test access (SYS-014)

- 8-slice × 128-bit walking pattern.
- Open/short abstraction.
- Base-die internal/external loopback.
- Slice swap/repair.

See `multidie_test_access_and_tsv_bist.md`.

## 11. Prohibited

- Naming the interface as HBM / Wide I/O PHY.
- Claiming JEDEC compliance.
- Real TSV electrical/timing signoff without package evidence.
- Internal tri-state / inout at the logical boundary.
- Undefined time-mux of wdata/rdata.
- Synthesizing an AXI B beat without an observed matching `wr_rsp_tag` (speculative B).
- Permitting non-zero `addr[47:30]` (address alias).

## 12. Open items (OI-PKG-001..010)

physical_data_and_repair_map, clock, sideband, test_debug, power_ground, spare_repair, package parasitics, SI/PI, thermal, mechanical — all TBD-blocking at product_physical_profile_gate.

## 13. Cross-references

- Field manifest (machine-readable): `mas/interfaces/wide_tsv.yaml`
- Top-level pin inventory: `arch_spec/SYS/top_level_interface_inventory.yaml` (dram_wide_tsv_logical_bundle entry — width now 2342)
- M14 port table: `mas/M14_dram_stack_controller/MAS.md §1` (dram_wide_tsv_*_* width now 2342)
- M15 port table: `mas/M15_dram_stack_blackbox/MAS.md §1` (dram_wide_tsv_*_* width now 2342)
