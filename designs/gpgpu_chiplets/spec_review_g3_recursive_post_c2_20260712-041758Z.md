---
title: "GPGPU Chiplets — G3 Recursive Ruthless Spec Review (post-C2)"
type: spec-review-report
scope: G3_MAS (recursive, all inputs, independent re-audit)
role: ruthless
design: gpgpu_chiplets
created: 2026-07-12T04:17:58Z
reviewer: main reviewer (machine checks incl. real systemrdl-compiler elaboration + governance + adjudication + aggregation) + 4 parallel independent reviewers (A M10/drain · B CSR/RDL/M05/M08/IRQ · C HIPI/FSM-tail · D FSM/OI/PPA/governance)
inputs_read: ~210 (idea 13, PRD 1, arch_spec 67, mas top-level 8, 18×6 modules 108, interfaces 8, mas.json 1, RDL 1, schemas/CBB ~10, C1/C2 artifacts, frozen GPU.sv + rtl/dram, .handoff)
hash_mismatch: 0 (freshness ok=true/124/0 drift; Nix self-hash 5c18577c verified; frozen rtl zero diff)
rdl_elaboration: "FAILED under systemrdl-compiler 1.32.2 (RM-01, HIGH); PeakRDL NOT CHECKED (not installed)"
crc9_independent_recompute: "5 golden vectors CONFIRMED; clean-check=0x000 claim CONFIRMED FALSE (RC-08)"
pass_predicate_harness: "critical==0 AND high<=2"
pass_predicate_strict: "critical==0 AND high==0"
prior_closed_reused: false  # C1/C2 CLOSED / 42/42 / 5/5 used ONLY as change index
---

# G3 Recursive Ruthless Spec Review (post-C2) — gpgpu_chiplets

> Read-only review. No PRD/ARCH/MAS/idea/RTL/handoff modified. No fix, no auto-retry, no residual ledger, no handoff open/close.
> The C1/C2 fix artifacts (and their 42/42 + 5/5 claims) were used ONLY as a change index. Every "RESOLVED" claim was re-verified against the live file by 4 independent reviewers + main-reviewer machine checks (including the first real systemrdl-compiler elaboration ever run on the RDL).

## STRICT VERDICT: **NOT READY** — CRITICAL=3, HIGH=4, MEDIUM≈19, LOW≈20

Both gates FAIL.
- **harness gate** (CRITICAL==0 AND HIGH<=2): **FAIL** (3 CRITICAL, 4 HIGH).
- **project strict gate** (CRITICAL==0 AND HIGH==0): **FAIL**.

**Machine layer is GREEN** (schema/YAML/JSON valid; freshness ok=true/124/0 drift; Nix self-hash 5c18577c reproducible; 18×6 complete; frozen rtl zero diff; traceability sum=75; PPA 10/1/9). **The machine layer does NOT imply semantic correctness** — this review found 3 CRITICAL + 4 HIGH semantic defects, including two introduced by the C2 round itself (RC-08 false CRC clean-check claim; the mas.json Round-A hollow-closure residual RD-01 that survived both C1 and C2). **Do NOT open `ready-for-rtl`.** A directed Round C3 is required.

## 1. Input coverage manifest

| category | files | read |
|---|---|---|
| idea (md+json) | 13 | ✅ all (git-diff authority re-confirmed: 5 authorized edits, no reverse-rewrite) |
| PRD | 1 | ✅ |
| arch_spec (md/yaml/rdl) | 67 | ✅ all |
| mas top-level | 8 | ✅ |
| mas modules 18×6 | 108 | ✅ all (every FSM/MAS/datapath/verification/DFT/tasks) |
| mas interfaces | 8 | ✅ |
| mas.json | 1 | ✅ (Round-A/C1/C2 blocks + tombstone inspected) |
| RDL | 1 | ✅ + **real systemrdl-compiler elaboration attempted (first time ever)** → FAILED (RM-01) |
| schemas + CBB | ~10 | ✅ |
| C1/C2 artifacts | 2 | ✅ (change index only) |
| frozen rtl/gpgpu + rtl/dram | — | ✅ zero git diff re-confirmed |
| .handoff | 4 | ✅ (active clean; residual archived) |

Hash-mismatch: **0**. `verify_mas_outputs` ok=true/124/0 drift/0 missing. Nix self-hash `5c18577cef…` reproducible. Frozen RTL zero diff.

