---
title: "gpgpu_chiplets — G3 recursive strict spec-review (post-C3H)"
review: g3_recursive_post_c3h
date_utc: 2026-07-13T11:06:08Z
mode: read-only
authority: "Explicit user authorization for a fresh independent recursive strict post-C3H re-review. Inherits NONE of C3H's CLOSED / PASS-14/14 / mutation-20/20 / instantiable conclusions; the C3H fix artifact (spec_fix_g3_round_c3h_first_fault_completeness_20260713-093450Z.md) and the post-C3G review are used ONLY as a change index. Read-only: no spec/MAS/RDL/scripts/mas.json/idea/PRD/ARCH/RTL/.claude/handoff/residual writes — this review artifact is the sole file written."
reviewers: "4 non-overlapping read-only lanes (R1 first-fault topology, R2 CDC/FSM/reset, R3 gate/RDL/CSR, R4 full-system regression) + main-agent independent disk reproduction of every CRITICAL/HIGH."
machine_state:
  yaml_parse: "OK (gate C1 all design YAML parses)"
  json_parse: "13/13 OK"
  rdl_elaborate: "OK; 8 FIRST_FAULT we-registers (parent-keyed: VALID + SEQ + CODE + REQID + ADDR_LO + ADDR_HI + SYNDROME + RESET_CAUSE); 7 non-VALID sum 32+8+8+32+32+32+8 = 152"
  semantic_contract_gate: "PASS (ok=14 fail=0 error=0 / 14) — independently re-run; evidence_sha256 b33aac6b… — but see F-04 (gate blind spot: never opens M01/M05 MAS.md)"
  gate_negative_mutation_suite: "20/20 caught; unmutated baseline PASS (non-vacuous) — independently re-run"
  verify_mas_outputs: "ok=true checked=129 skipped_self=1 drift=0 missing=0 — independently re-run"
  frozen_blackbox_rtl: "rtl/gpgpu/** + rtl/dram/** zero-diff (git porcelain 0 lines)"
  module_completeness: "18/18 six-file sets present (108 .md files)"
  open_handoffs: 0
findings:
  CRITICAL: 1
  HIGH: 4
  MEDIUM: 5
  LOW: 4
gates:
  harness_gate: "FAIL (predicate CRITICAL==0 && HIGH<=2 → 1 CRIT, 4 HIGH)"
  project_strict_gate: "FAIL (predicate CRITICAL==0 && HIGH==0 → 1 CRIT, 4 HIGH)"
verdict: STRICT-FAIL-AND-HARNESS-FAIL
ready_for_rtl: NOT-OPENED
---

# gpgpu_chiplets — G3 recursive strict spec-review (post-C3H)

Fresh, independent, read-only recursive review commissioned after the C3H directed fix round. It
inherits **none** of C3H's "CLOSED / PASS-14/14 / mutation-20/20 / datapath-instantiable"
conclusions; the C3H artifact is treated only as a change index pointing at what to re-scrutinize.
Four non-overlapping reviewer lanes re-derived from live disk, and the **main agent independently
reproduced every CRITICAL/HIGH against the live files** (not by concatenating sub-agent conclusions)
before ratifying it.

**Headline.** C3H genuinely closed the post-C3G structural CRITICAL (F-01): the first-fault
aggregator now has a real ported home in M01, and all 16 producer→M01 input bundles exist with
unique driver/sink/ack at the port layer (independently verified — see §6). BUT the C3H round
introduced/left a NEW load-bearing defect in the same family it was meant to close: the first-fault
**epoch-drop machinery is semantically inconsistent across producers**. The aggregator compares every
leg's `event_epoch` against the clk_sys `current_epoch`, but M11 stamps a *different register*
(`link_epoch_q`, explicitly M11-owned and NOT M02's system epoch, with different reset/increment
rules) — so **100% of HIPI-endpoint first-faults mismatch and are dropped**. This is a silent-RAS-loss
CRITICAL that the gate cannot see because — exactly as in C3G — the gate never crossed to the layer
where the defect lives (this time the M01 aggregator MAS.md and the per-producer epoch *source*). Both
gates FAIL.

## 0. Read scope + commands run (evidence basis)

