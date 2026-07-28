---
title: "M15 dram_stack_blackbox — MAS (model-only)"
module_id: M15
module_name: dram_stack_blackbox
clock_domain: clk_mem (digital side)
status: complete
model_only: true
revision: "mas-v3-g3-directed-fix-A-2026-07-12-mirror-2342-write-completion"
parent_authority: "../../arch_spec/SYS/dram_blackbox_architecture.yaml, ../../arch_spec/SYS/dram_blackbox_model.md"
---

# M15 dram_stack_blackbox — MAS

Model-only behavioral blackbox of the 3D DRAM stack (1 base/interface die + 4 × 256 MiB data dies = 1 GiB MEM1G_4H, 64 banks). NOT synthesized in baseline; provides timing/RAS/bandwidth model for M14 controller verification. Real DRAM technology = OI-MEM-006 (product_memory_gate).

This module MIRRORS the project-defined wide-TSV logical boundary (M14 is the other side). All widths and semantics below are the inverse-direction view of the same 2342-bit bundle defined authoritatively in `mas/interfaces/wide_tsv.yaml`.

## 1. Port table (project-defined wide-TSV logical boundary; 2342-bit bundle owned jointly with M14)

| Signal | Dir (M15 view) | Width | Clock | Reset | Notes |
|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_mem | rst_mem_n | digital side |
| dram_wide_tsv_*_i | in | 1228 (cmd16 + cmd_tag8 + addr48 + cmd_valid1 + wdata1024 + wmask128 + wvalid1 + rready1 + wr_rsp_ready1) | clk_mem | rst_mem_n | from M14 (controller→blackbox half) |
| dram_wide_tsv_*_o | out | 1114 (cmd_ready1 + wready1 + rdata1024 + rdata_tag8 + rvalid1 + rresp2 + rpoison1 + ecc_status16 + bist_repair_status8 + thermal40 + wr_rsp_valid1 + wr_rsp_tag8 + wr_rsp_code2 + wr_rsp_poison1) | clk_mem | rst_mem_n | to M14 (blackbox→controller half) |
| dram_wide_tsv (aggregate) | — | 2342 (1228 in + 1114 out; separate unidirectional; NO time-mux) | clk_mem | rst_mem_n | per-field manifest in mas/interfaces/wide_tsv.yaml |
| bist_status_o[7:0] | out | 8 | clk_mem | rst_mem_n | mirror of TSV bundle's bist_repair_status field for direct M05 tap |
| thermal_o[39:0] | out | 40 | clk_mem | rst_mem_n | mirror of TSV bundle's thermal field; 5 dies × 8-bit signed °C |

## 2. Protocol / reset-epoch behavior
- Behavioral timing model per dram_blackbox_architecture.yaml (row-hit ~4c, row-miss ~48c, refresh 32c).
- BISR/repair: applies to model storage; reports to M14 via bist_repair_status.
- **Write completion (C-02 mirror)**: the model asserts `wr_rsp_valid` with the matching `wr_rsp_tag` once a write reaches its durability point (row written, ECC computed, refresh collision avoided). `wr_rsp_code` is driven by ECC outcome: clean/CE → OKAY; UCE → SLVERR with `wr_rsp_poison`; refresh-collision unrecoverable / illegal-cmd → DECERR.
- **Illegal-cmd handling (MEDIUM F-item)**: illegal opcodes, illegal layer-select, or illegal bank-group are detected by the model and reflected back as DECERR on the corresponding `wr_rsp_code` (write) or `rresp` (read), with `first_fault` raised on the M14 side. No fabricated completion.
- **Refresh-collision arc (MEDIUM F-item)**: a write that collides with an in-progress refresh on the same bank returns `wr_rsp_code = DECERR` with `wr_rsp_poison = 1`; the model does NOT silently drop the write. A read colliding with refresh returns `rresp = SLVERR` with `rpoison = 1`.
- **ECC (H-03 mirror)**: `ecc_status` is 16 bits = 8 slices × 2 bits/slice, encoding `{00 clean, 01 CE, 10 UCE, 11 reserved}`; consistent with M14's SECDED polynomial and 128-bit slice width.
- **Thermal (M-01 mirror)**: `thermal` is 40 bits = 5 dies × 8-bit signed °C (die 0 = base/interface, dies 1–4 = data dies). The model drives a per-die synthetic temperature; thresholds (85 °C warn / 95 °C throttle+fatal) are evaluated on the M14 side.
- No reset of model storage contents (only control state resets).
- ECC status from the model is consistent with M14 ECC (same polynomial + 128-bit slice).

## 3. Key parameters / dependencies
- 1 GiB = 4 × 256 MiB; 64 banks; 1024-bit wide-TSV; 4 data dies + 1 base/interface die.
- ECC_STATUS_WIDTH = 16 (mirror).
- THERMAL_WIDTH = 40 (mirror).
- Dependencies: M14 (TSV bundle).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M15-F01 | SYS-024 | 1 base/interface + 4 data dies = MEM1G_4H; 2342-bit TSV bundle mirror |
| REQ-M15-F02 | SYS-030 | 64 banks, 1024-bit wide-TSV |
| REQ-M15-F03 | SYS-058 | BISR + repair model; BISR reload on mem_init; explicit FAIL path |
| REQ-M15-F04 | SYS-062 | behavioral timing model (row-hit/miss/refresh) |
| REQ-M15-F05 | SYS-024 | write-completion mirror (drives wr_rsp_valid/wr_rsp_tag/wr_rsp_code/wr_rsp_poison) |
| REQ-M15-F06 | SYS-030 | illegal-cmd + refresh-collision arcs return DECERR/SLVERR + poison (no silent drop / silent completion) |