## 2. Machine checks (15/16 PASS — but the 1 FAIL is load-bearing)

```
PASS schema/YAML/JSON valid (6 YAML + mas.json)        PASS 18×6 complete
PASS freshness ok=true/124/0 drift                     PASS Nix self-hash reproducible (5c18577c)
PASS frozen rtl/gpgpu + rtl/dram zero git diff         PASS M10 no live round_b top-level keys
PASS PPA unknown_blocks=9 (machine-counted)            PASS traceability primary_total=75
PASS .handoff residual archived (no stale active)      PASS CRC9 5 golden vectors recompute (V1..V5)
PASS IRQ gate == 2'b10; M07 addr[31:24] decode present  PASS address_map present
PASS mas.json closure_metadata_round_c2 present        PASS .handoff/closed retired artifacts
FAIL RDL elaboration under systemrdl-compiler 1.32.2   ←  RM-01 (HIGH)
```
**Process note (honest)**: the C2 verifier's "CRC9 clean-check residual 0x000" check was a **false PASS** — it only tested V1 (all-zeros, where CRC=0 so the append is trivially 0). Re-testing V2..V5 shows residue-after-append is NON-zero (0x1B7/0x062/0x10A/0x118) → the manifest's `clean_check: 0x000` claim is FALSE (RC-08, confirmed REAL by main-reviewer recompute). Machine-pass must not cover semantic defects; this is the proof.

## 3. CRITICAL findings (3)

### RB-01 — doorbell BRESP has NO single owner; M07 decode cannot route it
**Files**: `mas/M07_axil_ctrl_fabric_1m2s/MAS.md:13,21-22,26`; `arch_spec/ID/address_map.yaml:38-48`; `mas/M05_system_csr/MAS.md:14,210`; `mas/M08_gpgpu_subsystem_wrapper/{MAS:34,106,FSM:30,33}`.
**Defect (two implementations)**: (A) M07 decodes AXI-Lite by `addr[31:24]`, but ALL five CSR windows are `0x4000_xxxx` → `addr[31:24]==0x40` for every one (id_capability 0x40000000, launch_shadow 0x40001000 containing DOORBELL@0x050, completion 0x40002000, status 0x40003000, ras_perf 0x40004000). A single decode value cannot distinguish 5 windows. (B) `address_map.yaml` says DOORBELL owner = `system_csr` (M05); M05 MAS §10 claims to accept the DOORBELL write and emit `doorbell_commit_req_o`; M08 FSM §2 lines 30/33 claim M08 emits the doorbell BRESP. **Two owners, no rule.** If M05 accepts (OKAY) while M08 independently rejects (descriptor incomplete) → torn descriptor; or both emit → double BRESP; or neither → hang.
**Basis**: AMBA AXI-Lite (single BRESP owner per transaction); SYS-053/B.3 doorbell atomicity.
**Impact**: `gpgpu_cmd_csr_adapter` cannot be emitted coherently; the doorbell atomicity contract is unenforceable. Re-opens the C-15/C-13 surface C2 thought it closed.
**Minimal fix**: pick ONE owner. Either (a) M05 slaves the entire CSR aperture, owns the BRESP, and M08 reports accept/reject via a feedback wire M05 blocks on; or (b) split the aperture at `addr[15:12]` (NOT `addr[31:24]`) so launch_shadow→M08 and M08 owns both pulse and BRESP. Either way, replace M07's `addr[31:24]` decode with `addr[15:12]`/`addr[14:12]` + a single-owner invariant assertion.

