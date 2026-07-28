---
title: "gpgpu_chiplets — G3 recursive strict spec-review (post-C3G)"
review: g3_recursive_post_c3g
date_utc: 2026-07-13T04:41:45Z
mode: read-only
authority: "Explicit user authorization for a fresh independent recursive strict post-C3G re-review. Inherits NONE of C3G's CLOSED/PASS/11-of-11 claims; C3G artifact used only as a change index. Read-only: no spec/MAS/RDL/scripts/hash/idea/RTL/.claude/handoff/residual writes — this review artifact is the sole file written."
reviewers: "4 non-overlapping read-only lanes (A first-fault/RDL/CSR, B CDC/reset/FSM, C HIPI/memory/fabric, D schema/gate/governance) + main-agent independent disk reproduction of every HIGH+."
machine_state:
  yaml_parse: "43/43 OK"
  json_parse: "13/13 OK"
  rdl_elaborate: "OK; 8 FIRST_FAULT we-registers (parent-keyed)"
  semantic_gate_positive: "PASS (ok=11 fail=0 error=0 / 11) — but see H-04 (gate is coverage-bounded, not correctness-core)"
  semantic_gate_negative_escapes: 7
  verify_mas_outputs: "ok=true checked=129 skipped_self=1 drift=[] missing=[]"
  mas_json_self_hash: "6642e585…0922 MATCH"
  frozen_blackbox_rtl: "rtl/gpgpu/** + rtl/dram/** zero-diff (staged+unstaged)"
  module_completeness: "18/18 six-file sets present"
findings:
  CRITICAL: 1
  HIGH: 6
  MEDIUM: 4
  LOW: 3
gates:
  harness_gate: "FAIL (predicate CRITICAL==0 && HIGH<=2 → 1 CRIT, 6 HIGH)"
  project_strict_gate: "FAIL (predicate CRITICAL==0 && HIGH==0 → 1 CRIT, 6 HIGH)"
verdict: STRICT-FAIL-AND-HARNESS-FAIL
ready_for_rtl: NOT-OPENED
---

# gpgpu_chiplets — G3 recursive strict spec-review (post-C3G)

Fresh, independent, read-only recursive review commissioned after the C3G directed fix round. It
inherits **none** of C3G's "CLOSED / PASS / 11-of-11 / non-vacuous" conclusions; the C3G artifact
(`spec_fix_g3_round_c3g_20260713-042152Z.md`) is treated only as a change index pointing at what to
re-scrutinize. Four non-overlapping reviewer lanes re-derived from disk, and the main agent
independently reproduced every CRITICAL/HIGH against the live files before ratifying it.

**Headline:** the C3G machine layer is genuinely clean (parse 43/43, RDL 8 we-registers, freshness
drift 0, Nix self-hash MATCH, frozen RTL zero-diff, gate green 11/11). But the first-fault RAS
datapath that C3G claims to have completed is **not instantiable at the module-port layer**, and the
semantic gate passes only because it never reads the producer module port tables. The "H-01 closed"
claim holds at the YAML+RDL contract layer and fails at the RTL-boundary layer. Both gates FAIL.

## 0. Read scope + commands run (evidence basis)

- Read in full: `mas/M05_system_csr/{MAS,tasks,datapath}.md`, `mas/M09_gpgpu_mem_cdc_bridge/MAS.md`,
  `mas/module_tree.md`, `scripts/semantic_contract_gate.py`, `mas/interfaces/first_fault_event.yaml`,
  `arch_spec/ID/error_code.yaml`, plus targeted reads across all 18 module dirs.
- Machine sweeps (all via `BB_CAD_PYTHON=/home/s8/Babel/.venv/bin/python`): YAML parse 43/43;
  JSON parse 13/13; SystemRDL elaboration of `arch_spec/REG/system_registers.rdl` (parent-keyed
  FIRST_FAULT walk → 8 we-registers); `verify_mas_outputs` (ok=true, checked=129, drift=[]); mas.json
  Nix blank-field self-hash recompute (`6642e585…0922` MATCH); semantic gate positive run (PASS 11/11)
  + a 15-mutation `/tmp` negative suite via `BB_SEMGATE_DESIGN_ROOT`.
