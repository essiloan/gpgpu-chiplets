---
title: "GPGPU Chiplets — G3 Directed Fix Round C2 (CSR/RDL + HIPI + FSM-tail + bookkeeping)"
type: spec-fix-report
scope: G3_csr_hipi_fsm_bookkeeping
design: gpgpu_chiplets
created: 2026-07-12T04:30:17Z
prior_review: "spec_review_g3_recursive_post_round_b_20260712-022211Z.md (9 CRIT / 10 HIGH / 13 MED / 6 LOW)"
prior_fix: "spec_fix_g3_round_c1_fabric_cdc_20260712-031443Z.md (fabric/CDC surface closed)"
c2_in_scope: [RVD-01, RVD-02, RVD-03, RVD-04, RVD-08, RVB-02, RVB-03, RVB-04, RVB-05, RVB-06, RVC-03, RVC-04, RVC-05, RVC-06, RVC-07, RVC-08, RVC-09, RVC-10, RVD-05, RVD-06, RVD-07, RVDr-03]
c2_resolved: all in-scope (22 findings)
c1_regression: "5/5 PASS (fairness, no-B-without-AW, M09/M12 drain 1860/7428, M14 8W, fatal enum)"
ready_for_rtl_claimed: false
handoff_opened: false
residual_ledger_written: false
rtl_modified: false
claude_harness_modified: false
nix_self_hash_round_c2: "5c18577cef006e8b89f446269dc6d119881a0b6da87a8d818c011deefef135ce"
---

# G3 Directed Fix Round C2 — CSR/RDL + HIPI + FSM-tail + bookkeeping closure

> Directed fix round. NO RTL, NO synthesis, NO bb-spec-review, NO `.claude/**`, NO ready-for-rtl, NO residual ledger, NO handoff open/close.
> 4 parallel fix domains (A RDL/CSR/GPU descriptor · B HIPI replay/CRC/link · C FSM-tail · D bookkeeping + C1 read-only regression) + main-agent adjudication + atomic integration + structured verification.

## 0. Verdict

- **All 22 in-scope findings RESOLVED.** This closes the entire post-Round-B review tail (RVD-01..08, RVB-02..06, RVC-03..10, RVDr-03) plus the C1-deferred items. Combined with Round C1 (fabric/CDC), the post-Round-B recursive review's 9 CRITICAL + 10 HIGH + 13 MEDIUM + 6 LOW surface is now closed at the directed-fix altitude.
- **C1 semantic regression: 5/5 PASS** (read-only, independently re-verified — no regression introduced by C2).
- Machine layer GREEN: 42/42 deterministic checks PASS; `verify_mas_outputs` ok=true / 124 checked / 0 drift / 0 missing; Nix self-hash `5c18577cef…`; frozen `rtl/gpgpu/**` + `rtl/dram/**` zero git diff; RDL braces 180/180; 18×6 complete.
- **`ready-for-rtl` NOT claimed.** Stop at G3 user gate. A fresh independent recursive strict spec-review is a separate round requiring user authorization.

## 1. Closure matrix

### 1a. CSR / RDL / GPU descriptor (RVD-01..04/08) — Domain A

