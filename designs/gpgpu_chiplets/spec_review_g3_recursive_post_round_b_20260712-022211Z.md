---
title: "GPGPU Chiplets — G3 Recursive Ruthless Spec Review (post-Round-B)"
type: spec-review-report
scope: G3_MAS (recursive, all inputs, independent re-audit)
role: ruthless
design: gpgpu_chiplets
created: 2026-07-12T02:22:11Z
reviewer: main agent (machine checks + governance + aggregation) + 4 parallel independent reviewers (A fabric/formal · B CDC/TSV/HIPI · C FSM-completeness · D CSR/GPU/DFT/clock)
inputs_read: 210+ (idea 13, PRD 1, arch_spec 67, mas top-level 8, 18×6 modules 108, interfaces 8, mas.json 1, RDL 1, schemas 2, CBB contracts, 5 prior review/fix artifacts, frozen GPU.sv + rtl/dram, .handoff)
hash_mismatch: 0 (inputs[] 0 drift / 0 missing; outputs[] verify_mas_outputs ok=true; Nix self-hash verified)
pass_predicate_harness: "critical==0 AND high<=2"
pass_predicate_strict: "critical==0 AND high==0"
prior_closed_reused: false  # Round A/B "RESOLVED" claims were NOT trusted; every closure re-verified live
---

# G3 Recursive Ruthless Spec Review (post-Round-B) — gpgpu_chiplets

> Read-only review. No PRD/ARCH/MAS/idea/RTL/handoff modified. No fix, no auto-retry, no residual ledger, no handoff open/close.
> The Round A/B fix artifacts were used ONLY as a change index. Every "RESOLVED" claim was re-verified against the live file. (Prior rounds had a hollow-PASS where 47/63 artifacts were missing — that trust error is not repeated here.)

## STRICT VERDICT: **NOT READY** — CRITICAL=9, HIGH=10, MEDIUM=13, LOW=6

Both gates FAIL.
- **harness gate** (CRITICAL==0 AND HIGH<=2): **FAIL** (9 CRITICAL, 10 HIGH).
- **project strict gate** (CRITICAL==0 AND HIGH==0): **FAIL**.

**Machine layer is GREEN** (schema/YAML/JSON/RDL/18×6/freshness/frozen-rtl all pass; 0 active stale-value contracts). **The semantic layer does NOT pass.** Rounds A+B substantively closed the original 15 CRITICALs (independently re-verified: 25b sideband ✓, TSV 2342/tagged-write-completion ✓, HIPI seq-on-wire + dedup ✓, 46-port GPU boundary ✓, RDL reset= ✓, M03/M13/M16/M17/M18 FSM terminals ✓) — but the fixes **introduced new defects**, concentrated in the Round-B M10 fabric work (7 CRITICAL) and the M09/M12 drain (2 CRITICAL). **Do NOT open `ready-for-rtl`.** A directed Round C fix round is required.

## 1. Input coverage manifest