- `git diff --stat` (staged + unstaged) on `rtl/gpgpu/**` + `rtl/dram/**` → empty (frozen RTL zero-diff).

## 1. Gate computation (both predicates, computed separately, not subjectively rewritten)

Count: **CRITICAL=1, HIGH=6, MEDIUM=4, LOW=3.**

- **Harness gate** `CRITICAL==0 && HIGH<=2` → **FAIL** (1 CRIT, 6 HIGH).
- **Project strict gate** `CRITICAL==0 && HIGH==0` → **FAIL** (1 CRIT, 6 HIGH).

Both predicates fail on the same evidence, so there is no harness-PASS / strict-FAIL split to report
this round. **RTL readiness is governed by the strict gate: NOT READY.** `ready-for-rtl` stays closed.

## 2. CRITICAL

### [CRITICAL] F-01 — first-fault datapath not instantiable: 13 producer output bundles have no receiving port; aggregator home has no ported surface

**Contradiction (both sides on disk):**
- The aggregator is placed INSIDE M05: `mas/module_tree.md:68` — `m05_first_fault_aggregator (C3G M-02: clk_sys combinational priority-select over 7 per-leg 168b hold-until-ack sub-mailboxes → ONE 152-bit payload)`; `first_fault_event.yaml` `aggregator.owner_module: M05`.
- But M05's ENTIRE external port table (`mas/M05_system_csr/MAS.md:22-56`) contains **zero** `m##_first_fault_*_i` inputs. Its only first-fault input is the single post-arbitration `first_fault_evt_payload_i[151:0]` (`MAS.md:39`), and `tasks.md`/`datapath.md` drive that from the *internal* `m05_first_fault_aggregator` — i.e. an internal wire, not an external port.
- Meanwhile 13 producers declare real first-fault OUTPUT bundles addressed "to M05 fault aggregator" with no matching sink, e.g. `M09 MAS.md:57-61` (`m09_first_fault_{valid,code,reqid,addr,syndrome}_o`), `M07 MAS.md:49-53`, and the analogous rows in M02/M04/M06/M08/M10/M11/M12/M13/M14/M16/M17/M18.

**RTL impact:** if the aggregator is inside M05, M05's module boundary must expose the 7 per-leg (or 14 raw producer) input bundles. It exposes none. An RTL agent instantiating `system_csr u_m05(...)` has nowhere to land `m02_first_fault_*_o … m18_first_fault_*_o`; the 14 producer outputs dangle and the FIRST_FAULT_* CSRs are again sourced only by an internal payload with no external producer path — the exact H-01 "dead RAS telemetry" defect the round claimed to close, moved one hierarchy level inward. This is the load-bearing structural defect; F-02..F-05 are its consequences.

**Minimal closure:** pick ONE home and make its ports real — either (a) add the 7 per-leg sub-mailbox input bundles (or 14 raw producer inputs) to M05's MAS §1 external port table with directions/widths/reset/ack, OR (b) relocate `m05_first_fault_aggregator` to a top-level (M01) helper that has real ports for the producers and drives M05's `first_fault_evt_*` mailbox — and reconcile `module_tree.md` + `first_fault_event.yaml:aggregator.owner_module` to match.

## 3. HIGH

### [HIGH] F-02 — 168-bit envelope has no sized carrier; the 5 named fan-in CBBs declare no DataWidth
**Contradiction:** `first_fault_event.yaml` mandates a 168-bit per-leg sub-mailbox/transport and `module_tree.md:68` says "7 per-leg 168b sub-mailboxes"; but `module_tree.md:82` lists the fan-in as `cbb_req_ack_sync (×5 leg CDC fan-in)` with **no DataWidth**, and the only concrete `cbb_req_ack_sync` DataWidths on disk are M13's 120 and 51 (`module_tree.md:163,165`). The mailbox that actually reaches M05 is 152-bit (`M05 MAS.md:39`).
**RTL impact:** no instance is dimensioned to carry 168 bits; the "168-bit envelope" is a YAML scalar the gate reads (C11) but no carrier realizes. Epoch is silently dropped at an unspecified point.
**Minimal closure:** give each of the 5 named fan-in CBB instances an explicit `DataWidth=168` (or the correct per-leg width incl. epoch) in `module_tree.md`, and state where the 168→152 epoch strip happens.