| Finding | Sev | Closure (old → new) | Evidence |
|---|---|---|---|
| **RVD-01** | HIGH→closed | descriptor↔RDL offset/name mismatch (15 conflicting CSR slots + 6 missing csr_names) → `launch_shadow_window` rewritten to a strict **19/19 GPU.sv↔CSR bijection**: every GPU field occupies a unique 4-byte slot @0x004–0x04C, exact width, no duplicate/missing/overlap; KERNEL_ASID@0x014 + KERNEL_CSR@0x024 contradiction cleared; non-GPU wrapper metadata (KERNEL_DPA_LO/HI, KERNEL_SIZE_BYTES, KV_DPA_LO/HI, RESULT_DPA_LO/HI, FLAGS) migrated to non-overlapping 0x080–0x09C extension region (preserved, NOT deleted); descriptor YAML mirrors the bijection with `snapshot_bit_msb/lsb` (snapshot width 349b) + `rdl_delta_status: applied` | `system_registers.rdl:107-152`; `gpu_host_req_descriptor.yaml` descriptor_fields + port_coverage |
| **RVD-02** | HIGH→closed | RDL pulse outputs `doorbell_commit_req`/`first_fault_clear_req` were commented-out `// output` lines (not field definitions) → RDL no longer fake-claims custom pulse outputs; both are now explicitly **M05 write-decode single-cycle strobes** (M05 FSM §pulse_decode), consumed by M08 / AND-gated with M04 `clear_authorized`; M08 references renamed `doorbell_commit_req_i` across MAS/FSM/tasks/datapath/verification | `system_registers.rdl` (DOORBELL + FIRST_FAULT_CLEAR blocks, 0 commented outputs); `M05_system_csr/MAS.md §10` + `FSM.md §7`; `M08_*` suffix sync |
| **RVD-03** | MED→closed | IRQ completion gate was `BUFFER_OWNERSHIP != 2'b10` (fires when NOT result-ready — wrong) → frozen to `== 2'b10` (== RESULT_READY); full 3-source equation: `irq_o = IRQ_MASK[0] && ((COMPLETION_VALID && OWNERSHIP==RESULT_READY) || FIRST_FAULT_VALID || ECC_STATUS!=0 || ALERT_CAUSE!=0 || POISON_GENERATED_CNT!=0)`; host ack transitions ownership away from RESULT_READY → deasserts | `system_registers.rdl:236-237`; `M05_system_csr/MAS.md §3` + `assert_m05_irq_completion_gated_by_result_ready` |
| **RVD-04** | MED→closed | DECERR/SLVERR RESP self-contradiction (MAS §7 said SLVERR=2'b10 then "same encoding 2'b11") → frozen AXI-Lite 4-value: OKAY=2'b00, EXOKAY=2'b01, **SLVERR=2'b10, DECERR=2'b11**; all conflicting `SLVERR==2'b11` text withdrawn with `>`-quoted notes | `M05_system_csr/MAS.md §7` + `FSM.md §3/§5` (bresp assignments now 2'b10); `assert_m05_slverr_encoding_2b10_18` + `assert_m05_decerr_encoding_2b11_19` |
| **RVD-08** | LOW→closed | CSR field width inflation/truncation (NUM_WF 8b vs GPU 4b; WF_SIZE 8b vs 6b; LDS_SIZE_TOTAL 16b vs GPU 18b — **truncation**) → CSR field widths now EXACT (== `rtl/gpgpu/top/GPU.sv:87-105`): NUM_WF[3:0], WF_SIZE[5:0], LDS_SIZE_TOTAL[17:0], all 19 exact; upper reserved bits =0 (WAR ignored, reads 0); CSR→GPU zero-extends on snapshot | `system_registers.rdl` bijection (machine-verified width==GPU for num_wf/wf_size/lds_size_total/kernel_size_3d_0/csr_knl/asid) |

### 1b. HIPI replay / CRC / link (RVB-02..06, RVC-03/04/06) — Domain B

| Finding | Sev | Closure | Evidence |
|---|---|---|---|
| **RVB-02** | HIGH→closed | dedup cache eviction race (query-vs-evict priority undefined) → same-cycle priority FROZEN = **query/hit-before-evict** (a duplicate whose entry is eviction-eligible this cycle still hits); boundary test added | `M11/FSM.md §4` header; `assert_m11_dedup_query_before_evict`; `m11_dedup_query_beats_evict` |
| **RVB-03** | MED→closed | dedup capacity "≥512" underived → **depth=528 DERIVED** = replay_window(512) + ack_lag_guard(16, bounds ARQ retry pipeline + PAIF elastic + 8:1 width-conv ≤16); eviction condition unchanged; storage ≈33.8 Kbit ≈4.2 KiB | derivation present in 7 files (FSM/datapath/MAS/verification/tasks/hipi_external_paif_flit.yaml/DFT.md); `assert_m11_rx_dedup_cache_depth_13` proven at 528 |
| **RVB-04** | MED→closed | sequence wrap half-space argument only → invariant FROZEN: seq 0x0000 RESERVED (null/sentinel; first live=0x0001); at 0xFFFF → DRAIN (500-cyc watchdog) → drain replay+dedup → bump link_epoch +1 → reset seq; **UNIQUE** wrap flow; TX never reuses a seq in any live entry | `M11/FSM.md §7`; `assert_m11_seq_wrap_drains_first`; `m11_seq_wrap_drains_then_bumps_epoch`; `hipi_external_paif_flit.yaml sequence_wrap:` |
| **RVB-05** | MED→closed | CRC9 poly-only (4 implementer DOF → 100% CRC fail risk) → full 6-param profile FROZEN + **labeled project-defined** (no external standard): width=9, poly=0x119 (G(x)=x^9+x^8+x^4+x^3+1), init=0x000, RefIn=False, RefOut=False, XorOut=0x000, MSB-first over 389 bits; **5 machine-recomputable golden vectors** V1=0x000, V2=0x03B, V3=0x1D3, V4=0x107, V5=0x167 (clean-check residual 0x000, main-agent verified by shift-register recompute) | `hipi_external_paif_flit.yaml crc9_profile:`; `hipi_standard_profile_matrix.yaml`; `M11/FSM.md §7`; `assert_m11_crc9_tx_rx_param_match`; `m11_crc9_golden_vectors` |
| **RVB-06** | LOW→closed | link_epoch bump "increment" unfrozen (could wrap to 0x0000 reserved) → invariant FROZEN: monotonic; **never 0x0000 as live** (RX rejects); starts 0x0001 after cold-POR (M02 source); epoch-space wrap-to-0 = link-lifetime-exhausted FATAL requiring cold-POR (defined, not silent) | `M11/FSM.md §7`; `d2d_transport_profile.md §4`; `assert_m11_link_epoch_never_zero_live` |
| **RVC-03** | HIGH→closed | LINK_DOWN "transition to FATAL if not recovered" vacuous (only arc was →FATAL) → bounded RECOVERY arc: `LINK_DOWN_RECOVERY_TIMEOUT=4096 clk_sb` (~16µs @250 MHz); sideband re-alive + retrain success within timeout → TRAINING (bump epoch, re-prime dedup); timeout → FATAL (cold-POR only) | `M11/FSM.md §2` (2 new arcs); `MAS.md`; `assert_m11_link_down_recovery_bounded`; `m11_link_down_recovers_to_training` + `m11_link_down_timeout_to_fatal` |
| **RVC-04** | HIGH→closed | arq→link coupling signal undefined (`assert_m11_arq_retry_semantics_9` unprovable) → **M11-INTERNAL** signal `arq_drain_complete` (1-cycle pulse, arq_engine→link FSM; explicitly NOT a chip top-level port); link READY→LINK_DOWN on this pulse with priority over crc/ack→RETRAIN; assertion now provable | `M11/FSM.md §2/§3/§7`; `MAS.md §1.1 internal signals`; `assert_m11_arq_retry_semantics_9` restated + `assert_m11_arq_drain_complete_drives_link_down` |
| **RVC-06** | MED→closed | LINK_DOWN→FATAL bound unquantified → folded into RVC-03: `LINK_DOWN_RECOVERY_TIMEOUT=4096 clk_sb` named + quantified (timeout-expiry half of the recovery arc) | `M11/FSM.md §2`; `MAS.md §4.1` |

### 1c. FSM-tail (RVC-05/07/08/09/10) — Domain C

| Finding | Sev | Closure | Evidence |
|---|---|---|---|
| **RVC-05** | MED→closed | M18 FRAMING_ERROR_FATAL "SOLE exit" contradicted by authorized-clear arc → restated **EXACTLY TWO exits** (cold-POR + operator-authorized clear lifecycle≠LOCKED); "SOLE" wording withdrawn | `M18/FSM.md §4` |
| **RVC-09** | LOW→closed | legal 0-data frame (SYNC→END, zero data beats) misclassified RUNT→FATAL → explicit carve-out: count==0 clean SYNC→END is a LEGAL zero-data frame, NOT a runt; RUNT_OR_OVERRUN rule applies only on a mid-frame violation | `M18/FSM.md §4/§5`; `assert_m18_legal_zero_data_frame_not_runt_17`; `m18_legal_zero_data_frame` |
| **RVC-07** | MED→closed | M02 `order_blocked` relied solely on M03 C-04 (silent POR hang if M03/M05 jammed) → M02 now asserts a **LOCAL latched terminal** `order_blocked_fatal_o[d]` at `ReleaseOrderTimeoutCycles=64` expiry, observable INDEPENDENT of M03/M05; existing fault_cause_o[2]+M05 report remain (belt-and-suspenders); latch clears on cold-POR or upstream release | `M02/FSM.md §5` + `MAS.md §8`; `assert_m02_order_blocked_local_terminal_observable_14`; `m02_order_blocked_local_fatal_without_m03` |
| **RVC-08** | MED→closed | M14 `THROTTLE_L2_FATAL` overloaded (throttle vs latched-fatal, latch unobservable) → split into **THROTTLE_L2_ACTIVE** (>=95°C, recoverable; `thermal_throttle_o=level2` AND `thermal_fatal_o=0`; recovers <85°C sustained 100k cyc → WARN_L1) and **THERMAL_FATAL_LATCHED** (persistent >=95°C >`THERMAL_FATAL_PERSIST_CYCLES`=10000 while throttling; `thermal_fatal_o=1`; cold-POR only); latch independently observable | `M14/FSM.md §1/§5` + `MAS.md` (port+param); `assert_m14_thermal_throttle_recoverable_vs_fatal_distinct_24`; `m14_thermal_throttle_then_persistent_fatal` |
| **RVC-10** | LOW→closed | M15 REFRESH_COLLIDE "collision reported via resp channel" mixed wait+action → separated into **detect** (at cmd issue: refresh cmd into open-row bank, observed via opcode+bank state, NOT resp channel) / **wait** (tRFC=32 cyc) / **respond** (WRITE→DECERR+poison; READ→SLVERR+rpoison) | `M15/FSM.md §2`; `assert_m15_refresh_collide_detect_at_cmd_issue_13`; `m15_refresh_collide_detect_wait_respond` |

### 1d. Bookkeeping (RVD-05/06/07, RVDr-03) — Domain D

| Finding | Sev | Closure | Evidence |
|---|---|---|---|
| **RVD-05** | MED→closed | PPA block/unknown count 8 vs 9 vs 10 inconsistency → machine-counted from the actual `blocks[]` array: **10 total / 1 anchor (frozen_gpgpu) / 9 unknown** (M12 CDC FIFO split made it 9, not 8); all labels + residual-budget + reconciliation + claim_boundary updated; `block_count_audit_round_c2` records the count-by-status method | `ppa_budget.yaml` (block_counts + block_count_audit_round_c2_2026_07_12) |
| **RVD-06** | MED→closed | requirement_traceability `by_domain` counts didn't sum to 75 (mixed advisory overlap) → re-aggregated from the 75 master records by primary `domain:` field; **primary counts now sum to exactly 75** (SYS 5, COMPUTE 7, MEM 12, IO 20, SEC 6, DFT 6, CLK 9, PERF-MODEL 5, PERF 2, PPA 2, PKG 1 = 75); advisory overlaps moved to a separate `advisory_overlap_by_domain:` map; `by_domain_audit_round_c2` records match=true | `requirement_traceability.yaml` (by_domain re-aggregated + audit block) |
| **RVD-07** | LOW→closed | OI-CLK-002/004 (shared-PLL bootstrap residual) → clarified: the H-04 topology decision is CLOSED at architecture altitude; the ONLY residual is physical post-route timing evidence carried as **downstream-evidence OIs** (synthesis/PD timing reports); these STAY OPEN by design — NOT fake-closed, NOT architectural defects | `clock_generation_and_test_clock_contract.md` (bootstrap-vs-evidence split note) |
| **RVDr-03** | LOW→closed | two "no-B-without-AW" assertion IDs not cross-referenced between M10 verification.md and FSM.md → unified canonical cross-ref: `assert_m10_no_b_without_aw_context_14b` (verification) paired with `assert_m10_no_synth_b_without_aw_30` (FSM §10.4); each file names the canonical invariant + the other's ID/section; both must-be-kept-consistent noted | `M10/verification.md §1` + `FSM.md §10.4` |

## 2. C1 read-only semantic regression (Domain D, 5/5 PASS)

| Item | Verdict | Evidence |
|---|---|---|
| M10 fairness (Q_HIGH=4 forced-grant + RR same-class; opportunity-bound ≤5/≤2; slot-reservation; 24583/AGE_MAX/8-cycle-orphan withdrawn) | PASS | M10/MAS.md §5; FSM.md §10; mas.json tombstone |
| No-B-without-AW (no fabricated BID; pure invariant retained) | PASS | M10/FSM.md §7/§10.4; verification.md `_14b` |
| M09/M12 drain (1860=32×58+4 / 7428=128×58+4; EPOCH_FATAL cold-POR) | PASS | M09/FSM.md §2; M12/FSM.md §2 |
| M14 8W capacity (awready=0 at 8W-full; no 9th AW; tag↔B one-to-one) | PASS | M14/FSM.md §3 (Domain C touched only §5 thermal; §3 intact) |
| Fatal enum (mutex `fabric_fatal_cause_o[2:0]` 5-value, byte-identical across M10+4 SYS docs) | PASS | M10/MAS.md §6.1; FSM.md §11; datapath.md §9; 4 SYS docs |

**No C1 closure regressed.**

## 3. Main-agent integration + companion-file sync

- **mas.json**: added `g3_round_c2_2026_07_12` fields to M05/M11/M02/M14/M18 + `closure_metadata_round_c2_2026_07_12`; recomputed every non-self inputs[]/outputs[] sha256 + Nix blank-field self-hash → `5c18577cef006e8b89f446269dc6d119881a0b6da87a8d818c011deefef135ce`.
- **mas.md**: appended Round C2 closure note; added a Round-C2 supersede pointer on the historical "≥512" in the Round A note.
- **Companion-file sync** (flagged by Domain A/B, closed by main agent): M08 `tasks.md`/`datapath.md`/`verification.md` → `doorbell_commit_req_i` suffix + "M05 write-decode pulse" provenance; M11 `DFT.md` → dedup depth 528 + derivation; M02 `MAS.md` → `order_blocked_fatal_o` port mirror; M14 `MAS.md` → `thermal_fatal_o` port + `THERMAL_FATAL_PERSIST_CYCLES` param + thermal-split §2 description.
- **Adjudication**: no cross-domain divergence this round (domains A/B/C/D had disjoint file ownership; the only overlap surface — mas.json/mas.md/OI/PPA — was main-agent-owned).

## 4. Modified files (C2 scope, all under `designs/gpgpu_chiplets/`)

- **CSR/RDL**: `arch_spec/REG/system_registers.rdl`; `mas/interfaces/gpu_host_req_descriptor.yaml`
- **M05**: `mas/M05_system_csr/{MAS,FSM}.md`
- **M08**: `mas/M08_gpgpu_subsystem_wrapper/{MAS,FSM,tasks,datapath,verification}.md`
- **M04**: `mas/M04_security_policy_agent/{MAS,FSM}.md`
- **M11/HIPI**: `mas/M11_hipi_endpoint/{FSM,datapath,MAS,verification,tasks,DFT}.md`; `mas/interfaces/hipi_external_paif_flit.yaml`; `arch_spec/SYS/{hipi_standard_profile_matrix.yaml,d2d_transport_profile.md}`
- **FSM-tail**: `mas/M02_clock_reset_manager/{MAS,FSM,verification,tasks}.md`; `mas/M14_dram_stack_controller/{MAS,FSM,verification,tasks}.md`; `mas/M15_dram_stack_blackbox/{FSM,verification,tasks}.md`; `mas/M18_multidie_stack_test_wrapper/{FSM,verification,tasks}.md`
- **Bookkeeping/M10**: `arch_spec/SYS/{ppa_budget.yaml,requirement_traceability.yaml,clock_generation_and_test_clock_contract.md}`; `mas/M10_axi_mem_fabric_2m1s/{FSM,verification}.md`
- **Integration**: `mas/mas.json`; `mas/mas.md`

## 5. Machine verification (real results, 42/42 PASS)

```
$ $BB_CAD_PYTHON /tmp/babel_round_c2_integrate_verify.py
  PASS mas.json 18 modules · Nix self-hash reproducible (5c18577c)
  PASS verify_mas_outputs ok=true / 124 checked / 0 drift / 0 missing
  PASS 18×6 complete (0 gaps) · RDL braces 180/180
  PASS launch_shadow_window 29 offsets unique (0 collisions)
  PASS 19 GPU bijection regs present · DOORBELL + LAUNCH_SEQUENCE present
  PASS NUM_WF[3:0] · WF_SIZE[5:0] · LDS_SIZE_TOTAL[17:0] exact widths
  PASS wrapper-meta migrated to 0x08x (8 regs) · 0 commented pulse outputs in reg blocks
  PASS IRQ gate == 2'b10 (RESULT_READY) · no stale != 2'b10
  PASS GPU.sv parsed exactly 19 fields · width==GPU for num_wf/wf_size/lds/3d_0/csr_knl/asid
  PASS descriptor 19 offsets exactly 0x004..0x04C stride 4 · snapshot bits contiguous 0..348
  PASS CRC9 5 golden vectors recompute · clean-check residual 0x000
  PASS dedup 528 in FSM/datapath/hipi_yaml · traceability primary_total=75
  PASS ppa_budget 10 blocks / unknown_blocks=9
  PASS M10 0 live round_b top-level keys · round_c1 fairness contract live
  PASS frozen rtl/gpgpu + rtl/dram zero git diff
  PASS M05 MAS SLVERR=2'b10 / DECERR=2'b11 · M10 no non-negated 'proven'
  PASS M02 order_blocked_fatal · M14 THERMAL_FATAL_LATCHED · M18 zero-data frame present
  RESULT: ALL PASS (42 checks, 0 failures)
```
- YAML validity: all 6 edited YAML valid · mas.json valid.
- New C2 assertion IDs verified present in their owning files (M02/M05/M11/M14/M15/M18 + mas.json).
- `.claude/**` git diffs contain ZERO C2 content → C2 did not modify the harness.

## 6. Remaining open items (downstream evidence, NOT defects)

These were NOT fake-closed; they remain open by design as downstream evidence pending synthesis/PD/formal:
- **OI-CLK-002/004** — physical post-route timing evidence (synthesis/PD timing reports). RVD-07 clarified they are downstream evidence, not architectural defects.
- **OI-PPA-001..003** — named MMMC corner + voltage + activity source for PPA closure at `synthesis_entry`.
- **OI-HIPI-001..003** — CPIF profile unfrozen tail.
- **OI-M10-ARB-BSV-01** — opportunity-bound SVA formal obligation (NOT yet proven; honestly labeled, no file says "proven").
- **OI-DFT-001..004** — DFT insertion (test logic added post-RTL).

## 7. Constraints honored

NO RTL · NO synthesis · NO bb-spec-review · NO residual ledger · NO handoff open/close · **NO `.claude/**` modification** · NO `idea/` modification · NO ready-for-rtl. Frozen `rtl/gpgpu/**` + `rtl/dram/**` zero git diff. The formal M10 fairness proof stays an honest OBLIGATION (OI-M10-ARB-BSV-01), not proven. All withdrawn values carry `>`-quoted supersede records.

## 8. Stop point

**G3 user gate.** Round C2 closed the entire CSR/RDL + HIPI + FSM-tail + bookkeeping tail deferred from C1. Combined with Round C1 (fabric/CDC), the post-Round-B recursive review's full CRITICAL/HIGH/MEDIUM/LOW surface is closed at the directed-fix altitude; C1 regression 5/5 PASS; machine layer GREEN. **`ready-for-rtl` is NOT opened.** A fresh independent recursive strict spec-review after C2 is a separate round requiring explicit user authorization (per the spec-review iteration policy). No tangential work should proceed without user confirmation.