### RB-02 — IRQ completion source: RDL `hw=r` means HW can never update COMPLETION_VALID; naming mismatch
**Files**: `arch_spec/REG/system_registers.rdl:160-166,220-241`; `mas/M05_system_csr/MAS.md:33,71-73`; `mas/M08_gpgpu_subsystem_wrapper/MAS.md:39,89`.
**Defect (two implementations)**: (A) The RDL IRQ equation uses `COMPLETION_VALID.data[0] && BUFFER_OWNERSHIP==2'b10`. But `COMPLETION_VALID` is `field { hw=r; sw=r; reset=0x0; }` — `hw=r` is HW-READ-only; there is no `hw=w`/`hw=rw` write path. The same defect applies to `COMPLETION_SEQUENCE`, `COMPLETION_CODE`, `RESULT_BYTES`, `INST_CNT_0/1`, all `FIRST_FAULT_*` registers. **A systemrdl-compiler elaboration would emit these as registers with no HW update path → stuck at reset (0) forever** → SW polling sees no completion; the IRQ `COMPLETION_VALID.data[0]` term is structurally stuck-low. (B) M05 MAS §3 names the source `m08_completion_pending_i` (1-bit wire from M08), NOT the CSR field `COMPLETION_VALID`. RDL and MAS disagree on the signal name. (C) M08→M05 sideband is only 1 bit — no path for the 32-bit COMPLETION_SEQUENCE (wf_done_wg_id) or 8-bit code the RDL exposes.
**Basis**: SystemRDL `hw` access property semantics; SYS-048 completion model.
**Impact**: IRQ completion source never asserts in real silicon; generated RAL/RTL will not match the intent. Blocks RTL generation.
**Minimal fix**: (a) declare a `hw=w`/`hw=rw` path with a documented `we`+`nextvalue` driven from an M08 sideband on COMPLETION_VALID/SEQUENCE/CODE/RESULT_BYTES AND widen the M08→M05 sideband to carry the multi-bit payload; OR (b) model the IRQ source as an external input to the RDL `irq_o` expression (not a CSR field read). Reflect consistently in RDL + M05 §3 + M08 §1a.

### RD-01 — mas.json Round-A block carries WITHDRAWN contracts as LIVE siblings (C1 hollow-closure residual)
**Files**: `mas/mas.json:325-356` (`g3_round_a_2026_07_12` block of `axi_mem_fabric_2m1s`).
**Defect**: The Round-A block — a LIVE sibling of `g3_round_c1_2026_07_12` and `withdrawn_round_b_...` (all same level under the M10 module; Round-A has no `_status` field) — describes contracts that C1 explicitly WITHDREW: (a) `orphan_w: "W without AW -> poison + DECERR B + first-fault"` (C1 RVA-06/07 withdrew the orphan-W path entirely); (b) `arbiter_composition: "fixed-priority for TC_RAS/secure, round-robin..."` (C1 withdrew `cbb_fixed_priority`; live form is Q_HIGH=4 + RR); (c) `ports_added: [..., "fabric_fatal_o (out,4)"]` (C1 is 3-bit enum + 1-bit pulse); (d) `scoreboard_entry_width: 25` (C1 is 26, +frozen bit, see RD-02). A linear reader of mas.json encounters the Round-A contract BEFORE the withdrawn container or the C1 FSM.
**Basis**: this is the same hollow-closure failure mode RVDr-01 caught for the Round-B keys — but the Round-A block was missed by C1 and C2.
**Impact**: a downstream consumer (bb-rtl-coder/Genus/future reviewer) may implement the protocol-illegal fabricated-BID orphan-W path, the withdrawn fixed-priority arbiter, or the 4-bit fatal port that C1 was created to remove. Port-width mismatch at integration.
**Minimal fix**: add a `_status` field to the Round-A block marking its orphan_w/arbiter/4-bit-port/25-bit-scoreboard keys "superseded by g3_round_c1_2026_07_12 — provenance ONLY"; OR physically move them into the withdrawn container.

## 4. HIGH findings (4)

### RA-02 — SVA `eventually[0:N]` is the weak eventual operator; BMC + k-induction cannot soundly prove it
**Files**: `mas/M10_axi_mem_fabric_2m1s/MAS.md:170-175,212`; verification §5.3.
**Defect**: the bounded-service SVA uses `(eligible_opp && waiter) |-> ##0 eventually[0:BND] granted`. SystemVerilog `eventually[N:M]` is the WEAK bounded eventual (IEEE 1800-2017 §16.12.7); it is a liveness property that BMC+k-induction (the OI-M10-ARB-BSV-01 method) cannot soundly discharge. The ghost counter `awar_opp_cnt` is provided but is NOT used as the bound-measuring time base.
**Impact**: when OI-M10-ARB-BSV-01 is opened, JasperGold will either vacuously-pass or refuse to k-induct; the TARGET→proven transition silently fails or is mis-reported.
**Minimal fix**: rewrite as a strong/opportunity-indexed property using the ghost counter as the time base, OR convert to a safety property (fault if a continuously-eligible window exceeds 5 opportunities).