### [HIGH] F-03 — per-producer event_epoch has no source port on most producers
**Contradiction:** `first_fault_event.yaml` requires every producer to stamp `event_epoch[167:152]` ("NO YAML-only epoch"; `fill_ownership.event_epoch: per_producer`). An epoch-bearing first-fault output exists only on a few CDC bridges (M09/M11/M12 stamp their own domain `current_epoch`, e.g. `M09 MAS.md:122`). Producers M04, M06, M07, M10, M13(sys-side), M14, M16, M17, M18 declare a `{valid,code,reqid,addr,syndrome}` bundle with **no epoch field/port** (e.g. `M07 MAS.md:49-53`); M02's `current_epoch_o` is a shared counter, not a per-event stamp.
**RTL impact:** the stale-epoch-drop compare (`event_epoch == current_epoch_clk_sys`) has no defined input for those legs — the drop logic is un-instantiable or those legs are silently exempted, defeating the M-01 cross-reset protection C3G claims.
**Minimal closure:** add an explicit `event_epoch[15:0]` to every producer's first-fault leg, OR downgrade the invariant to "epoch stamped only on the cross-reset CDC legs that have one" and document which legs bypass the compare.

### [HIGH] F-04 — semantic gate is coverage-bounded, not correctness-core: 7 real semantic regressions pass green
**Contradiction:** the gate's own docstrings advertise "every producer leg presents its ports" (C9) and "aggregator home declared in module_tree.md" (C11), but `scripts/semantic_contract_gate.py:56-61` opens only `M06/MAS.md`, `M05/tasks.md`, `M05/datapath.md`, the M13 dir, and the two YAMLs — it NEVER opens the 14 producer module port tables and NEVER opens `module_tree.md`. C9 checks only that the YAML leg dict has 5 port KEYS; the first-fault payload check is sum-only (`==152`); `EXPECT_FIRST_FAULT_WE_COUNT=8` is defined but never referenced (dead constant). Independently-run `/tmp` negative-mutation suite (via `BB_SEMGATE_DESIGN_ROOT`): unmutated copy PASSes; the gate CATCHES M1(delete leg/C10), M3(port width/C8), M4a/M4b(epoch/envelope/C11), M7(side mismatch/C10), M8(restore 1-bit port/C11), M9(add RDL WE/C9), X4(false code claim/C10); but the gate MISSES:

| # | Mutation | Gate | Caught? |
|---|---|---|---|
| M2 | delete a real module first-fault port (M08 MAS.md), keep YAML leg | PASS | NO |
| M5 | change a fan-in CBB DataWidth 168→152 in module_tree.md | PASS | NO |
| M6 | delete `m05_first_fault_aggregator` from module_tree.md | PASS | NO |
| X1 | delete a redundantly-owned producer leg (M13) | PASS | NO |
| X2 | corrupt a producer port NAME to garbage (keep dict key) | PASS | NO |
| X3 | first_fault payload field-swap (syndrome 32→24 + reset_cause 8→16, sum kept 152) | PASS | NO |
| X5 | delete a real RDL we-register (FIRST_FAULT_SYNDROME; count 8→7) | PASS | NO |