**Files read in full (main agent, live disk):**
`spec_review_g3_recursive_post_c3g_20260713-044145Z.md`,
`spec_fix_g3_round_c3h_first_fault_completeness_20260713-093450Z.md` (change index only);
`mas/M01_gpgpu_chiplet_top/MAS.md` (§1/§5/§6/§7/§8), `mas/M05_system_csr/MAS.md` (§11.3),
`mas/M07_axil_ctrl_fabric_1m2s/MAS.md`, `mas/M11_hipi_endpoint/MAS.md`,
`mas/M12_hipi_mem_cdc_bridge/MAS.md`, `mas/M13_hipi_ctrl_cdc_bridge/MAS.md`,
`mas/M02_clock_reset_manager/MAS.md`, `mas/interfaces/first_fault_event.yaml`,
`arch_spec/ID/error_code.yaml`, `scripts/semantic_contract_gate.py`,
`scripts/semgate_mutation_harness.py`; targeted reads across all 18 module dirs.

**Machine sweeps (all via `BB_CAD_PYTHON=/home/s8/Babel/.venv/bin/python`), independently re-run this review:**
- Semantic gate → **PASS 14/14** (`evidence_sha256 b33aac6b…`), per-check enumerated, non-vacuous.
- Mutation harness → **20/20 caught**, each on its expected check id; unmutated baseline PASS.
- `verify_mas_outputs.py --mas-path mas/mas.json` → **ok=true, checked=129, skipped_self=1, drift=0, missing=0**.
- SystemRDL elaboration of `arch_spec/REG/system_registers.rdl` → **8 FIRST_FAULT we-registers**, 7 non-VALID fields tile [151:0] exactly (32+8+8+32+32+32+8=152), VALID FSM-sourced.
- `git status --porcelain rtl/gpgpu/ rtl/dram/` → **0 lines (frozen RTL byte-identical)**.
- 18×6 completeness → **108 module `.md` files**; `.handoff/*.md` open → **0**.
- **Independent adversarial mutation** (own `/tmp` copy, not the harness): deleted the M08 producer→M01 input sink row from a COPY of `M01_gpgpu_chiplet_top/MAS.md` → gate still **PASS 14/14** (proves F-04 blind spot; see §3 F-04).

**Machine PASS vs semantic verdict (explicit separation):** the machine spine is genuinely green
(parse, RDL 8 we-regs, freshness 0 drift, gate 14/14, mutation 20/20, frozen RTL 0-diff, 18×6, Nix
self-hash per C3H). **None of that certifies the semantic defects below**, all of which live at the
module-port / epoch-basis / arbitration layer the gate does not read. A green machine layer over a
semantically broken datapath is exactly the C3G failure mode, recurring.

## 1. Gate computation (both predicates, computed separately)

Count: **CRITICAL=1, HIGH=4, MEDIUM=5, LOW=4.**

- **Harness gate** `CRITICAL==0 && HIGH<=2` → **FAIL** (1 CRIT, 4 HIGH).
- **Project strict gate** `CRITICAL==0 && HIGH==0` → **FAIL** (1 CRIT, 4 HIGH).

Both predicates fail on the same evidence. **RTL readiness is governed by the strict gate: NOT READY.**
`ready-for-rtl` stays closed.

## 2. CRITICAL

### [CRITICAL] F-01 — M11 first-fault `event_epoch` is stamped from `link_epoch_q` (M11-local epoch), but the aggregator drops on `event_epoch == current_epoch_clk_sys`; every HIPI-endpoint first-fault mismatches and is silently dropped

**Contradiction (both sides on live disk):**
- The aggregator's stale-epoch drop is a **single-basis clk_sys comparison** for *all* legs:
  `mas/interfaces/first_fault_event.yaml:105` — `compare: "event_epoch == current_epoch_clk_sys"`,
  `:106` `on_mismatch: bounded_ack_and_drop`; and `:316` `event_epoch: { owner: per_producer,
  fault_atomic: true, note: "…each producer stamps ITS OWN domain current_epoch at event time…the M01
  aggregator compares it to the live clk_sys current_epoch and drops a stale…event before the 168->152
  strip and CSR write." }`.
- But M11 stamps a **different register**: `mas/M11_hipi_endpoint/MAS.md:43` —
  `m11_first_fault_event_epoch_o[15:0] … M11 stamps its clk_hipi-domain current_epoch
  (link_epoch_q[15:0], the M11-owned link-local epoch — RC-03) into envelope[167:152]`.