| category | files | read |
|---|---|---|
| idea (md+json) | 13 | ✅ all (incl. git-diff authority audit) |
| PRD | 1 | ✅ |
| arch_spec (md/yaml/rdl) | 67 | ✅ all (SYS 37 md + 29 yaml + 1 rdl) |
| mas top-level | 8 | ✅ (mas.md/plan.md/module_tree.md/fsm/datapath/verif_plan_seed/dft_plan_seed/.adapter_notes) |
| mas modules 18×6 | 108 | ✅ all 108 (every FSM/MAS/datapath/verification/DFT/tasks read) |
| mas interfaces | 8 | ✅ all (incl. new gpu_host_req_descriptor.yaml) |
| mas.json | 1 | ✅ |
| schemas + CBB contracts | ~10 | ✅ (mas.schema, idea.schema, wiki/cbb/* cited) |
| prior review/fix artifacts | 5 | ✅ (as change index only) |
| frozen rtl/gpgpu + rtl/dram | 305 | ✅ GPU.sv port-extracted; rtl/dram blackbox |
| .handoff | 4 | ✅ (active residual + log + 2 closed) |

Hash-mismatch: **0**. Every inputs[]/outputs[] sha256 matches disk; Nix self-hash verified; verify_mas_outputs ok=true, checked=124, drift=[], missing=[].

## 2. Machine checks (all GREEN — but schema-valid ≠ semantically valid)

- idea + mas + parsed_idea schemas OK · mas.json vs mas.schema.json OK
- 36+ YAML valid · mas.json + parsed_idea JSON valid · RDL braces 170/170
- `verify_mas_outputs.py` ok=true, checked=124, drift=[], missing=[]
- 18 module dirs × 6 files = 108; 0 missing
- inputs[] 0 drift / 0 missing · outputs[] 0 drift · Nix self-hash verified
- active stale-value scan: **0 semantically-active stale contracts** (11 grep hits are all historical superseded-value documentation: `superseded_prior_values:` lists, "2280 → 2342" transition notes, and the Round-B summary's own description of what it corrected)
- frozen `rtl/gpgpu/**` + `rtl/dram/**`: zero git diff
- **The machine layer passes; the semantic layer (9 CRITICAL + 10 HIGH) does not.**

## 3. CRITICAL findings (9)

| ID | file:line | defect (two conflicting RTL interpretations / precise defect) | basis | impact | minimal fix |
|---|---|---|---|---|---|
| **RVA-01** | `mas/M10_*/MAS.md:33,61,65,79,153`; `FSM.md:52`; `mas/mas.md:48`; `dual_axi_fabric_contract.md:41`; `axi_channel_ownership...:67` | "bounded-service **proven** at spec altitude" stated as present-tense fact in 6 locations, CONTRADICTED by "NOT yet proven, OBLIGATION" on the same assertion (`OI-M10-ARB-BSV-01`). Two live readings: RTL engineer treats 24583 as a verified constant + writes the SVA as a hard assert vs. treats it as an unproven target. | SYS-047; Round-B §6 "no fake-proof" — violated by the artifact it claims closed. | JasperGold fails the SVA with no pre-agreed fallback; implementer writes wrong code. | Strip "proven" → "bounded-service TARGET (finite-bound sketch §5.4; formal proof OBLIGATION OI-M10-ARB-BSV-01, NOT yet proven)" everywhere. |
| **RVA-02** | `mas/M10_*/MAS.md:99-127` (SVA) | The bindable SVA `M10_ARB_BOUNDED_SERVICE` is semantically wrong: no `assume` antecedent for the VALID-stable/registered-grant preconditions (too strong — fails spuriously on any precondition violation), AND `awar_wait_cnt` resets on any `!aw_active` gap so under backpressure the counter resets and the bound is never enforced (vacuous). | SYS-047; SYS-055; AMBA VALID-stable. | Formal-proof OBLIGATION cannot close on this text — fails or passes vacuously. | Add the antecedent `assume` block + make the counter monotonic-latched OR change to `eventually[0:BND] granted` bounded-event form. |
| **RVA-03** | `mas/M10_*/MAS.md:137-141` | Math sketch conflates "HIGH grants" with "cycles"; `EQ_MAX_RIVAL_PER_AGE_CYCLE=1` is load-bearing but never justified; two decomposition formulas (§5 line 77 vs §5.4 line 143) both yield 7 by restating the same intuition, not by derivation. | SYS-047 (bound must be derivable). | Bound asserted not derivable; if `NumReq` widens or the term is mis-implemented, the hardcoded 7 silently masks a starvation regression. | Add the structural justification (`=1` follows from `NumReq=2`); delete the redundant formula or define `Q_HIGH_MAX_SERVICE`. |
| **RVA-04** | `mas/M10_*/MAS.md:79,145-148` | The 24576-cycle "OS_drain_bound" assumes sequential drain (24×1024) but the 24 per-slot timeouts fire in parallel (≤1024); and the bound ignores the saturated-scoreboard **refill race** (a freed slot immediately refilled by a rival before the waiter wins). Adding the unsaturated 7 + saturated 24576 is presented as "tight under pathological load" — false. | SYS-047. | The 24583 baked into `M10_ARB_BOUND_TOTAL` (7 occurrences) can be exceeded by the refill race; SVA fails, no analysis. | Use parallel-drain bound; analyze refill race explicitly; restate "tight" as "loose upper bound"; update all 7 occurrences. |
| **RVA-05** | `mas/M10_*/MAS.md:72,89` | Q_HIGH quota re-arm rule ambiguous: (A) disarm until an EQUAL turn is consumed (an EQUAL txn can take 1024 cyc → HIGH rival waits ~4100, not 7) vs (B) disarm exactly 1 cycle regardless of EQUAL. The §5.4 proof assumes (B); the §5.2 text supports (A). Two readings → different `W_max_awar`. | SYS-047. | Implementer picks one; verifier tests the other; bound 7 holds only under (B). | Freeze one (recommend B: 1-cycle re-arm), encode as saturating counter + assertion. |
| **RVA-06** | `mas/M10_*/FSM.md:99-108` | Orphan-W synthetic B **fabricates a BID that collides with the real ID pools** (low-nibble 0xF → GPGPU 0x0F / HIPI 0x17, both live IDs at 16/8 OS). AXI4 B requires BID tied to an AW; a fabricated B with no AW is protocol-illegal and can complete the WRONG in-flight transaction (spurious DECERR for a real txn → silent-corruption precursor / double completion). | SYS-051; SYS-009; AMBA AXI4 BID-must-match-AW. | Real collision: master observes spurious DECERR for an in-flight write, or double-completes. | Reserve a synthetic BID outside both pools (e.g. 0xFF or per-master 0x1F/0x1E); document in `axi4_1024_project.yaml` §B; M08/M12 adapters recognize it. |
| **RVA-07** | `mas/M10_*/MAS.md:170-175`; `FSM.md:149-166` | W-gate + orphan-W timeout + AW-backpressure **DEADLOCK / spurious fatal** under scoreboard saturation: `W_GATE_ORPHAN_THRESHOLD=8` is derived from the *unsaturated* `W_max_awar=7`, but the same MAS admits the AW can wait up to 24583 cyc when saturated. A valid W whose AW is merely CDC-delayed (not absent) gets misclassified orphan-W at cycle 8 → DECERR B for an ID with no AW yet → master fatal. | SYS-009; SYS-051; SYS-047 (8 < 24583). | Permanent deadlock/fatal under exactly the saturation scenario where the W-gate matters. | Either raise the threshold to the saturated bound, OR change escalation to "AW-priority-boost" (force-grant the waiter's AW) instead of synthesizing a terminal. |
| **RVC-01** | `mas/M09_gpgpu_mem_cdc_bridge/FSM.md:21-27` | `reset_epoch_handoff` DRAIN state has **no timeout, no FATAL, no poison arc** (the sibling M13 has `EpochHandoffDrainTimeoutCycles=32 → EPOCH_FATAL`; M09 does not). If M10 backpressures a B/R channel indefinitely, M09 DRAIN never exits → warm-reset deadlock. | SYS-015; top-level §7; M13 reference shape. | First warm-reset with a backpressured B-channel hangs the system. | Add `DrainTimeoutCycles=32` + `DRAIN_TIMEOUT_FATAL` (cold-POR exit) mirroring M13; add assertion + directed test. |
| **RVC-02** | `mas/M12_hipi_mem_cdc_bridge/FSM.md:20-28` | Identical to RVC-01 for M12 (128-deep W/R FIFO → even longer drain, still unbounded). | SYS-015; top-level §7; M13 reference. | Every transient C-07 link glitch that routes through M12 becomes a system deadlock instead of a recoverable FATAL. | Mirror M13's epoch-handoff drain-timeout FATAL shape verbatim. |

## 4. HIGH findings (10)

| ID | sev | file:line | defect | fix |
|---|---|---|---|---|
| **RVA-08** | HIGH | `mas/M10_*/FSM.md:155`; `datapath.md:39` | W-gate backpressure risk: WVALID/WREADY combinational loop possible on the W channel (the `assert_no_combinational_ready_loop_8` is scoped to the arbiter, not the W mux). Not stated that WREADY_N is registered. | Add W-channel no-loop assertion; state WREADY_N registered (SYS-055). |
| **RVA-09** | HIGH | `mas/M10_*/FSM.md:155-160`; `datapath.md:38-41` | `w_gate_for_owner[N]` specified as combinational (datapath §7) AND as a registered FSM state (§10) — two implementations with different timing/SVA results. | Pick combinational (wire from scoreboard state); convert FSM to monitoring-only. |
| **RVA-10** | HIGH | `mas/M10_*/MAS.md:39`; `FSM.md:113-119` vs `31-41` | WLAST-stall watchdog (256 cyc → SLVERR) and per-slot timeout (1024 cyc → DECERR/SLVERR) can both fire on the same slot → two different synth terminals → violates `assert_m10_synth_terminal_unique_per_slot_13`. | Freeze per-slot `count_q` on first synth; add `assert_m10_timeout_count_freezes_on_synth_27`. |
| **RVA-11** | HIGH | `mas/M10_*/MAS.md:23,157-163`; `FSM.md:18` | `fabric_fatal_o[3]` shared between firewall-reserved (2'b11, a security event) and orphan-W (a protocol event) — cause bitmap not disjoint; M05 first-fault cannot distinguish. | Widen to 5 bits OR add a 2-bit `fabric_fatal_cause_o` sideband. |
| **RVB-01** | HIGH | `mas/M14_*/MAS.md:30,39`; `tasks.md:46`; vs M10 (24 OS) | M14 write_completion pending-tag table is depth **8** but M10 allows **24** concurrent AW into the same slave. Two readings: (I) M14 backpressures awready at 8W-full (undocumented) vs (II) M14 accepts a 9th AW and overflows the tag table → corrupts "no speculative B". | Freeze (I): state awready=0 at 8W-full; add `assert_m14_awready_low_at_8w_full`. |
| **RVB-02** | HIGH | `hipi_external_paif_flit.yaml:139-148`; `M11/FSM.md:69-81` | Dedup cache eviction race not closed: ACK-sent + window-advanced + late-duplicate-arrives on the same cycle — query-vs-evict priority undefined → (I) evict-first re-executes the side effect (SYS-053 break) vs (II) query-first returns cached then evicts. | Define relative order (query before evict) in the FSM table; add boundary test. |
| **RVC-03** | HIGH | `mas/M11_*/FSM.md:34,36-37` | `READY→sideband_lost→LINK_DOWN "transition to FATAL if not recovered"` presupposes a LINK_DOWN→recovery arc, but the only LINK_DOWN arc is →FATAL. Dead "if not recovered" text; two readings (recovery intended-and-omitted vs vacuous). | Delete the qualifier + test cold-POR-only, OR add a bounded `LINK_DOWN→SIDEBAND_ALIVE` recovery arc. |
| **RVC-04** | HIGH | `mas/M11_*/FSM.md:60,62` vs `21-37` | arq FSM DRAIN-exit "→ LINK_DOWN" but the link FSM §2 has NO arc driven by an arq signal — `arq_drain_complete` port/coupling undefined. `assert_m11_arq_retry_semantics_9` unprovable; `m11_arq_retry_exhaustion` hangs. | Add `READY|arq_drain_complete_i→LINK_DOWN` to the link FSM + the port. |
| **RVD-01** | HIGH | `gpu_host_req_descriptor.yaml:50-323` vs `system_registers.rdl:84-106` | **Descriptor↔RDL offset/name mismatch**: 15 conflicting register slots (KERNEL_ASID@0x014 vs RDL KERNEL_SIZE_3D_0, etc.); 6 descriptor csr_names not in RDL at all (VGPR_SIZE_PER_WF, SGPR_SIZE_PER_WF, PDS_SIZE_PER_WF, GDS_SIZE_TOTAL, CSR_KNL, ASID). bb-rtl-coder cannot emit a coherent `gpgpu_cmd_csr_adapter` — every launch corrupts the descriptor. | Reconcile to ONE mapping; rewrite RDL `launch_shadow_window` to match descriptor (or vice-versa); carry the resolved map in mas.json. |
| **RVD-02** | HIGH | `system_registers.rdl:107-119,146-159` | RDL pulse outputs `doorbell_commit_req` / `first_fault_clear_req` are **commented out** (`// output ...`), not actual field definitions — yet M05/M08 reference them as RDL-generated. The generated RAL will lack them. | Either uncomment as RDL output properties, OR move the pulse-decode contract to MAS/FSM and delete the "RDL generates two outputs" claim. |

## 5. MEDIUM findings (13)

| ID | file:line | defect (condensed) |
|---|---|---|
| RVA-12 | `M10/MAS.md:74,172` | `W_GATE_ORPHAN_THRESHOLD=8` derived from unproven `W_max_awar`; not linked as a constraint — if the proof revises the bound, the threshold silently goes inconsistent. |
| RVB-03 | `hipi_external_paif_flit.yaml:107,140`; `M11/datapath.md:31` | Dedup cache capacity "≥512" lacks an RX-side worst-case-occupancy derivation (in-flight + ACK-ack lag); `assert_m11_rx_dedup_cache_depth_13` claimed but not proven. |
| RVB-04 | `hipi_external_paif_flit.yaml:118-124` | Sequence wraparound only argued by half-space margin (512≪32768); no TX-side "no wrap unless in-flight==0" invariant — stale-entry aliasing at the 65535→0 boundary unproven. |
| RVB-05 | `hipi_external_paif_flit.yaml:87`; `hipi_standard_profile_matrix.yaml:47` | CRC9 poly 0x119 stated but initial value / reflect-in / reflect-out / final-xor UNFROZEN — 4 implementer DOF → TX/RX mismatch = 100% CRC fail = infinite replay → FATAL every link bring-up. |
| RVC-05 | `M18/FSM.md:53-54` | `FRAMING_ERROR_FATAL` "SOLE exit" contradicted by the authorized-clear arc on the next line; "SOLE" vs two-exits. |
| RVC-06 | `M11/FSM.md:37` | LINK_DOWN→FATAL bound ("recovery within bound") unquantified in §2; the assertion binds to a 500-cyc parameter not named in the FSM. |
| RVC-07 | `M02/FSM.md:54-56` | `order_blocked` arc relies on M03 C-04 to escalate; M02 itself stays in `StateAsserted` with no local terminal → if M03/M05 path is jammed, silent POR hang. |
| RVC-08 | `M14/FSM.md:80-81` | `THROTTLE_L2_FATAL` overloaded as both "throttle awaiting recovery" and "latched fatal"; the latch is not observable from the FSM state. |
| RVD-03 | `system_registers.rdl:196-200` vs `M05/MAS.md:58-73` | IRQ equation: RDL gates `completion_pending` by `BUFFER_OWNERSHIP!=2'b10`; MAS M05 port `m08_completion_pending_i` doesn't state the gate — IRQ may stick after host ack. |
| RVD-04 | `M05/FSM.md:60-82`; `MAS.md:128` | DECERR/SLVERR RESP encoding self-contradiction (MAS §7 says "SLVERR=2'b10 and DECERR=2'b11" then "same encoding 2'b11"). |
| RVD-05 | `ppa_budget.yaml:164-186` | Unknown-block count label says "8" but the list enumerates 9; `claim_boundary` also says 8; `blocks[]` has 10 entries. Reconciliation off by one. |
| RVD-06 | `requirement_traceability.yaml:756-767` | `by_domain` counts don't reconcile (DFT labeled 5/listed 6; IO labeled 14/listed 20); mixing "advisory" overlaps with auditable maturity counts risks downstream orphan gaps. |
| RVG-02 | `.handoff/spec_review_residual.md` (whole) | **Stale active artifact**: claims "G3 MAS PASS (critical=0, high=2)" tied to the hollow `spec_review_mas_v2.md`, predates the recursive review (15 CRIT) + Round A/B; still uses legacy `system_csr_debug_status`. Creates state ambiguity for any downstream agent reading `.handoff/`. |

## 6. LOW findings (6)

| ID | file:line | defect (condensed) |
|---|---|---|
| RVB-06 | `d2d_transport_profile.md:99`; `M11/FSM.md:38` | FATAL→RESET bumps `link_epoch` by an un-frozen "increment"; if it wraps to 0x0000 (reserved uninitialized) a later RETRAIN replay could match a stale epoch. |
| RVC-09 | `M18/FSM.md:78-79` | RUNT detection: a legal 0-data frame (SYNC→END) may be classified SYNC_LOST → FATAL. |
| RVC-10 | `M15/FSM.md:33` | `REFRESH_COLLIDE` trigger "collision reported via resp channel" mixes a wait-condition with an action (per-bank FSM should transition on its own tRFC). |
| RVD-07 | `clock_generation_and_test_clock_contract.md:48-102` | Shared-PLL bootstrap documented closed (H-04 OK); only residual tail is physical post-route timing (OI-CLK-002/004). Informational — not a defect. |
| RVD-08 | `system_registers.rdl:86-87` vs `gpu_host_req_descriptor.yaml:65-87` | CSR field width inflation (NUM_WF 8b vs GPU 4b; WF_SIZE 8b vs 6b; LDS_SIZE_TOTAL RDL 16b vs GPU 18b) — adapter slice/extend strategy not stated. |
| RVG-01 | `idea/` (5 files uncommitted) | idea/ has 5 uncommitted edits — all AUTHORIZED (HIPI no-ECC solidification per user directive + M05 `system_csr` canonical-name unification + 1 whitespace JSON reformat). NO unauthorized architectural reverse-rewrite. Recommend commit for provenance. Clean bill. |

## 7. Governance audit (directive items 9 & 10)

- **idea git diff + authority provenance**: 5 uncommitted idea edits inspected in full. ALL are authorized (HIPI no-ECC per the user's explicit directive "将这一信息固化到...所有本地文档内"; M05 `system_csr_debug_status`→`system_csr` per the G3 atomic rename; one whitespace-only JSON indent). **No unauthorized architectural reverse-rewrite.** RVG-01 (LOW): commit for clean provenance.
- **`.handoff/spec_review_residual.md`**: STALE ACTIVE artifact (RVG-02, MEDIUM). Claims a superseded "G3 MAS PASS" from the hollow `spec_review_mas_v2.md` (the same hollow-PASS the prior recursive review invalidated). Still references legacy `system_csr_debug_status`. Creates state ambiguity. `.handoff/closed/` correctly holds the 2 retired `ready-for-rtl` handoffs; the residual is the only stale active artifact.

## 8. Severity summary + gate computation

| severity | count | gate effect |
|---|---|---|
| CRITICAL | **9** | harness FAILS (must be 0); strict FAILS |
| HIGH | **10** | harness FAILS (must be ≤2); strict FAILS (must be 0) |
| MEDIUM | 13 | — |
| LOW | 6 | — |

- **harness gate** `critical==0 AND high<=2` → **FAIL** (9 / 10)
- **project strict gate** `critical==0 AND high==0` → **FAIL** (9 / 10)

## 9. Top blockers (must resolve before any `ready-for-rtl`)

1. **M10 fabric — 7 CRITICAL**: the Round-B bounded-service/W-gate closure is internally contradictory ("proven" vs "obligation"), the SVA is unprovable as written, the bound math is unjustified + ignores the refill race, the Q_HIGH re-arm is ambiguous, the orphan-W synthetic B collides with live AXI IDs (protocol-illegal), and the W-gate + 8-cycle orphan threshold DEADLOCKS under the spec's own saturated-scoreboard bound (8 < 24583). (RVA-01..RVA-07.)
2. **M09/M12 drain — 2 CRITICAL**: the C-09 epoch closure for M09/M12 left the `reset_epoch_handoff` DRAIN with no timeout/FATAL (the sibling M13 has it) → warm-reset deadlock. (RVC-01/02.)
3. **CSR/RDL — 2 HIGH that break the adapter**: descriptor↔RDL offset/name mismatch across 15 slots + 6 missing CSRs (RVD-01) and RDL pulse outputs commented-out (RVD-02) → `gpgpu_cmd_csr_adapter` cannot be emitted coherently (re-opens the C-15/C-13 surface).
4. **HIPI exactly-once residual — 2 HIGH + the CRC-parameter DOF (MEDIUM)**: dedup eviction race (RVB-02), M11 arq→link coupling undefined (RVC-04), and CRC9 init/reflect/final-xor unfrozen (RVB-05) — the last alone guarantees 100% CRC fail at every link bring-up.

## 10. What IS substantively closed (independently re-verified, not trusted)

- C-01 25b sideband (hand-summed 126/1178/35/126/1060) ✓ — Reviewer B
- C-02 TSV 2342 (1228+1114 hand-summed) + tagged write-completion + ecc16/thermal40/addr-canonical + pin 2645 ✓ — Reviewer B
- C-11 HIPI seq on-wire payload[383:368] + 46B user + CRC9 covers 389 bits ✓ — Reviewer B
- C-15 46-port GPU boundary (port-by-port vs frozen GPU.sv) ✓ — Reviewer D
- C-03/C-05/C-06 M03 LOCKED_FAIL_STOP + M13/M16 reset_epoch_handoff FSMs ✓ — Reviewer C
- M17 scan-abort vs MBIST-FAIL disjoint, M18 FPP table, M06 drain-FATAL, M04 strap 2'b11 ✓ — Reviewer C
- DFT qualifiers + 75/75-mapped + clear_authorized consistency + H-04 bootstrap ✓ — Reviewer D

The Round A/B work is real where it is real. The defects above are the new/residual surface a ruthless independent review is supposed to find.

## 11. Verdict + stop point

**NOT READY.** 9 CRITICAL + 10 HIGH. Both gates FAIL. **`ready-for-rtl` is NOT opened.** No handoff opened or closed, no residual ledger written, no RTL/spec modified, no `.claude/**` modified. Stop at the **G3 user gate** — awaits user decision on a directed Round C fix round (priority order: the 7 M10 CRITICALs, then M09/M12 drain CRITICALs, then the RDL/descriptor + HIPI HIGHs). Per the iteration policy, a re-review after Round C is a separate round requiring user authorization.