**RTL impact:** the gate cannot detect F-01/F-02 (that's why C3G shipped green). A producer can lose/misname its port, the aggregator can vanish from the hierarchy, the transport width can regress, a payload field can be mis-sized, or a sticky-fault CSR field can be dropped — all invisibly.
**Minimal closure:** C9 must grep each `producer_legs[].ports[*]` value against the owning module's MAS/tasks port-table for an active `out` row of that exact name; add a `MODULE_TREE` path and assert the aggregator line exists + carries 168b + 7 per-leg inputs; anchor each payload field width (as C8 does for addr/prot); wire up `EXPECT_FIRST_FAULT_WE_COUNT` and assert the RDL we-register set equals `sourced ∪ {VALID}` in both directions.

### [HIGH] F-05 — M09/M12 dual-domain first-fault: one scalar bundle asserted into two legs across two clock domains
**Contradiction:** `first_fault_event.yaml` and `error_code.yaml:160` list M09 and M12 in BOTH `LEG_MEM` and `LEG_HIPI`, and `M09 MAS.md:57` routes its single `m09_first_fault_valid_o` bundle "mem side → LEG_MEM via CDC-05; gpgpu side → LEG_HIPI". But (a) M09 has exactly ONE valid bit + one payload register (`MAS.md:57-61`) — the two per-side FSMs (`FSM.md`) can both reach EPOCH_FATAL but only one bundle can be presented; (b) M09's only domains are clk_gpgpu/clk_mem (`MAS.md:5`) — it has NO clk_hipi port, yet LEG_HIPI is the clk_hipi leg crossing via the M13 ctrl path; (c) there is NO physical M09/M12→M13 port (M13's table `M13 MAS.md:33-45` has no M09/M12 input) and no first-fault `ack` input on M09/M12, so `assert_m09_first_fault_payload_hold_until_ack` is unbindable.
**RTL impact:** a simultaneous both-sides fatal loses one event; the gpgpu→LEG_HIPI route is a clock-domain impossibility; the named transport wire and per-side ack don't exist.
**Minimal closure:** split into two physical bundles per bridge (`_mem_o`→LEG_MEM, `_<side>_o`→its real domain leg), each with its own valid/payload/ack; for M09 the second side is clk_gpgpu→LEG_GPGPU (not clk_hipi); add the M12→M13 clk_hipi tap or a dedicated mailbox; correct `LEG_HIPI.members`; add a gate cross-check that a producer has a distinct bundle+domain+ack per leg it joins.

### [HIGH] F-06 — M07 per-slave watchdog: `watchdog_count==256`, no declared width, exact `==`, no no-wrap assertion
**Contradiction:** `M07 FSM.md:45` — `| ACTIVE | watchdog_count==256 | TIMEOUT_FAULT |` with NO width declared for `watchdog_count` in any of M07's six files (grep returns only the threshold 256), exact `==` (not `>=`), and no `assert_m07_watchdog_count_no_wrap`; vs the design's own hardened convention applied everywhere else (M10 `>=11-bit`/`>=1024` + no-wrap assert; M13/M16 `[5:0]`/`>=6'd32`). 256 is a power of two — the natural `[7:0]` counter holds 0..255 and can NEVER equal 256.
**RTL impact:** `watchdog_count==256` is unreachable on an 8-bit counter → the per-slave AXI-Lite response watchdog never fires → a stuck M05/M08 slave hangs the ctrl fabric silently and the M07 first-fault leg (`0x67 CTRL_FABRIC_WATCHDOG`) is dead. This is exactly the `count[N:0]==THRESHOLD` class fixed for M10/M13/M16 but left behind for M07.
**Minimal closure:** declare `watchdog_count` as `>=9-bit` (`[8:0]`), change the compare to `>= WatchdogTimeout(256)` at `FSM.md:45`, add `assert_m07_watchdog_count_no_wrap`, and state the width in all four M07 files.

### [HIGH] F-07 — M11 (and M09/M12 hipi side) first-fault escape rides the faulting/draining shared single-OS ctrl mailbox (self-lock)
**Contradiction:** `M11 MAS.md:37-42,150` route the M11 first-fault multi-bit payload clk_hipi→clk_sys "through the existing M13 ctrl req/ack CDC path"; but `M13 MAS.md:59-61` (§2.1) makes that path STRICTLY single-outstanding (deasserts ready while busy) and it enters EPOCH_DRAIN/EPOCH_FATAL on fault (`M13 FSM.md:84-87`). The only mailbox-independent crossing is `sticky_event_i/o`, defined 1-bit (`M13 MAS.md:37,93-94`) — it can carry the VALID strobe but not the `{code,reqid,addr,syndrome}` bundle.
**RTL impact:** the M11 faults the leg exists to report (CRC/ARQ exhaustion, retrain fail, epoch-handoff) are correlated with the ctrl mailbox being busy/draining/EPOCH_FATAL — in exactly that state the shared 120-bit mailbox cannot also transport the fault payload → the escape path is not independent, not bounded under its own fault, and can self-lock (M05 gets VALID with no record, or nothing). Same latent concern on the M09/M12 hipi side (their mem side via dedicated CDC-05 is fine).
**Minimal closure:** route the M11 first-fault payload over a dedicated bounded hold-until-ack crossing independent of the data ctrl mailbox (a second `cbb_req_ack_sync`, or widen the dedicated sticky_event channel to carry the packed payload); add a directed test proving delivery is bounded WHILE the M13 ctrl mailbox is in EPOCH_DRAIN/EPOCH_FATAL/busy; scope M09/M12 hipi side to the same dedicated crossing.