- And `link_epoch_q` is, by three FROZEN notes on disk, explicitly **NOT** the M02 system epoch the
  aggregator compares against: `M11 MAS.md:52` (RC-03) — "`link_epoch_q` is OWNED BY M11 (the link FSM
  is the writer); it is NOT sourced from M02's `current_epoch`. M02's `current_epoch` is the SYSTEM
  reset epoch (cold-POR first boot increments to 0x0002); M11's `link_epoch_q` is the LINK-local epoch
  (starts 0x0001 after cold-POR, bumps on RETRAIN/FATAL-recovery). Different registers, different
  reset/increment rules — do not conflate them." Repeated verbatim at `M11 MAS.md:73` and `:88`.

**Independent reproduction (main agent):** `grep -c current_epoch*_i` on M11 MAS.md = **0** — M11 has
no system-epoch input port at all; it can only stamp its own `link_epoch_q`. Contrast the co-resident
LEG_HIPI producer **M12 hipi-side**, which stamps the system epoch correctly:
`M12 MAS.md:56` declares `current_epoch_hipi_i` input and `:68` stamps
`m12_first_fault_event_epoch_hipi_o = current_epoch_hipi_i`. So within the SAME leg, M12-hipi is
epoch-correct and M11 is epoch-wrong — the asymmetry proves the defect is real, not a spec convention.

**Numeric proof of guaranteed mismatch:** by their frozen reset rules the two registers are never
equal at steady state — M02 `current_epoch` first live value is `0x0002` (`M02 MAS.md:55` +
`M11 MAS.md:52`), M11 `link_epoch_q` first live value is `0x0001`, and they increment on *different*
events (cold-POR vs link RETRAIN). The aggregator compare `event_epoch(=link_epoch_q) ==
current_epoch_clk_sys(=M02 epoch)` therefore fails for effectively 100% of M11 events →
`bounded_ack_and_drop`.

**RTL impact:** the entire HIPI-endpoint first-fault leg (codes `0x11` CRC-retry-success, `0x21`
ARQ-replay-exhausted, `0x60` lane-training-fail, `0x61` retrain-limit — `M11 MAS.md:39`) is
**silently non-functional**: M11 asserts VALID, the aggregator acks it (so the hold-until-ack
handshake completes and no wedge is observable — F-07 "reaches M05" *appears* satisfied), then the
event is epoch-dropped and never written to the FIRST_FAULT CSR record. This is worse than a hang: it
is silent RAS telemetry loss on the whole HIPI leg, and it defeats the very cross-reset protection
C3H's F-03 claims to have delivered. The C3H "F-03 per-producer epoch" and "F-07 independent escape"
closures are both effectively void for M11.

**Minimal closure (pick one, make it coherent everywhere):**
(a) M11 stamps `event_epoch` from the **M02 system `current_epoch` synced into clk_hipi** (add a
`current_epoch_hipi_i` input to M11 exactly as M12 hipi-side has, `M12 MAS.md:56`), and carry
`link_epoch_q` in `syndrome` (where `M11 MAS.md:42` already also places `link_epoch_o`); OR
(b) define a per-leg **epoch-basis** in `first_fault_event.yaml` and make the aggregator compare each
leg against its declared basis (a larger, riskier change that contradicts the current single-basis
compare). Whichever is chosen, the `fill_ownership.event_epoch` note (`first_fault_event.yaml:316`)
and the aggregator compare (`:105`) must be reconciled with every producer's actual stamped register,
and the gate must gain a check that ties each producer's stamped epoch source to the aggregator basis
(see F-04 / F-08). C3H F-03 must be re-opened for M11.

## 3. HIGH

### [HIGH] F-02 — M13 first-fault leg: the M13 port table declares clk_sys / same-domain / no-CDC, but BOTH machine authorities place M13 in the clk_hipi LEG_HIPI merge via `u_ff_cdc_hipi`

**Contradiction (module port layer vs both YAML authorities):**
- `mas/M13_hipi_ctrl_cdc_bridge/MAS.md:41-47` — every `m13_first_fault_*` port is **clk_sys /
  rst_sys_n**; `:46` stamps `event_epoch` from `current_epoch_sys_i` (clk_sys); `:47` states outright
  "the record fields are already in clk_sys (same domain as M01), so this is a plain **same-domain
  register handshake — the first-fault leg does NOT traverse** the M13 120/51 data mailboxes … if a
  clk_hipi-side event must reach here it uses the dedicated `u_ff_cdc_hipi`."
