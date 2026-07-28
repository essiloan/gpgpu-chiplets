---
title: "M15 dram_stack_blackbox — tasks.md (model-only)"
module_id: M15
status: complete
model_only: true
revision: "mas-v5-g3-fix-round-c3b-2026-07-12-refresh-phase-a-model-rc10-collision-slVERR-both-dirs-rc13"
---

# M15 dram_stack_blackbox — tasks.md

## 1. Ports (see MAS.md §1)
- dram_wide_tsv_*_i: 1228 bits in (from controller).
- dram_wide_tsv_*_o: 1114 bits out (to controller).
- Aggregate TSV port width: 2342 bits (separate unidirectional; NO time-mux).
- bist_status_o: 8 bits (mirror of TSV bist_repair_status).
- thermal_o: 40 bits (mirror of TSV thermal; 5 dies × 8-bit signed °C).

## 2. Params: 4 × 256 MiB, 64 banks, 1024-bit wide-TSV
- ECC_STATUS_WIDTH = 16 (mirror)
- THERMAL_WIDTH = 40 (mirror)
- WRITE_COMPLETION_DEPTH = 8 (mirrors M14 W-contexts)

## 3. CBB instances: none (model-only; project-defined)

## 4. FSM (see FSM.md — storage_model + bist_model + write_completion_model; includes illegal-cmd + refresh-collision + BIST-FAIL arcs)