## 4. MEDIUM

### [MEDIUM] F-08 — M05 (record owner) still carries the retired 4-leg producer set + 4-leg arbitration tiebreak
**Contradiction:** the authoritative producer set is 14 legs / 7 aggregator legs (`first_fault_event.yaml`; `error_code.yaml`), leg tiebreak 7-way (`module_tree.md:77`). But `M05 MAS.md:14` says "producer legs (M02, M04, M08, M14)"; `MAS.md:37` names the aggregator source "(M02/M04/M08/M14 legs)"; `MAS.md:134` repeats "all first-fault producer legs (M02/M04/M08/M14)"; and the same-cycle tiebreak at `M05 MAS.md:367` (and `M04 MAS.md:75`) is the OLD 4-way `M04 > M14 > M08 > M02`.
**RTL impact:** M05 is the record owner and a primary RTL-authoring input; an implementer coding the aggregator/tiebreak from M05 gets a 4-producer set that cannot resolve a same-cycle M11-vs-M17 tie and disagrees with the machine contract → non-deterministic winner for the 10 un-enumerated legs.
**Minimal closure:** update the M05 MAS §1/§5/§11.3.2 producer-set + tiebreak text (and M04 MAS.md:75) to the frozen 14-producer / 7-leg set and the 7-way tiebreak, or reference `first_fault_event.yaml` as sole authority.

### [MEDIUM] F-09 — reset_cause / launch_sequence are back-filled by the clk_sys aggregator from live M02/M08 values, not fault-atomic
**Contradiction:** `first_fault_event.yaml:226-227` set `reset_cause` owner=M02 "or the aggregator stamps the current M02 reset_cause at capture" and `launch_sequence` owner=M08 "active launch_sequence at fault time" (`module_tree.md:80` "reset_cause fill owner = M02") — i.e. sampled by the clk_sys aggregator from live values at aggregation time; vs `first_fault_event.yaml:42` / `rdl` FIRST_FAULT_RESET_CAUSE described as a "sticky SNAPSHOT latched at first-fault capture".
**RTL impact:** for a fault raised in clk_mem/clk_hipi/clk_gpgpu that crosses CDC with latency, the M02 reset_cause / M08 launch_sequence read at aggregation time can differ from their values when the fault occurred → `FIRST_FAULT_RESET_CAUSE`/`FIRST_FAULT_SEQ` record a post-fault value — the stale-snapshot pollution M-01 tried to remove for event_epoch, left open for these two fields.
**Minimal closure:** have the producer sample reset_cause/launch_sequence into its own bundle at event time, OR explicitly document these two as "best-effort live at capture, not fault-atomic" and drop the "sticky SNAPSHOT latched at capture" claim.

### [MEDIUM] F-10 — multi-producer legs (LEG_MEM=4, LEG_HIPI=4, LEG_CTRL=3) have no owned source-domain N→1 merge block
**Contradiction:** `first_fault_event.yaml:56,88-99` describe each leg as a "same-domain priority-merge sub-aggregator" feeding ONE 168b sub-mailbox; but `module_tree.md:71-75` names exactly one CDC CBB per crossing leg and hosts the merge only as an M05-internal 7-input select. No module (M09/M10/M12/M14 for LEG_MEM) declares an owning helper or the N producer input ports for the source-domain merge; `M10 MAS.md:360,385` merely mentions a "LEG_MEM domain sub-aggregator" with no ports.
**RTL impact:** in clk_mem, four producer bundles must be arbitrated into one mailbox before the single `u_ff_cdc_mem` crossing; that merge block is unowned and un-ported → same-cycle M14+M10 faults have no defined merge point (concurrency gap).
**Minimal closure:** assign each multi-producer leg's source-domain sub-merge to a concrete module + helper with N input ports and one output mailbox, in both `module_tree.md` and `first_fault_event.yaml`.