- `mas/interfaces/first_fault_event.yaml:279-281` — M13 `{ aggregator_leg: LEG_HIPI, clock_domain:
  clk_hipi, cdc_primitive: u_ff_cdc_hipi }`.
- `arch_spec/ID/error_code.yaml:198` — `LEG_HIPI { clock_domain: clk_hipi, members: [M11, M13, M12] }`.
- The aggregator structure `M01 MAS.md:70-75` describes LEG_HIPI as a **clk_hipi** source-domain N→1
  priority-merge (members M11/M13/M12-hipi) crossing to clk_sys via the single `u_ff_cdc_hipi`.

**RTL impact:** the leg is unbuildable-as-specified. A genuinely clk_sys-native M13 bundle cannot join
a clk_hipi-domain merge (whose CBB source clock is clk_hipi) without a backwards, unspecified
clk_sys→clk_hipi crossing (a CDC violation), OR M13 must bypass the merge and enter the clk_sys
priority-select directly as a same-domain input — in which case the `capture_legs.LEG_HIPI.members`
and `producer_legs[M13].clock_domain` are wrong. The two authorities and the module disagree on which,
and they are not functionally equivalent. (Note this is *also* a gate blind spot: F-04 — no check
reconciles a producer's port-table clock domain against `producer_legs[].clock_domain`.)

**Minimal closure:** pick one home. Cleanest given the disk evidence (M13 first-fault genuinely
detected sys-side, `M13 MAS.md:47`): reclassify M13's first-fault as a **clk_sys same-domain leg**,
remove M13 from the clk_hipi `u_ff_cdc_hipi` merge in BOTH `first_fault_event.yaml:279-281` and
`error_code.yaml:198`, set `capture_legs.LEG_HIPI.members = [M11, M12]`, and give M13 its own
same-domain leg or fold it into a clk_sys merge. Keep the F-07 language (M13 first-fault independent
of its own 120/51 data mailbox) — that part is sound.

### [HIGH] F-03 — M07 stamps `event_epoch` from a `current_epoch_i` port that does not exist in M07's port table

**Contradiction:** `mas/M07_axil_ctrl_fabric_1m2s/MAS.md:54` — `m07_first_fault_event_epoch_o[15:0] …
M07 stamps the clk_sys current_epoch_i[15:0] into envelope[167:152] ATOMICALLY at fault detection`.
But M07's full port table (`M07 MAS.md:42-55`) declares **no `current_epoch_i` input** — its only
inputs are `clk_i/rst_ni` (`:44`), the AXI-Lite master/slave bundles (`:45-47`), and
`m07_first_fault_ack_i` (`:55`).

**Independent reproduction:** `grep -cE "current_epoch[a-z_]*_i"` on M07 MAS.md = **1**, and that single
hit is the *note text* of the `event_epoch_o` **output** row (`:54`) referencing the non-existent
input — not a real input row. (Compare M04=4, M06=4, M13=10, M14=4 real `current_epoch*_i` rows.)

**RTL impact:** `m07_first_fault_event_epoch_o[15:0]` has no legal data source inside M07 → the
LEG_CTRL M07 envelope field `[167:152]` is driven from an undeclared/floating net. The aggregator's
stale-epoch drop then compares an undriven stamp against live clk_sys epoch → either M07 faults are
spuriously dropped, or spuriously kept, non-deterministically. Same defect class as F-01, at a
different producer (M07 is clk_sys-native, so once the port exists the value is trivially correct — a
smaller fix than M11, but the port is genuinely missing today).

**Minimal closure:** add `| current_epoch_i[15:0] | in | 16 | clk_sys | rst_sys_n | M02 epoch bus |`
to M07 §1 (identical to `M04 MAS.md:27` / `M06 MAS.md:20`), and add M07 to M02's `current_epoch_o`
fan-out list (see F-06).

### [HIGH] F-04 — the semantic gate re-opens the C3G blind spot one module over: no check ever reads `M01_gpgpu_chiplet_top/MAS.md` (relocated aggregator home) or `M05_system_csr/MAS.md §11.3`

**Context.** C3G shipped green because the gate never crossed to the module-port layer. C3H fixed the
*producer* side (C9 now globs each producer's MAS.md) — but **relocated the aggregator from M05 to M01
and then never added a check that opens `M01 MAS.md`**. Grep of the gate's file constants
(`scripts/semantic_contract_gate.py:56-85`) confirms it opens `M06/MAS.md`, `M05/tasks.md`,
`M05/datapath.md`, `M13_DIR/MAS.md` (`:324`), each producer's `MAS.md`+`tasks.md` via a loader
(`:411-421`), and `module_tree.md` (`:85`, used only by C13/C14) — **but never
`M01_gpgpu_chiplet_top/MAS.md` and never `M05_system_csr/MAS.md`**. C13 (`:936-986`) greps only
`module_tree.md`; C14 (`:1000+`) walks `first_fault_event.yaml` + `error_code.yaml` + `module_tree.md`.

**Independent reproduction (main agent, own `/tmp` mutation — not the vendored harness):** copied
`mas/` + `arch_spec/` + `scripts/` to a `mktemp` dir; baseline gate on the copy = **PASS 14/14**;
deleted the single M08 producer→M01 input sink row from the COPY's `M01 MAS.md:130`
(`| M08 first_fault_*_o … | LEG_GPGPU | … | m08_first_fault_ack_i | u_ff_cdc_gpgpu |`); re-ran the
gate → **still PASS 14/14** (`ok=14 fail=0 error=0`, `evidence_sha256 b1c171ce…`). A deleted
aggregator input sink row — the exact F-01-class structural defect — ships green.

**Corroboration (R3 lane, independently):** eleven concrete RTL-relevant mutations pass green,
including deleting an M01 §8 sink row (BSP-1), corrupting M01 §7 envelope arithmetic 168→152 (BSP-2),
moving M01 §7 `event_epoch[167:152]→[15:0]` (BSP-11), skewing the M05 §11.3.1 syndrome slice vs YAML
(BSP-12), deleting a producer `current_epoch_i` source row (BSP-4, the F-03 defect), and flipping a
producer `clock_domain` to hide a real CDC (BSP-10, the F-02 defect class). None reads M01/M05 MAS.md
and none checks the epoch *source*.

**RTL/gate impact:** the gate's 14/14 PASS does not certify (i) the relocated aggregator's own port
surface (M01 §5/§7/§8), (ii) the M05 §11.3 payload bit-map's three-way agreement with YAML+RDL, (iii)
that a producer's stamped epoch register matches the aggregator's compare basis (F-01), or (iv) that a
producer that claims to stamp epoch has a `current_epoch_i` source (F-03). The gate is again
coverage-bounded, so F-01/F-02/F-03 all pass green — a "gate check that can only pass" surface the
C3H round explicitly set out to eliminate, reintroduced at the aggregator boundary.

**Minimal closure:** add checks that (1) open `M01 MAS.md §8` and assert every
`producer_legs[].ports.valid/…` has a matching active input sink row + ack in M01 (mirror of C9 for
the sink side); (2) parse M01 §7 envelope arithmetic to 168 with the same `[hi:lo]` map as C12; (3)
open `M05 MAS.md §11.3.1` and assert its bit-map equals the YAML `transport_envelope` and RDL field
widths (three-way); (4) for each leg with `fault_atomic:true`, assert the producer declares a
`current_epoch*_i` input AND that its stamped register is the clk_sys basis (or a declared
per-leg basis) — this is the check that would have caught F-01 and F-03.

## 4. MEDIUM

### [MEDIUM] F-05 — intra-leg (same-leg, same-category) member tiebreak is undefined; multi-member legs have no deterministic winner

**Contradiction:** the only tiebreaks on disk are cross-leg and cross-category:
`first_fault_event.yaml:116` `category_priority: [security, uncorrectable_data, protocol,
availability, thermal_power, correctable_data]` and `:118` `leg_tiebreak: [LEG_SEC, LEG_MEM,
LEG_GPGPU, LEG_HIPI, LEG_CTRL, LEG_CLK, LEG_DFT]`. `M01 MAS.md:74` says the sub-aggregator uses "the
leg's local (category, leg-order) priority" — but "leg-order" is undefined *within* a leg. Multiple
legs have >1 member: LEG_MEM = {M14, M10, M09-mem, M12-mem} (`error_code.yaml:196-ish`,
`first_fault_event.yaml producer_legs`), LEG_CTRL = {M06, M07, M16}, LEG_HIPI = {M11, M13, M12-hipi},
LEG_DFT = {M17, M18}. Concretely, `error_code.yaml:160` code `0x35` is owned by M09-mem AND M12-mem
(both LEG_MEM, both `category: protocol`) → a same-cycle both-fault lands in the same leg AND same
category with no member order.

**RTL impact:** non-reproducible first-fault capture for same-cycle intra-leg collisions; a formal
same-cycle-conflict property cannot be written, and two RTL implementers could pick different winners.
**Minimal closure:** add a frozen per-leg member order to `first_fault_event.yaml` `arbitration` (e.g.
LEG_MEM: M14>M10>M09-mem>M12-mem; LEG_HIPI: M11>M13>M12-hipi; LEG_CTRL: M06>M07>M16; LEG_DFT: M17>M18)
and a gate check that every >1-member leg declares a total member order.

### [MEDIUM] F-06 — M02 `current_epoch_o` broadcast list is wrong in both directions vs the real `current_epoch_i` consumers

**Contradiction:** `M02 MAS.md:55` — `current_epoch_o … Broadcast to M03/M08/M09/M10/M11/M12/M13/M16.`
Cross-checking real `current_epoch*_i` input rows on disk: M04, M06, M14, M17, M18 each declare
`current_epoch_i` "from M02 epoch bus" (grep counts M04=4, M06=4, M14=4, M17=5, M18=5) but are
**absent** from M02's list; conversely the list names **M11** (which owns `link_epoch_q`, NOT M02's
epoch — F-01 / `M11 MAS.md:52`) and **M08** (whose `current_epoch_i` depends-on is M05, `M12 MAS.md:56`
sources hipi-side epoch "from M05" and M08's is likewise not the direct M02 fan-out).

**RTL impact:** a builder wiring strictly from M02's driver-side fan-out leaves M04/M06/M07(after
F-03)/M14/M17/M18 epoch inputs undriven, and would wrongly wire M11 to the system epoch (which would
*mask* F-01 with a different bug). **Minimal closure:** rewrite `M02 MAS.md:55` fan-out to the true
consumer set and drop the modules that source their epoch elsewhere (M08 via M05, M11 link-local).

### [MEDIUM] F-07 — M02 clock/PLL-leg (`0x64`/`0x65`) `event_epoch` cannot be fault-atomic when clk_sys is dead, yet the row claims "ATOMICALLY at fault detection"

**Contradiction:** `M02 MAS.md:48` — `m02_first_fault_event_epoch_o … M02 stamps its own
current_epoch_o[15:0] … ATOMICALLY at fault detection (ref→clk_sys synced on recovery)`. For a
common-mode clk_sys/PLL death (`0x64` CLOCK_LOSS / `0x65` PLL_NEVER_LOCK, `M02 MAS.md:44`), clk_sys is
stopped, so `current_epoch_o` (a clk_sys register, `M02 MAS.md:55` reset `por_n`) is frozen/unsamplable
at the fault instant; the record only materializes "on recovery," at which point the stamped epoch is
the post-recovery value — i.e. exactly the back-fill F-03 (the invariant) forbids. The two clauses
"ATOMICALLY at fault detection" and "synced on recovery" are mutually exclusive for this fault class.

**RTL impact:** the M02 clock-leg first-fault record carries a non-fault-instant epoch for the one
fault class where the epoch machinery matters most (fault observability itself is fine — the clockless
irq OR, `M01 FSM.md:19`, still fires). **Minimal closure:** state the M02 clock/PLL-leg `event_epoch`
is best-effort-on-recovery (like `reset_cause`/`launch_sequence`, `first_fault_event.yaml:314-315`
`fault_atomic:false`), OR stamp it from a ref-domain latched epoch snapshot; drop "ATOMICALLY at fault
detection" for `0x64`/`0x65`.

### [MEDIUM] F-08 — the gate never validates epoch-basis compatibility, `fill_ownership.owner` existence, per-producer `aggregator_leg`, or `clock_domain` CDC-consistency (the machine causes of F-01/F-02)

**Contradiction / reproduction (R3 lane, corroborated):** beyond the M01/M05 blind spot (F-04), the
gate has no check that (a) a producer's stamped epoch register basis matches the aggregator's clk_sys
compare (`first_fault_event.yaml:105`) — so F-01 passes green; (b) `fill_ownership.*.owner`
(`:314-316`) resolves to a real `mas/M##_*` dir — setting it to `M99_NONEXISTENT` passes; (c)
`producer_legs[].aggregator_leg` is consistent with `aggregator_legs` membership and
`capture_producers[code].leg` — an internal routing contradiction passes; (d) a producer's
`clock_domain` matches `capture_legs[leg].clock_domain` and a cross-domain pair names a 168-bit CDC —
so F-02's clk_sys/clk_hipi contradiction passes green.

**RTL/gate impact:** these are the *machine-check gaps* that let F-01 and F-02 exist; they are grouped
as one MEDIUM because their closure is the same work item as F-04's closure (extend the gate to the
aggregator/epoch layer). **Minimal closure:** add the four assertions above to the gate and
negative-mutation-test each (the C3H harness discipline).