### RC-08 — CRC9 "clean-check = 0x000" claim is mathematically FALSE for the frozen direct-CRC convention
**Files**: `mas/interfaces/hipi_external_paif_flit.yaml:111,144`; `mas/M11_hipi_endpoint/FSM.md:110,116`; `datapath.md:13`.
**Defect**: the profile claims `residue_after_append = 0x000 (clean-check)`. **Main-reviewer recompute (confirmed): residue-after-append is NON-zero for V2..V5** (0x1B7/0x062/0x10A/0x118). The 5 golden vectors match the DIRECT CRC convention; the clean-check-zero property belongs to the AUGMENTED convention. The two are inconsistent. (The C2 verifier missed this — it tested only V1 where CRC=0 makes the append trivially 0.)
**Impact**: an RTL implementer writing the RX checker as `crc9(field+crc)==0` (a reasonable literal reading of the claim) rejects 100% of valid Flits → infinite ARQ replay → FATAL at first link-up.
**Minimal fix**: remove the `clean_check`/`residue_trick` lines; specify RX as DIRECT comparison: recompute CRC9 over the 389-bit field, compare to received `tail[8:0]`. (No residue-after-append property is needed.)

### RC-04 — LINK_DOWN recovery timer (clk_sb) → link FSM (clk_hipi) has an unstated CDC
**Files**: `mas/M11_hipi_endpoint/MAS.md:43,67`; `FSM.md:34,38,39`; `datapath.md:5`.
**Defect**: `link_down_recovery_count_q` is a 13-bit counter in **clk_sb** (250 MHz), but the link FSM that compares `count==4096` runs in **clk_hipi** (500 MHz); the two roots are asynchronous. No 2FF/handshake documented. M11 datapath §5 says "None directly inside M11" — silently skipping this crossing.
**Impact**: metastability on the timeout compare; the "~16µs" bound is observed from clk_hipi as 8192±2 cycles (fuzzy); `assert_m11_link_down_recovery_bounded` unverifiable.
**Minimal fix**: move the counter to clk_hipi (use 8192 cyc ≈ same interval), OR add a documented 2FF synchronizer, OR move the whole LINK_DOWN FSM to clk_sb.

### RM-01 (main-reviewer) — RDL FAILS systemrdl-compiler elaboration; brace-count was false confidence
**Files**: `arch_spec/REG/system_registers.rdl` (whole file).
**Defect**: the canonical OSS SystemRDL reference parser (systemrdl-compiler 1.32.2, installed this round) **rejects** the RDL with parse errors: `addrmap NAME @ ADDR { }` and `reg NAME @ ADDR { field{} }` (one-identifier-with-inline-offset) and the `package NAME { ... } endpackage` wrapper are all non-standard SystemRDL 2.0 forms — the grammar expects `addrmap NAME { }` (root) or two-name instance forms. The Round-C2/C1 "RDL braces 180/180" check passed but is NOT elaboration. **PeakRDL NOT CHECKED** (not installed on PATH). No real elaboration against any tool is on record.
**Basis**: systemrdl-compiler is the named canonical elaborator (directive §3); the file's own header claims it is the "SOLE generatable single-source."
**Impact**: `rtl/generated/csr/*` and `verif/ral/*` cannot be produced from this file by systemrdl-compiler/PeakRDL as written; the single-source claim is unverified. Severity is HIGH (not CRITICAL) because a different/commercial elaborator might accept the syntax — but none has been demonstrated, and the directive specifically named these two tools.
**Minimal fix**: rewrite the RDL in standard SystemRDL 2.0 (root `addrmap NAME { }`, two-name instance form `addrmap/reg TYPE INST @offset;` or anonymous-root instances), re-run systemrdl-compiler until it elaborates clean. If a different elaborator is intended, name it and demonstrate a clean elaboration.

## 5. MEDIUM findings (≈19, condensed)