### [MEDIUM] F-11 — M02 datapath.md PLL prose contradicts the C3G FSM lock-wins-at-exact-deadline ladder (three-files-disagree)
**Contradiction:** `M02 FSM.md:141,156` (rev c3g) fires PRIORITY-1 OK on `locked_ref_sync==1` for ANY count incl. `==130` (§8.1a lock tested before deadline compare); but `M02 datapath.md:36` (front-matter rev c3f, `datapath.md:5`) still says OK only "if `locked_ref_sync==1` at count<130", reproducing the pre-C3G `count<130` gating and leaving `(locked==1 ∧ count==130)` unstated — the exact hole C3G claims to have removed. datapath.md was not re-stamped c3f→c3g with FSM.md/tasks.md.
**RTL impact:** an implementer reading datapath.md (a primary RTL-authoring input) codes the superseded `count<130`-gated OK transition, re-introducing the undefined `(locked==1 ∧ count>=130)` next-state (inferred latch / lock-loses-at-deadline). Counter width `pll_lock_deadline_count_q[7:0]` (`datapath.md:25`) is correct; only the transition prose is stale.
**Minimal closure:** update `datapath.md:36` to the c3g ladder wording and bump the datapath.md revision to c3g.

## 5. LOW

### [LOW] F-12 — M02 sequencer counters use exact `==` where the design convention is `>=`
`M02 FSM.md:63`/`tasks.md:30` `order_wait_count_q[d]==ReleaseOrderTimeoutCycles(64)` (counter `[6:0]`, 7-bit) and `FSM.md:55` `recover_retry_count_q[d]==AliveRecoverMaxRetries(3)` (counter `[1:0]`) use `==` not the hardened `>=`. Both are monotonic +1 up-counters that reach the threshold exactly and latch, so no wrap-skip in practice — flagged only for parity with the rest of the hardened counters. **Closure:** change to `>= 7'd64` / `>= 2'd3`; optionally add no-wrap asserts.

### [LOW] F-13 — mas.json M05 round-a irq_driver_equation retains retired `m08_first_fault_valid_i` without a provenance marker
`mas.json:133,137` (system_csr `g3_round_a_2026_07_12.irq_driver_equation`) still lists `m08_first_fault_valid_i` in the OR-equation and as an added port, with NO `_status`/withdrawn marker — unlike the M10 round-a block which was moved to `withdrawn_round_a_..._provenance_only` (`mas.json:480,513`). The superseding `g3_round_c3a` equation uses the CSR-name form and RTL grep for the retired port = 0, so this is governance-only, not an active-RTL contradiction. **Closure:** add `"_status": "SUPERSEDED by g3_round_c3a…; m08_first_fault_valid_i retired C3F H-01"` to the M05 round-a block.

### [LOW] F-14 — CBB inventory table omits M05's 5 fan-in instances; `m05_first_fault_log_o` retirement note misstates old width
(a) `module_tree.md:82` says M05 reuses `cbb_req_ack_sync ×5`, but the reused-CBB inventory row (`module_tree.md:232`) lists `cbb_req_ack_sync` "Used by: M13" only — the module_tree self-consistency claim (`:224`) is stale. (b) `M05 MAS.md:42`/`tasks.md:10` call `m05_first_fault_log_o` "redefined 64→36b lossy" while the port is `[35:0]`=36 and packs `launch_sequence[11:0]` (truncated 32→12) — provenance/width-history nit, not load-bearing. **Closure:** add M05 (×5) to the inventory row; state the true prior width once and note the intentional launch_sequence truncation.

## 6. Regression surface re-audited (independently verified CLEAN — not inherited)