## 5. LOW

### [LOW] F-09 — M01 §8 mislabels the M13 leg CDC as `u_ff_cdc_hipi`
`M01 MAS.md:137` tags the M13 edge `u_ff_cdc_hipi`, but M13's first-fault bundle is entirely clk_sys
(`M13 MAS.md:41-47`) and does not traverse a CDC. Harmless functionally (would be clk_sys→clk_sys) but
inconsistent with the port domain; entangled with F-02's resolution. **Closure:** set the M13 row CDC
column to "none (clk_sys same-domain)" once F-02 is decided.

### [LOW] F-10 — M01 aggregator fill-path input for `launch_sequence` is unspecified
`first_fault_event.yaml:315` makes M08 the `launch_sequence[31:0]` owner, filled live at aggregation;
`M02 MAS.md` exposes `m02_reset_cause_o[7:0]` (a real tap for reset_cause), but no dedicated
M08→M01-aggregator launch_sequence port is named — M08 exposes launch_sequence only via its M05
mailbox. Wireable (M01 instantiates M08) but not contract-specified. **Closure:** name the M08
launch_sequence tap in M01 §5/§8 and YAML `fill_ownership`.

### [LOW] F-11 — LEG_HIPI 3-way `u_ff_cdc_hipi` serialization worst-case latency unquantified
`first_fault_event.yaml` LEG_HIPI members {M11, M13, M12-hipi} share the single single-outstanding
`u_ff_cdc_hipi`; `assert_m11_first_fault_escape_independent_of_ctrl_mailbox` correctly proves
independence from the M13 120/51 *data* mailbox, but M11's first-fault still queues behind an in-flight
M12-hipi first-fault on the shared CBB. Bounded (hold-until-ack, ≤3 serial × bounded-ack 4) but the
"bounded" worst case is not stated. (Resolve after F-02, since M13's presence in this merge is itself
contradictory.) **Closure:** state the 3-way serialization bound in the F-07 assertion.