| ID | file:line | defect (condensed) |
|---|---|---|
| RA-01 | M10 MAS:47, DFT:15, tasks:25, datapath:57 | scoreboard width prose=26 / field-sum=28 / DFT=25 — three numbers |
| RA-03 | M10 MAS:79 vs 147-148 | §5 prose "grant-eligible" dropped from SVA `eligible_opp_this` |
| RA-04 | M10 MAS:80,103; FSM:382 | "at most one HIGH" asserted not enforced; two-HIGH case has no rule/bound |
| RA-05 | M10 MAS:77,102; verif:64 | quota re-arm "ONLY on forced-grant handshake" deadlocks if EQUAL de-asserts VALID |
| RA-07 | M09 FSM:39-57 | 1860 ignores 5-channel parallel contention, B-channel reverse backpressure; "+4" asserted |
| RA-12 | M10 verif:27 vs 59 | `assert_m10_forced_grant_fairness_6` duplicates `_23` — same property, two IDs |
| RB-03 | RDL:167-171; M05 §3 | BUFFER_OWNERSHIP `hw=rw; sw=r` — no named writer; who transitions HOST_OWNED? IRQ may stick |
| RB-04 | M08 MAS §2 | reserved=0/zero-extension contract not re-stated at the M08 consumer (only in RDL header) |
| RB-05 | M08 MAS §1a; M05 datapath §4 | M08(clk_gpgu)→M05(clk_sys) sidebands have NO documented CDC synchronizer |
| RB-06 | descriptor yaml:418-428 | descriptor_complete omits WF_SIZE power-of-2, START_PC/BASEADDR alignment, addr overflow checks |
| RC-01 | M11 FSM:75; yaml:243 | ack_lag_guard=16 asserted as a sum, not bounded per-component (width-conv alone=8) |
| RC-02 | M11 FSM:73; verif:47 | query-before-evict needs storage-type contract (single-port SRAM can't do it in 1 cyc) |
| RC-03 | M11 MAS:44,80; yaml:167 | link_epoch "M02 source" is wrong — M02 first-live=0x0002; M11 owns its own link_epoch_q |
| RC-06 | M11 FSM:38 | recovery success depends on PHY blackbox "retrain_success" signal that is unspecified |
| RC-11 | M14 FSM:88 | thermal oscillation WARN_L1↔THROTTLE_L2 can starve the die indefinitely without reaching FATAL |
| RC-12 | M14 tasks:20 | stale `THERMAL_THROTTLE_FATAL_C` name after RVC-08 split |
| RC-16 | d2d_traffic_class:36 | TC_CTRL "highest priority" contradicts A.5 (TC_RAS strict-highest) |
| RD-02 | mas.json:344 vs 405 | Round-A scoreboard 25b vs Round-C1 26b both live |
| RD-03 | ppa_budget (9 blocks) | PPA bookkeeping not updated for 528-dedup, 349b snapshot, M10 scoreboard/arbiter, drain/fatal, thermal-split, arq/link-recovery logic |

## 6. LOW findings (≈20, condensed)

RA-06 (§5.4 1-cycle grant latency hand-wave) · RA-08 (M12 7428 unit conflation beat-vs-transaction) · RA-09 (aw_boost_req vs force_grant slot-reservation conflict) · RA-10 (PROTOCOL bucket bundles 5 causes — acceptable per Decision 1) · RA-11 (epoch_handoff_fatal cause-field encoding unspecified) · RB-07 (M05 tasks:30 stale "RDL output first_fault_clear_req") · RB-08 (FIRST_FAULT_CLEAR same-cycle-new-fault race undefined) · RB-09 (BRESP timing vs M08 accept/reject feedback wire missing) · RC-05 (FATAL priority over RETRAIN stated only for LINK_DOWN branch) · RC-07 (~16µs is actually 16.384µs) · RC-09 (order_blocked latch-clear boolean not pinned) · RC-10 (tRFC=32c=64ns is a placeholder vs real ~140-175c) · RC-13 (refresh-collide write=DECERR vs read=SLVERR asymmetry) · RC-14 (M18 fpp_clear_fatal_i source not pinned to M05) · RC-15 (FRAME_END low-12 reserved-must-be-zero undocumented) · RD-04 (OI-M10-AW-W-GATE-01 referenced 3× but absent from open_item_ledger) · RD-05 (OI-M10-FAIRNESS-PROOF.required_input cites withdrawn cbb_fixed_priority) · RD-06 (M04 cold-POR re-sample vs LOCKED one-way-fuse ambiguity) · RD-07 (M02 fault_during_drain/alive_recover lack the RVC-07 local-terminal treatment) · RD-08 (round_b ppa_unknown_block_count=8 stale; superseded by 9).

## 7. What IS substantively closed (independently re-verified, not trusted)

- C1 M10 fairness restructure (Q_HIGH=4, opportunity-bound, slot reservation) ✓ — modulo RA-02/03/04/05
- C1 no-B-without-AW + no fabricated BID ✓ — Reviewer A
- C1 M09/M12 drain FSM EPOCH_OK/DRAIN/FATAL cold-POR-only ✓ — modulo RA-07/08 (derivation gaps)
- C1 fatal-cause enum byte-identical across 6 files ✓ — Reviewer A
- C1 M14 8W capacity contract ✓ — Reviewer D
- C2 19/19 GPU↔CSR bijection (exact widths, 349b snapshot arithmetic) ✓ — Reviewer B + main-reviewer recompute
- C2 wrapper-meta non-overlap (0x08x), reserved-bit semantics, RESP freeze, RDL no fake outputs ✓ — Reviewer B
- C2 dedup depth 528 DERIVED (real number, supersedes ≥512) ✓ — modulo RC-01 (component bounds)
- C2 sequence-wrap + link_epoch-never-zero invariants ✓ — modulo RC-03 (source attribution)
- C2 CRC9 6-param profile + 5 golden vectors (V1..V5 CONFIRMED) ✓ — modulo RC-08 (clean-check claim)
- C2 LINK_DOWN bounded recovery (not FATAL-only) ✓ — modulo RC-04 (CDC)
- C2 arq→link M11-internal `arq_drain_complete` (no top-level port) ✓ — Reviewer C
- C2 M18 two-exit + legal-zero-data, M02 local terminal, M14 thermal split, M15 detect/wait/respond ✓ — Reviewer C/D
- C2 traceability by_domain sum=75 (advisory separate) ✓ — Reviewer D re-aggregation
- C2 PPA block count 10/1/9 ✓ — Reviewer D machine-count
- governance: idea authority clean, .handoff active clean, frozen RTL zero diff ✓ — Reviewer D

The C1/C2 work is REAL where it is real. The defects above are the residual/h freshly-introduced surface a ruthless independent review must find.

## 8. Severity summary + gate computation

| severity | count | gate effect |
|---|---|---|
| CRITICAL | **3** (RB-01, RB-02, RD-01) | harness FAILS (must be 0); strict FAILS |
| HIGH | **4** (RA-02, RC-04, RC-08, RM-01) | harness FAILS (must be ≤2); strict FAILS |
| MEDIUM | ≈19 | — |
| LOW | ≈20 | — |

- **harness gate** `critical==0 AND high<=2` → **FAIL** (3 / 4)
- **project strict gate** `critical==0 AND high==0` → **FAIL** (3 / 4)

## 9. Top blockers (must resolve before any `ready-for-rtl`)

1. **RB-01 doorbell BRESP ownership + M07 decode** — the C2 RVD-02 pulse-decode fix moved the pulse to M05 but did NOT resolve who slaves the DOORBELL write and owns its BRESP; M07's `addr[31:24]` decode is broken for the aperture. Re-opens C-13/C-15.
2. **RB-02 IRQ completion `hw=r` + naming** — the generated RAL/RTL will have no HW update path for completion CSRs; IRQ never fires; RDL↔MAS signal-name mismatch.
3. **RD-01 mas.json Round-A hollow-closure residual** — the live Round-A block still describes the withdrawn orphan-W/fixed-priority/4-bit-fatal contracts.
4. **RC-08 CRC9 false clean-check claim** (C2-introduced) — RX written literally FATALs at link-up.
5. **RM-01 RDL not elaborable** by the named canonical tool — single-source claim unverified.
6. **RA-02 weak SVA** — OI-M10-ARB-BSV-01 cannot honestly close.
7. **RC-04 LINK_DOWN CDC** — metastability on the recovery timer.

## 10. Verdict + stop point

**NOT READY.** 3 CRITICAL + 4 HIGH. Both gates FAIL. **`ready-for-rtl` is NOT opened.** No handoff opened/closed, no residual ledger written, no RTL/spec/`.claude/**` modified. Stop at the **G3 user gate** — awaits user decision on a directed Round C3 (priority: RB-01 doorbell owner, RB-02 IRQ hw=r, RD-01 mas.json Round-A tombstone, RC-08 CRC clean-check withdrawal, RM-01 RDL syntax conformance; then RA-02 SVA, RC-04 CDC, the MEDIUM/LOW tail). Per the iteration policy, a re-review after C3 is a separate round requiring user authorization.