- **RDL 8 we-registers:** independent SystemRDL elaboration (parent-keyed) → exactly 8 FIRST_FAULT parent registers (VALID + SEQ + CODE + REQID + ADDR_LO + ADDR_HI + SYNDROME + RESET_CAUSE); 7 non-VALID sum 32+8+8+32+32+32+8 = 152, no gaps/overlaps; VALID FSM-sourced. PASS.
- **error_code ↔ first_fault_event cross-authority (YAML layer):** 33 capturable / 33 owned both directions, 7 legs match, 0x34 withdrawn/owned-by-nobody, two separate files. PASS at YAML layer (the port-layer break is F-01, not here).
- **0x30 dual-owner split:** `error_code.yaml:67` 0x30 = M08 only; M14 canonicality → 0x37 (`:74`); shared 0x35/0x40 carry machine-readable `disambiguator` fields (`:160,163`). PASS.
- **M13 120/51 bidirectional AXI-Lite CDC:** request sum 16+1+64+3+32+4=120, response 16+1+2+32=51; two `cbb_req_ack_sync` (120/51); RDATA[31:0] return present; WSTRB[3:0] carried; epoch16 both mailboxes. PASS.
- **64→32 PA guard (M06):** `pa[63:32]==0` check → DECERR + first-fault 0x36, no forward; aperture qualify addr[31:16]==0x4000; `assert_m06_pa_hi_zero_qualified`. PASS.
- **M10 fairness:** consistently an OPEN G4 JasperGold obligation, explicitly "NOT yet proven" (`M10 verification.md:120`, `MAS.md:118`); no-B-without-AW `assert_m10_aw_before_w_owner_gate_24`. PASS (honestly open, not falsely proven).
- **M09/M12 drain=1088, M13/M16 drain [5:0]/`>=6'd32`, M10 1024/`>=`, wstall 256/`>=`:** all consistent across FSM/datapath/MAS/tasks on disk. PASS.
- **TSV/pin arithmetic:** `aggregate_top_level_pin_count` 1+1+1+264+4+4+5+22+2342+1 = 2645 recomputed exact; wide-TSV 1228+1114 = 2342 recomputed exact. PASS.
- **M01 3-term IRQ OR:** `M01 FSM.md:19` = `irq_masked_clk_sys | common_clock_loss_fatal_ref_o | pll_lock_timeout_fatal_ref_o`. PASS.
- **PLL FSM (FSM.md §8 core):** exhaustive (locked∈{0,1})×(count∈{<130,==130,>130}) → each cell exactly one transition; lock tested before deadline compare; arms at POR independent of locked; fatal sticky cold-POR-clear. PASS (the stale prose is F-11, in datapath.md only).
- **CRC / RDL header / mas.md WITHDRAWN / retired-port active-count / 18×6 completeness / freshness / self-hash / frozen RTL:** all clean (see §0). PASS.

## 7. Root-cause synthesis

F-01 through F-05 are one defect family: C3G specified the first-fault completion at the **YAML +
RDL contract layer** (leg lists, code maps, envelope scalar, RDL fields) and the semantic gate
validates exactly that layer — but never crosses to the **module-port layer** (F-04), so the fact
that 13 producer outputs have no receiving M05 port (F-01), no 168-bit carrier exists (F-02), 10 legs
have no epoch source (F-03), and one scalar bundle claims two clock domains (F-05) all passed green.
F-06/F-07 are independent CDC/counter defects the fix round did not touch. The machine spine is
trustworthy; the datapath it certifies is not yet instantiable.

## 8. Verdict + stop point

- **CRITICAL=1, HIGH=6, MEDIUM=4, LOW=3.**
- **Harness gate FAIL** (1 CRIT, 6 HIGH). **Strict gate FAIL** (1 CRIT, 6 HIGH). RTL readiness governed by strict gate: **NOT READY.**
- `ready-for-rtl` **NOT opened**. No spec/MAS/RDL/scripts/mas.json/RTL/`.claude/**`/handoff/residual writes were made — this artifact is the sole file written. Frozen black-box RTL zero-diff (git-verified). All Python via `BB_CAD_PYTHON`.

Per the standing spec-review-iteration policy, no fix round is auto-started. The correct next step is
an explicitly-authorized directed fix round (C3H) that closes F-01 (pick and port the aggregator
home), F-02/F-03 (real 168-bit carriers + per-leg epoch sources), F-04 (make the gate read producer
port tables + module_tree + anchor payload field widths + the RDL we-set equality), F-05 (split the
dual-domain bundles), F-06 (M07 watchdog width/`>=`/no-wrap), and F-07 (independent M11 escape path),
then a fresh independent re-review. Flow stays at the G3 user gate pending that authorization.