### [LOW] F-12 — `recover_retry_count_q[1:0]` fires at `>= 2'd3` (threshold == counter max); correctness rests entirely on the saturation assertion
`M02 tasks.md`/`FSM.md:56,71-73` + `verification.md:25` (`assert_m02_recover_retry_count_no_wrap`). A
2-bit up-counter reaching 3 then holding is only safe if it saturates; the design's own rule
(`2^(N+1)>THRESHOLD`, here 4>3) is satisfied and a bindable no-wrap assert exists, so it is defended —
but it is the tightest counter in the design with zero headroom for a future retry-limit bump.
**Closure:** none required for correctness; consider `[2:0]` for parity/headroom.

## 6. Regression surface re-audited (independently verified CLEAN — not inherited)

The C3H round did **not** regress the previously-clean full-system areas. Independently re-derived from
live disk (R4 lane + main-agent machine sweeps):

- **F-01(C3G, CRITICAL) — genuinely closed at the PORT layer:** all 16 producer→M01 first-fault
  bundles (14 producers + M09/M12 dual-side) have a real, width-matched, uniquely-driven/uniquely-sunk
  M01 §8 input row + distinct ack (`M01 MAS.md:126-141`), and M05 exposes ONLY the single 152-bit
  post-arbitration mailbox `first_fault_evt_payload_i[151:0]` (`M05 MAS.md`), zero `m##_first_fault_*_i`
  producer inputs. The structural dangling-output CRITICAL is closed. (The remaining first-fault
  defects F-01/F-02/F-03 here are epoch/domain/basis, not dangling ports.)