**Round C2 (RVC-10) clarification**: the REFRESH_COLLIDE arc is restated as three DISJOINT aspects — (a) detection at cmd issue (refresh cmd issued into an open-row bank, observed via cmd opcode + bank state at issue, NOT via resp channel); (b) wait condition = tRFC (32 cycles) elapsed; (c) response action per direction. **RC-13 SUPERSEDES the original RVC-10 asymmetry here (C3K G8):** a refresh-collision returns SLVERR (2'b10) + poison in BOTH directions — WRITE → `wr_rsp_code=SLVERR` + `wr_rsp_poison=1`; READ → `rresp=SLVERR` + `rpoison=1`, both emitted through the normal retire paths. `DECERR` is RESERVED for decode-miss ONLY (bad opcode / bad layer / bad bank-group — IDLE→ILLEGAL row); a refresh-collision NEVER returns DECERR. (The original RVC-10 "WRITE → wr_rsp_code=DECERR" wording is WITHDRAWN — see §9 RC-13 + the `>`-quoted superseded record in FSM.md §2; the live rule matches M14 FSM.md §3 row 51 which already reads SLVERR.) The prior "collision reported via resp channel" wording is withdrawn (kept as `>`-quoted record in FSM.md §2). New assertion `assert_m15_refresh_collide_detect_at_cmd_issue_13` + directed test `m15_refresh_collide_detect_wait_respond`.

## 5. RTL
```systemverilog
`ifndef SYNTHESIS  // behavioral model only; never reaches genus/innovus
module dram_stack_blackbox (
  input  logic        clk_i,
  input  logic        rst_ni,
  // controller → blackbox (1228 bits)
  input  logic [15:0]  tsv_cmd_i,
  input  logic [7:0]   tsv_cmd_tag_i,
  input  logic [47:0]  tsv_addr_i,
  input  logic         tsv_cmd_valid_i,
  input  logic [1023:0] tsv_wdata_i,
  input  logic [127:0] tsv_wmask_i,
  input  logic         tsv_wvalid_i,
  input  logic         tsv_rready_i,
  input  logic         tsv_wr_rsp_ready_i,
  // blackbox → controller (1114 bits)
  output logic         tsv_cmd_ready_o,
  output logic         tsv_wready_o,
  output logic [1023:0] tsv_rdata_o,
  output logic [7:0]   tsv_rdata_tag_o,
  output logic         tsv_rvalid_o,
  output logic [1:0]   tsv_rresp_o,
  output logic         tsv_rpoison_o,
  output logic [15:0]  tsv_ecc_status_o,    // 8 slices × 2 bits
  output logic [7:0]   tsv_bist_repair_status_o,
  output logic [39:0]  tsv_thermal_o,        // 5 dies × 8-bit signed °C
  output logic         tsv_wr_rsp_valid_o,
  output logic [7:0]   tsv_wr_rsp_tag_o,
  output logic [1:0]   tsv_wr_rsp_code_o,
  output logic         tsv_wr_rsp_poison_o,
  // mirrors for direct M05 tap
  output logic [7:0]   bist_status_o,
  output logic [39:0]  thermal_o
);
  // 4-die behavioral storage + timing model + BISR + write_completion_model
  // illegal-cmd (decode-miss) → DECERR; refresh-collision → SLVERR + poison (BOTH read+write dirs, RC-13); no silent drop.
  // RC-10: the 32-cycle tRFC modeled here is a Phase-A abstract busy-model placeholder;
  //        real DDR4 4H-stack tRFC ≈ 140-175 cycles @ 500 MHz is owned by OI-MEM-006 (product_memory_gate).
  //        Do NOT close analog retention on the 32-cycle figure.
endmodule
`endif
```
## 6. What NOT to modify: rtl/dram/** (frozen DRAM model core if exists), rtl/gpgpu/**.
## 7. Files to emit: `rtl/dram_model/dram_stack_blackbox.sv` (behavioral sim only); update `rtl/file_list.f` with `+define+SYNTHESIS` guard.
## 8. Round C2 deltas (RVC-10 — REFRESH_COLLIDE restate only)
- REFRESH_COLLIDE arc restated with three DISJOINT aspects: (a) detection at cmd issue (refresh cmd issued into open-row bank — observed via cmd opcode + bank state, NOT via resp channel); (b) wait condition = tRFC (32 cycles); (c) response per direction. **[SUPERSEDED by §9 RC-13 — historical Round C2 record only:** this delta originally specified WRITE → DECERR + wr_rsp_poison=1 / READ → SLVERR + rpoison=1 asymmetric; that asymmetry is WITHDRAWN. The LIVE rule is symmetric SLVERR+poison in BOTH directions, DECERR reserved for decode-miss only — see §9 RC-13.**] emitted through the normal retire paths.
- The prior "collision reported via resp channel" wording is WITHDRAWN (kept as `>`-quoted record in FSM.md §2). The §2 storage_model transition table row `REFRESH_COLLIDE | tRFC (32 cycles) elapsed since entry | IDLE` replaces the prior "collision reported via resp channel" wait condition.
- New assertion `assert_m15_refresh_collide_detect_at_cmd_issue_13` + directed test `m15_refresh_collide_detect_wait_respond` (exercises all three aspects separately, with resp-channel inputs gated to prove detection does not depend on resp feedback).
- NO change to write_completion_model FSM (§3), bist_model FSM (§4), or any port/param (§1, §2). NO new port.

## 9. Round C3B deltas (RC-10 + RC-13 — do NOT revert Round C2 RVC-10 content)
- **RC-10 (refresh tRFC is a Phase-A abstract busy-model placeholder)**: the `tRFC=32 cycles` figure used in storage_model REFRESH / REFRESH_COLLIDE rows is a behavioral-model stand-in for Phase-A. Real DDR4 4H-stack tRFC ≈ 140-175 cycles @ 500 MHz is owned by OI-MEM-006 (product_memory_gate). The 32-cycle figure MUST NOT be treated as authoritative for analog retention closure — the analog model is gated by the product_memory_gate open item and will replace the placeholder when the gate clears. This is a documentation/annotation change only — the model continues to use 32 cycles for Phase-A behavioral simulation; no param change.
- **RC-13 (refresh-collision response is SLVERR+poison in BOTH directions, symmetric)**: the Round C2 write=DECERR / read=SLVERR asymmetry is WITHDRAWN. For a refresh-collision, BOTH the colliding READ and the colliding WRITE return SLVERR (2'b10) + poison (`rpoison` for read, `wr_rsp_poison` for write). DECERR (2'b11) is RESERVED for decode-miss ONLY (bad opcode / bad layer / bad bank-group — see IDLE→ILLEGAL row). The §2 READ_WRITE→REFRESH_COLLIDE row aspect (c) and the §3 write_completion_model `REFRESH_CHK → FAULT` row are both updated to SLVERR. The §5 invariants are updated to reflect the symmetric contract.
- Existing assertion `assert_m15_refresh_collision_decerr_9` body is updated (ID retained for continuity — do NOT renumber) to check SLVERR+poison in BOTH directions; the prior DECERR write-side wording is kept as a `>`-quoted superseded record in FSM.md §2. New directed test `m15_refresh_collision_symmetric_both_dirs` exercises both directions and the DECERR-still-reserved-for-decode-miss contract.
- **Coupling to M14 (RC-13; RESOLVED — verified C3K G8)**: M14 write_completion FSM §3 row 51 encodes the refresh-collision write-path response. **This sync HAS LANDED: M14 FSM.md §3 row 51 now reads `compose B=SLVERR; raise first_fault (refresh-collision; RC-13 ... collision is SLVERR+poison both directions, DECERR reserved for decode-miss only)`.** M14 and M15 therefore AGREE on the symmetric SLVERR+poison refresh-collision contract; there is no residual transient DECERR on the M14 write path. (Row 51 remains main-agent/C1 integration territory — this Domain C scope still does NOT edit M14 §3; the earlier "MUST sync / may transiently say DECERR" caveat is withdrawn as the sync is complete.)
- NO change to bist_model FSM (§4), ports (§1), params (§2). NO new port.