- **M07 watchdog:** `watchdog_count_q[8:0]` / `>= 9'd256` / no-wrap + fires-at-256 asserts, consistent
  across all six M07 files; zero residual `==256` or `[7:0]`. PASS (F-06 of C3H holds).
- **M02 counters + PLL ladder:** `order_wait_count_q[6:0] >= 7'd64`, `recover_retry_count_q[1:0] >=
  2'd3`, no-wrap; PLL lock-wins-at-exact-deadline ladder identical in FSM/datapath/tasks. PASS
  (C3H F-11/F-12 hold; the epoch-atomicity nit is F-07 above, a different issue).
- **M13 120/51 CDC:** request 16+1+64+3+32+4=120, response 16+1+2+32=51; two `cbb_req_ack_sync`
  (120/51); RDATA[31:0] present; WSTRB[3:0] carried; epoch16 both mailboxes. PASS. (The clk-domain
  issue is on the M13 *first-fault* leg, F-02 — the data mailboxes are correct.)
- **M09/M12 dual-domain split:** each bridge exposes two independent per-domain bundles with distinct
  valid/payload/event_epoch/ack (`M09 MAS.md:59-72`, `M12 MAS.md:63-76`); drain=1088 both sides,
  de-conflicted from M13/M16 `6'd32`. PASS (C3H F-05 holds).
- **M10 fairness:** tracked as OPEN G4 JasperGold obligation (`open_item_ledger.yaml` OI-M10-FAIRNESS,
  `M10 verification.md`), NOT falsely proven; owner-gate asserts present. PASS (honestly open).
- **RDL 8 we-registers:** independent systemrdl-compiler elaboration → 8 FIRST_FAULT parents, 7
  non-VALID tile [151:0] exactly (152), VALID FSM-sourced. PASS.
- **CRC9 / TSV=2342 / pins=2645 / drain values / RDL header / freshness / self-hash / frozen RTL
  0-diff / 18×6=108 / 0 open handoffs:** all independently recomputed/confirmed clean (§0).
- **reset_cause/launch_sequence atomicity honesty (C3H F-09):** `first_fault_event.yaml:314-315`
  `fault_atomic:false` consistently; no residual "sticky snapshot latched at capture" strong claim
  survives (grep empty). PASS.

## 7. Root-cause synthesis

The C3H round correctly closed the C3G **structural** CRITICAL (dangling producer outputs → real M01
ported home) and the counter/watchdog/dual-domain HIGHs. But it introduced a **semantic** first-fault
family in the same blind region: the epoch-drop machinery assumes every producer stamps the clk_sys
system epoch, while M11 stamps a link-local epoch (F-01, CRITICAL — silent HIPI RAS loss), M07 has no
epoch source port at all (F-03), the M13 leg's clock domain contradicts both authorities (F-02), and
the M02 clock-leg epoch can't be fault-atomic (F-07). The reason all of this shipped machine-green is
identical to C3G's: **the gate does not read the layer where the defect lives** — this time the M01
aggregator MAS.md, the M05 §11.3 bit-map, and the per-producer epoch *source/basis* (F-04, F-08),
proven by an independent mutation (delete an M01 sink row → gate still 14/14). The machine spine is
trustworthy; the datapath it certifies is instantiable but **not yet functionally correct** on the
HIPI first-fault leg.

## 8. Verdict + stop point

- **CRITICAL=1, HIGH=4, MEDIUM=5, LOW=4.**
- **Harness gate FAIL** (`CRITICAL==0 && HIGH<=2` → 1 CRIT, 4 HIGH).
- **Project strict gate FAIL** (`CRITICAL==0 && HIGH==0` → 1 CRIT, 4 HIGH).
- RTL readiness governed by the strict gate: **NOT READY.** `ready-for-rtl` **NOT opened**.

**Constraints honored (read-only):** no writes to idea/PRD/ARCH/MAS/RDL/scripts/mas.json/RTL/
`.claude/**`; no finding fixed; no residual written; no handoff opened or closed; `ready-for-rtl` not
declared. This review artifact is the **sole file written**. Frozen black-box RTL zero-diff
(git-verified). All Python via `BB_CAD_PYTHON`; gate/mutation evidence written only to `/tmp` mkdtemp
copies (no `rm`, no design-tree writes).

Per the standing spec-review-iteration policy (pause before each retry — do not auto-iterate), **no
fix round is auto-started.** The correct next step is an explicitly-authorized directed fix round
(C3I) closing F-01 (M11 epoch basis — the load-bearing CRITICAL), F-02 (M13 leg clock-domain), F-03
(M07 epoch source port), and F-04 (extend the gate to the M01/M05 MAS layer + epoch-basis/source
checks, negative-mutation-tested), then a fresh independent re-review. Flow stays at the **G3 user
gate** pending that authorization.


