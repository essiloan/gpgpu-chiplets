---
title: "gpgpu_chiplets — G3 recursive strict spec-review (post-C3I / round C3J)"
review: g3_recursive_post_c3i
date_utc: 2026-07-13T14:14:32Z
mode: read-only
authority: >
  Explicit user authorization for a fresh independent recursive strict post-C3I re-review (round
  C3J). Inherits NONE of C3I's CLOSED / PASS-18/18 / mutation-32/32 / "would-PASS" conclusions;
  the C3I fix artifact (spec_fix_g3_round_c3i_first_fault_epoch_gate_hardening_20260713-132007Z.md)
  and the post-C3H review are used ONLY as a change index. Read-only: no idea/PRD/ARCH/MAS/RDL/
  scripts/mas.json/RTL/.claude/handoff/residual writes — this review artifact is the sole file
  written. All gate/mutation reproduction ran on mktemp copies under /tmp (no design-tree writes,
  no rm of design artifacts).
reviewers: >
  4 non-overlapping read-only lanes (R1 first-fault topology + epoch + CSR/RDL sink; R2 CDC/FSM/
  reset; R3 interconnect/HIPI/memory/deadlock; R4 full-system RTL-authoring completeness) +
  main-agent independent live-disk reproduction of every CRITICAL/HIGH (not concatenation of
  sub-agent conclusions).
predecessors:
  - spec_review_g3_recursive_post_c3h_20260713-110608Z.md   # change index only
  - spec_fix_g3_round_c3i_first_fault_epoch_gate_hardening_20260713-132007Z.md  # change index only
machine_state:
  yaml_parse: "38/38 parse OK (independently re-run)"
  json_parse: "all design JSON parse OK"
  rdl_elaborate: "OK 0-error (systemrdl 1.32.2); 8 FIRST_FAULT we-register instances (VALID/SEQ/CODE/REQID/ADDR_LO/ADDR_HI/SYNDROME/RESET_CAUSE) + FIRST_FAULT_CLEAR (W1C); 7 non-VALID data fields tile [151:0] = 32+8+8+64+32+8 = 152"
  semantic_contract_gate: "PASS (ok=18 fail=0 error=0 / 18) — independently re-run; evidence_sha256 a8ecd125d98f7c9dfd1bb73eba01643319653ae9fd212712000ca56eee015aac (byte-identical to C3I stored)"
  gate_negative_mutation_suite: "32/32 caught (20 original + N1..N12); unmutated baseline PASS 18/18 (non-vacuous) — independently re-run"
  verify_mas_outputs: "ok=true checked=129 skipped_self=1 drift=0 missing=0 — independently re-run"
  mas_json_self_hash: "stored d5b4144b839ae11fa7976985f496302d42713fefd1d39c04ff19356589734947 == C3I claimed; verify_mas_outputs self-entry-aware check ok"
  frozen_blackbox_rtl: "rtl/gpgpu/** + rtl/dram/** zero-diff (git porcelain 0 lines)"
  module_completeness: "18/18 six-file sets present (108 .md files)"
  open_handoffs: 0
  ready_for_rtl_handoff: "not open (only superseded copies in .handoff/closed/ from 2026-07-11)"
findings:
  CRITICAL: 1
  HIGH: 2
  MEDIUM: 2
  LOW: 3
gates:
  harness_gate: "FAIL (predicate CRITICAL==0 && HIGH<=2 → 1 CRITICAL present)"
  project_strict_gate: "FAIL (predicate CRITICAL==0 && HIGH==0 → 1 CRITICAL + 2 HIGH)"
verdict: STRICT-FAIL-AND-HARNESS-FAIL
ready_for_rtl: NOT-OPENED
---

# gpgpu_chiplets — G3 recursive strict spec-review (post-C3I, round C3J)

Fresh, independent, read-only recursive review commissioned after the C3I directed-fix round. It
inherits **none** of C3I's "CLOSED / PASS-18/18 / mutation-32/32 / would-PASS" conclusions; the C3I
and post-C3H artifacts are treated only as a change index pointing at what to re-scrutinize. Four
non-overlapping reviewer lanes re-derived from live disk, and the **main agent independently
reproduced every CRITICAL/HIGH against the live files** (with its own `mktemp`-copy gate mutations,
not the vendored harness) before ratifying it.

**Headline.** C3I's four targeted first-fault/epoch fixes are **genuine and disk-verified**: F-01
(M11 now stamps the SYSTEM `current_epoch_hipi_i`, not `link_epoch_q`), F-03 (M07 now has a real
`current_epoch_i` input row), F-02 (M13 first-fault relocated to clk_sys/LEG_CTRL/no-CDC in every
authority), and F-07 (M02 `0x64`/`0x65` epoch reclassified recovery-time best-effort). C15/C16/C17/
C18 are non-vacuous and have real teeth — my independent mutations confirm C15 catches an M11
link_epoch regression, C17 catches an M13 clock-domain lie, and C9 catches a producer ack-direction
swap. **BUT the round did not deliver the one thing the C3H F-04 finding actually asked for** — a
gate check that opens `M01 MAS.md`. The aggregator's own port surface (§8 sink rows, §7 envelope
arithmetic) and the M05 fault-code authority (§12/§13) remain **completely unread by the gate**, so
two real, RTL-blocking defects ship machine-green: an **8-bit M03 recovery-drain watchdog compared
`== 256` (dead escape → unbounded RECOVERY hang, CRITICAL)** and an **M05 §12/§13 self-declared
"authoritative" fault-code table that contradicts `error_code.yaml` (HIGH)**. This is the C3G/C3H
failure mode recurring one module over: *machine PASS ≠ semantic correctness*, because the gate
still does not read the layer where the defect lives. **Both gates FAIL.**

---

## 0. Read scope + commands run (evidence basis)

**Files read in full / targeted (main agent, live disk):**
`spec_review_g3_recursive_post_c3h_20260713-110608Z.md`,
`spec_fix_g3_round_c3i_first_fault_epoch_gate_hardening_20260713-132007Z.md` (change index only);
`mas/M01_gpgpu_chiplet_top/{MAS,tasks}.md` (§5/§5.1/§6/§7/§8), `mas/M02_clock_reset_manager/{MAS,FSM}.md`
(§7 distribution + §5 sequencer + counters), `mas/M03_local_system_controller/{MAS,FSM,tasks,datapath}.md`,
`mas/M05_system_csr/MAS.md` (§11.3/§11.3.1/§12/§13), `mas/M07_axil_ctrl_fabric_1m2s/{MAS,FSM,verification,DFT}.md`,
`mas/M11_hipi_endpoint/{MAS,FSM,verification,tasks}.md`, `mas/M12_hipi_mem_cdc_bridge/MAS.md`,
`mas/M13_hipi_ctrl_cdc_bridge/{MAS,FSM}.md`, `mas/M15_dram_stack_blackbox/tasks.md`,
`mas/M14_dram_stack_controller/FSM.md`, plus all-18 `current_epoch*_i` port sweeps;
`mas/interfaces/first_fault_event.yaml`, `mas/interfaces/axi4_lite_32.yaml`,
`arch_spec/ID/error_code.yaml`, `arch_spec/REG/system_registers.rdl`, `mas/module_tree.md`,
`mas/mas.json`, `scripts/semantic_contract_gate.py` (C9/C10/C13/C14/C15/C16/C17/C18 bodies read),
`scripts/semgate_mutation_harness.py`.

**Machine sweeps (all via `BB_CAD_PYTHON=/home/s8/Babel/.venv/bin/python`), independently re-run:**
- Semantic gate → **PASS 18/18** (`evidence_sha256 a8ecd125…`, byte-identical to C3I stored), per-check enumerated, non-vacuous.
- Mutation harness → **32/32 caught**, unmutated baseline PASS 18/18.
- `verify_mas_outputs.py --mas-path mas/mas.json` → **ok=true, checked=129, skipped_self=1, drift=0, missing=0**.
- SystemRDL real elaboration → 0-error; 8 FIRST_FAULT we-registers + FIRST_FAULT_CLEAR; 7 data fields tile [151:0]=152.
- 38/38 YAML parse; all JSON parse; 18×6 = 108 module files; `git porcelain rtl/gpgpu rtl/dram` = **0 lines**.
- `mas.json` self-hash stored `d5b4144b…` == C3I claim (self-entry-aware freshness check ok=true).
- **Independent adversarial mutations (own `mktemp` copies, NOT the vendored harness)** — see §3 G3.

**Machine PASS vs semantic verdict (explicit separation).** The machine spine is genuinely green
(parse, RDL, freshness 0-drift, gate 18/18, mutation 32/32, frozen RTL 0-diff, 18×6, self-hash). **None
of that certifies the semantic defects below**, all of which live at the module-MAS layer the gate
does not read (M03 counter width, M05 §12/§13 authority, M01 §7/§8 aggregator surface, epoch-source
provenance). A green machine layer over a semantically broken control-plane counter is exactly the
C3G/C3H failure mode, recurring.

---

## 1. Gate computation (both predicates, computed separately)

Count: **CRITICAL=1, HIGH=2, MEDIUM=2, LOW=3.**

- **Harness gate** `CRITICAL==0 && HIGH<=2` → **FAIL** (1 CRITICAL present; the HIGH count alone would pass, the CRITICAL does not).
- **Project strict gate** `CRITICAL==0 && HIGH==0` → **FAIL** (1 CRITICAL, 2 HIGH).

Both predicates fail. **RTL readiness is governed by the strict gate: NOT READY.** `ready-for-rtl`
stays closed.

---

## 2. CRITICAL

### [CRITICAL] G1 — M03 RECOVERY drain watchdog is an 8-bit counter compared `== 256`: the escape is unreachable, RECOVERY can hang forever (dead-counter class, the exact bug already fixed in M07/M13/M16 — M03 was missed)

**Contradiction (all quoted from live disk):**
- Timer width: `mas/M03_local_system_controller/FSM.md:66` — "**Timer**: `recovery_drain_count_q`
  (**8-bit**; clk_sys increments while `state==RECOVERY && (|m02_busy_i)`)." Also
  `M03 tasks.md:34` — "…+ `recovery_drain_count_q` (**8-bit**) + …".
- Threshold: `FSM.md:68` — "**Threshold**: `RecoveryDrainTimeoutCycles = 256`"; `MAS.md:48` /
  `tasks.md:12,19` identical.
- Compare (the escape trigger): `FSM.md:39` transition row — "`RECOVERY |
  recovery_drain_count_q**==**RecoveryDrainTimeoutCycles (C-04 drain watchdog) | LOCKED_FAIL_STOP`";
  `FSM.md:70` "**Event**: `recovery_drain_count_q == RecoveryDrainTimeoutCycles`"; assertion
  `FSM.md:81` `assert_m03_recovery_drain_timeout_to_failstop` binds `recovery_drain_count_q==RecoveryDrainTimeoutCycles`.
- `datapath.md:15` states the implementation form outright: "…the watchdog compare is one **8-bit
  equality**."

**Independent reproduction (main agent):** an 8-bit register holds 0..255; `256 = 9'b1_0000_0000`
is **not representable in 8 bits**, so `recovery_drain_count_q == 256` is **permanently false**. With
a domain stuck busy the counter increments 0→255→(wrap)→0… and the `RECOVERY → LOCKED_FAIL_STOP`
C-04 arc is never taken. This directly violates the module's own invariant `FSM.md:143` — "RECOVERY
is bounded: RecoveryDrainTimeoutCycles guarantees either RESET (success) or LOCKED_FAIL_STOP (fatal)
— **no infinite RECOVERY**." The invariant is false as written.

**This is a known bug class the design already fixed elsewhere and missed here.** The identical
`count[N:0]==THRESHOLD, 2^(N+1)<=THRESHOLD` dead-escape was fixed for M07
(`watchdog_count_q[8:0] >= 9'd256`, `datapath.md:44-45` "an 8-bit `[7:0]` counter … can NEVER equal
256 … 9-bit `2^9=512>256` + `>=` closes it") and for M13/M16 (`[5:0] >= 6'd32`); M02 uses the same
`>=`/no-wrap convention (`recover_retry_count_q[2:0] >= 3'd3`, `order_wait_count_q[6:0] >= 7'd64`).
M03 alone was left on the pre-hardening `[8:0]`-named-but-`==`-compared form. (MEMORY note
`gpgpu_m13_m16_drain_counter_dead` records the rule; M03 is a fresh instance of it.)

**RTL impact:** an RTL author implementing M03 §4 literally builds a watchdog that never trips; a
stuck domain hangs RECOVERY indefinitely with no escalation to LOCKED_FAIL_STOP. The C-04
liveness/security safety mechanism (a fatal quiesce on undrainable domains) is **inert**. This is a
top-level RAS/liveness safety defect, not a cosmetic one.

**Gate-invisibility:** the semantic gate **never opens M03** (grep of the gate for `M03` /
`recovery_drain` / any dead-counter/width check = **0 hits**), and there is no generic
`count[N:0]==THRESHOLD` mutation in the 32-mutation suite. So it passes 18/18. Same blind-spot family
as G3.

**Minimal closure:** widen `recovery_drain_count_q` to 9-bit `[8:0]` (`2^9=512>256`) and change the
compare to `>= 9'd256` (saturating, no-wrap), matching M07. Update the mirror sites (`MAS.md:45`,
`FSM.md:66/70`, `datapath.md:15`, `tasks.md:34`) and the two `verification.md` assertions to `>=`.
Add a gate check + negative mutation covering `count[N:0]==THRESHOLD where 2^(N+1)<=THRESHOLD`
tree-wide.

---

## 3. HIGH

### [HIGH] G2 — M05 §12/§13 is a stale SECOND fault-code/reqid authority that self-declares "authoritative" and contradicts `error_code.yaml` (lists a withdrawn code as live; omits 10 live C3G codes and 7 reqids)

**Contradiction (both on live disk):**
- `mas/M05_system_csr/MAS.md:398-403` declares itself the source of truth: "fault_code[7:0]
  **authoritative** encoding … **The main agent MUST mirror this table into
  `arch_spec/ID/error_code.yaml`** (M05 is the authoritative source…)."
- But the M05 §12 table (`MAS.md:406-431`) ends at `0x65` and **lists `0x34 | protocol |
  AXI_ORPHAN_W_BEAT` as a live captured code** (`MAS.md:420`).
- `arch_spec/ID/error_code.yaml:71,98-99` has **WITHDRAWN/tombstoned 0x34**:
  "`0x34: {name: AXI_ORPHAN_W_BEAT, status: withdrawn, round: c3g, … provenance_only: true}`" —
  "M10 Decision-2 withdrew orphan-W terminal path; no producer leg sources it."
- M05 §12 is **missing 10 real C3G codes** present and owned in `error_code.yaml`:
  `0x35 EPOCH_HANDOFF_STALE` (M13), `0x36 CTRL_PA_HI_VIOLATION` (M06), `0x37 DRAM_ADDR_CANONICALITY`
  (M14), `0x45 DEBUG_ILLEGAL_IR` (M16), `0x66 CTRL_DRAIN_STUCK` (M06), `0x67 CTRL_FABRIC_WATCHDOG`
  (M07), `0x68 DFT_MBIST_FAIL` (M17), `0x69 DFT_FPP_FRAMING` (M18), `0x6A FABRIC_SERVICE_TIMEOUT`
  (M10), `0x6B RESET_SEQ_ORDER_BLOCKED` (M02) (`error_code.yaml:73-95,161-183`).
- M05 §13 requester_id table (`MAS.md:461`) stops at `0xF4` + "`0xF5–0xFF` reserved", but
  `error_code.yaml` allocates `0xF5..0xFB` with real meanings (epoch_handoff / fabric / ctrl_drain /
  dft / debug_jtag / reset_sequencer / hipi_link).

**Independent reproduction (main agent):** read M05 §12 (ends 0x65, 0x34 present) and cross-read
`error_code.yaml` (`fault_code_numeric_map` 0x35/0x36/0x37/0x45/0x66–0x6B present; `fault_code_withdrawn`
0x34). The two authorities genuinely disagree, and the one that *declares itself* the source of truth
is the wrong/stale one.

**RTL impact:** an RTL coder implementing the `FIRST_FAULT_CODE` enum from the *self-declared*
authority (M05 §12) would implement a **withdrawn 0x34** (no producer will ever assert it — dead
decode) and **omit 9-10 valid codes** (M06/M07/M10/M13/M14/M16/M17/M18/M02 first-fault codes would
have no CSR-side enum), and tie `requester_id 0xF5–0xFB` as "reserved" though they are the real
non-transaction fault sources. This is a live cross-authority contradiction on the fault-code
contract — the same "two authorities, gate reads only one" class as G3.

**Gate-invisibility:** C10 cross-checks `error_code.yaml ↔ first_fault_event.yaml` only; **no check
opens M05 §12/§13**. Passes 18/18.

**Minimal closure:** either (a) update M05 §12/§13 to the C3G+C3I code/reqid set (tombstone 0x34; add
0x35/0x36/0x37/0x45/0x66–0x6B and reqids 0xF5–0xFB), OR (b) demote §12/§13 to "informative — see
`error_code.yaml` (authoritative)" and remove the "M05 is the authoritative source / MUST mirror"
language. Add gate check C19 reading M05 §12 rows, cross-checked against
`fault_code_numeric_map ∪ fault_code_withdrawn`, negative-mutation-tested.

### [HIGH] G3 — the C3H F-04 gate blind spot is NOT fully closed: the gate still never opens `M01 MAS.md` — deleting all 16 aggregator sink rows OR corrupting the §7 envelope arithmetic ships PASS 18/18

**Context.** C3H F-04 asked for a gate check that "(1) opens `M01 MAS.md §8` and asserts every
producer leg has a matching active input sink row + ack; (2) parses M01 §7 envelope arithmetic to
168." C3I added C15/C16/C17/C18 — but these harden the **producer** MAS side and the **YAML** side;
**none of them open `M01 MAS.md`**. C14 (which the gate labels "producer→leg→CDC→M01→M05 graph: 0
dangling") builds its graph purely from `first_fault_event.yaml` + `error_code.yaml` +
`module_tree.md` (`scripts/semantic_contract_gate.py:1000-1093`); its "0 dangling" is about the YAML
leg declarations, **not** the M01 §8 physical sink rows or the §7 envelope sum.

**Independent reproduction (main agent, own `mktemp` copies — not the vendored harness):**
- Baseline gate on the copy → **PASS 18/18**.
- **MUT-A** delete the M11 producer sink row from `M01 MAS.md:§8` → **still PASS 18/18**.
- **MUT-A2** delete **all 16** producer sink rows from `M01 MAS.md §8` → **still PASS 18/18**.
- **MUT-F** corrupt the `M01 §7` envelope arithmetic line `= … = **168**` → `**152**` → **still PASS 18/18**.
- **MUT-G** change M11's `current_epoch_hipi_i` depends-on from "M02 epoch bus" → "M99 ghost source"
  → **still PASS 18/18** (source-attribution unchecked; see G4).
- (Contrast — teeth confirmed: **MUT-C** M11 event_epoch basis→`link_epoch_q` → **FAIL C15**;
  **MUT-D** M13 producer clock clk_sys→clk_hipi → **FAIL C17**; **MUT-E** M07 ack `in`→`out` → **FAIL C9**.)

**RTL/gate impact:** the gate's 18/18 PASS does **not** certify the relocated aggregator's own port
surface. A deleted producer→M01 input sink row — the exact F-01(C3G)-class structural defect the
whole first-fault program exists to prevent — ships green; so does a corrupted envelope-width
statement. The gate is again coverage-bounded at the M01 boundary. This is also the machine cause of
G1 (M03 counter) and G2 (M05 authority): a systemic "the gate reads YAML + producer MAS, never the
consumer/aggregator/CSR MAS" gap.

**Minimal closure:** add checks that (1) open `M01 MAS.md §8` and assert every `producer_legs[].ports.*`
has a matching active input sink row + distinct ack in M01 (mirror of C9 for the sink side); (2) parse
`M01 §7` envelope arithmetic to 168 with the same `[hi:lo]` map as C12; (3) resolve each producer
epoch-input **depends-on** to a module that actually drives it (closes G4); (4) open `M05 §12/§13`
(closes G2). Negative-mutation-test each (the C3H/C3I discipline that MUT-A/A2/F/G escape today).

---

## 4. MEDIUM

### [MEDIUM] G4 — epoch-source provenance is contradictory: M08/M09/M12 name **M05** as their `current_epoch` source, but M05 has ZERO epoch output; M11's "same source as M12/M13" justification is self-false

**Contradiction (all on live disk):**
- `M08 MAS.md:43` — `current_epoch_i[15:0] … | M05 (clk_gpgpu current_epoch) |`;
  `M09 MAS.md:50-51` — `current_epoch_{gpgpu,mem}_i … | M05 |`;
  `M12 MAS.md:56-57` — `current_epoch_{hipi,mem}_i … | M05 |`.
- `M05_system_csr/MAS.md` has **zero** `current_epoch` ports (grep `current_epoch*_o` = 0; grep any
  epoch out = 0). M05 consumes the 16-bit epoch only as a **field inside** the 152-bit first-fault
  payload; it neither sources nor redistributes a `current_epoch` bus.
- The true owner is M02: `M02 MAS.md:55` `current_epoch_o[15:0] … M02 owns the single source`, and
  M02 §7 lists M08/M09/M12 as receiving it "M02 → top epoch bus".
- `M11 MAS.md:44` justifies its own epoch input as "M02 epoch bus … **same source M12 hipi-side/M13
  use**" — but M12-hipi's depends-on says **M05** and M13's says **M02 epoch bus**, so the three
  do NOT share a named source and M11's rationale is internally false.

**Independent reproduction (main agent):** confirmed M05 has no epoch output and M08/M09/M12 name it
as source; confirmed M11/M12/M13 depends-on disagree. Corroborated by R1 (F-R1-04) and R2 (Finding 2)
independently.

**RTL impact:** MEDIUM, not a guaranteed dangling net (M01 is the top integrator and the epoch bus is
physically M02-sourced), but the **depends-on column is the wiring contract** at this abstraction
(M01 `tasks.md` instantiates modules with `(...)` and specifies no per-net wiring — §8's contract is
the port tables + M02 §7 + depends-on). An RTL author wiring M08/M09/M12 epoch from the named "M05"
source finds M05 exposes no such port → either they hunt for the real source (M02) or tie it off. The
gate does not resolve depends-on to a real driver (MUT-G: M99 ghost passes), so this is invisible.

**Minimal closure:** change the depends-on/source cell on `M08:43`, `M09:50-51`, `M12:56-57` from
`M05` to `M02` (matching the other consumers); fix `M11:44`'s "same source M12/M13" note to name M02.
Add the depends-on-resolves-to-a-real-driver gate check (part of G3 closure).

### [MEDIUM] G5 — M02 §7 epoch fan-out is incomplete (6 real consumers absent) and carries stale port/module names; C16 only checks the forward direction

**Contradiction (on live disk):**
- `M02 MAS.md:55` + §7 Distribution table (`:123-134`) name exactly **8** consumers:
  M03/M08/M09/M10/M11/M12/M13/M16.
- But **14** modules declare a real active `current_epoch*_i` input row: the 8 above **plus M04, M06,
  M07, M14, M17, M18** (`M04:27`, `M06:20`, `M07:45` [C3I F-03], `M14:20`, `M17:28`, `M18:20`) — each
  sourced "from M02 epoch bus". The 6 are absent from M02's §7 fan-out contract.
- Stale names in §7: the M11 row (`:131`) names port `current_epoch_i` and module
  `hipi_link_ctrl_replay`, but M11's real port is `current_epoch_hipi_i` and its module is
  `hipi_endpoint`; the M13 row (`:133`) says `current_epoch_i` while M13 declares
  `current_epoch_hipi_i`/`current_epoch_sys_i`.

**Independent reproduction (main agent):** enumerated all-18 `current_epoch*_i` rows (14 modules) vs
M02 §7 (8 modules); set-difference = {M04,M06,M07,M14,M17,M18}. Read C16 body
(`semantic_contract_gate.py:1207-1280`): it asserts only that every §7-**named** consumer HAS an
epoch input (forward direction), and self-documents (`:1200-1204`) that "the reverse … is
intentionally NOT required." Corroborated by R1 (F-R1-02) and R2 (Finding 1).

**RTL impact:** an integrator wiring the epoch bus strictly from M02's §7 list leaves M04/M06/M07/
M14/M17/M18 epoch inputs undriven → their `event_epoch` stamps float/tie-0 → the M01 stale-epoch drop
malfunctions for those 6 producers (the mirror of the F-01/F-03 defect on the source side). The stale
port/module names would mislead a name-matching wiring pass.

**Minimal closure:** extend M02 §7 fan-out + distribution table to all 14 epoch consumers with real
(per-side where applicable) port names and current module names, OR add a note that first-fault epoch
consumers are the 14 enumerated in `first_fault_event.yaml`. Extend C16 to check the reverse
direction with exact port names.

---

## 5. LOW

### [LOW] G6 — LEG_HIPI shared `u_ff_cdc_hipi` 2-way serialization worst-case latency still unquantified (C3H F-11 only partially closed)
C3I correctly reduced the shared set from 3-way {M11,M13,M12_hipi} to **2-way {M11, M12_hipi}** by
moving M13 to LEG_CTRL (`first_fault_event.yaml` member_order `LEG_HIPI [M11, M12_hipi]`; M01 §5.1).
`assert_m11_first_fault_escape_independent_of_ctrl_mailbox` (`M11 verification.md:61`) proves
independence from the M13 120/51 **data** mailbox and states the escape completes "within the bounded
`u_ff_cdc_hipi` latency" — but the **numeric** worst case for M11 queuing behind an in-flight
M12_hipi first-fault on the single shared CBB is still stated only qualitatively ("bounded"), not as
a cycle count. Lower severity than at C3H (2-way vs 3-way) but the C3H F-11 ask ("state the
serialization bound") is still open. **Closure:** add `≤ 2 × FIRST_FAULT_ACK_MAX_CYCLES + sync
round-trip` to the assert text, or a dedicated `assert_m11_first_fault_leg_hipi_serialization_bound`.

### [LOW] G7 — "frozen matrix §N" citations are dangling `/tmp` references
M02/M07/M11/M13/M16 cite "frozen matrix §2/§3/§4/§5" as the fault_code/reqid/leg authority (e.g.
`M02 MAS.md:44` "per /tmp frozen matrix §3"). No in-repo `frozen_matrix` file exists — it was a
scratch file that will not exist at RTL time. The content did land in `error_code.yaml` +
`first_fault_event.yaml` + M05 §12/§13, so traceability-only. (Independently surfaced by R1 F-R1-03.)
**Closure:** replace "frozen matrix §N" with the real in-repo authority paths.

### [LOW] G8 — M15 `tasks.md:27` carries stale `WRITE → wr_rsp_code=DECERR` wording superseded by RC-13 (both directions SLVERR+poison)
`M15 tasks.md:27` still states the withdrawn Round-C2 write=DECERR asymmetry, while the same file's
RC-13 (`tasks.md:82-83`) and `M14 FSM.md:51` both correctly say refresh-collision → SLVERR+poison in
BOTH directions (DECERR reserved for decode-miss only). The live M14/M15 FSM tables are unambiguous,
so an RTL author is not blocked — stale-doc hygiene only. (Independently surfaced by R4 LOW-1/LOW-2;
R4 also confirmed M14 row 51 already reads SLVERR, so M15's "MUST be synced by the main agent"
forward-reference note is itself stale.) **Closure:** delete/annotate the superseded line in
`M15 tasks.md:27`.

---

## 6. C3I fix verification — what genuinely landed (independently confirmed)

Each C3I closure was re-derived from live disk (not inherited). The four first-fault/epoch fixes are
**real at the port-table/authority layer**:

- **F-01 (M11 system-epoch) — GENUINELY FIXED.** `M11 MAS.md:44` is a real active input row
  `current_epoch_hipi_i[15:0] | in | 16 | clk_hipi | rst_hipi_n | M02 epoch bus`; `:43` stamps
  `event_epoch` from it; `link_epoch_q` demoted to syndrome-only (`:42,53`). Gate C15 enforces it;
  my MUT-C (flip basis back to `link_epoch`) → **FAIL C15**. The prior CRITICAL (100% HIPI-endpoint
  first-fault drop) is closed. *(Provenance nit remains — the depends-on/name coherence is G4/G5.)*
- **F-03 (M07 epoch input) — GENUINELY FIXED.** `M07 MAS.md:45` real `current_epoch_i` input row;
  `:55` stamps from it. All 14 producers now have a real `current_epoch*_i` source.
- **F-02 (M13 leg relocation) — GENUINELY FIXED.** M13 first-fault is clk_sys / LEG_CTRL /
  none_same_domain in **every** authority: `M13 MAS.md:47`, `first_fault_event.yaml`
  (clock_domain clk_sys, cdc none_same_domain, aggregator_leg LEG_CTRL), `error_code.yaml`, M01 §8
  (`m13_first_fault_*_o … LEG_CTRL … none`), M01 §5.1 member order, `module_tree.md`. Gate C17
  enforces it; my MUT-D (flip M13 clock to clk_hipi) → **FAIL C17**.
- **F-07 (M02 0x64/0x65 epoch) — GENUINELY FIXED.** `M02 MAS.md:48` + `first_fault_event.yaml:330`
  reclassify 0x64/0x65 event_epoch as recovery-time best-effort (clk_sys dead at fault instant);
  "ATOMICALLY" removed for those two codes; FATAL observability preserved via the clockless
  ref-domain IRQ OR (`M01 FSM.md:19`). Single interpretation, no undefined bits.
- **F-05 (intra-leg member order) — FIXED.** `M01 §5.1` + `first_fault_event.yaml arbitration.member_order`
  give every multi-member leg a total, non-duplicated order; gate C18 enforces present/complete/unique;
  mutations N10/N11/N12 catch delete/duplicate/incomplete.
- **F-09/F-10 — FIXED.** M13 leg CDC now "none (clk_sys same-domain)"; `launch_sequence` fill source
  named (`M08 m08_launch_sequence_snapshot_o`) and `reset_cause` fill source named
  (`M02 m02_reset_cause_o`), both real out rows (M01 §8 C3I-F-10 block).
- **F-12 (M02 retry counter headroom) — FIXED.** `recover_retry_count_q` widened `[1:0]→[2:0]` /
  `2'd3→3'd3` (`2^3=8>3`), `>=`/no-wrap, bindable assert (`M02 FSM.md:47,56,73`).

**Payload three-way agreement — CLEAN.** M05 §11.3.1 bit-map = `first_fault_event.yaml`
transport_envelope = RDL field widths: `[151:120]`=launch_sequence(32), `[119:112]`=fault_code(8),
`[111:104]`=requester_id(8), `[103:40]`=address(64, split ADDR_LO/HI), `[39:8]`=syndrome(32),
`[7:0]`=reset_cause(8) = **152**; envelope adds `event_epoch[167:152]` = **168**; 168→152 strip is
documented AFTER the M01 epoch check. (The post-C3H review's "32+8+8+32+32+32+8" was a reviewer
mis-decomposition of the single 64-bit address into 32+32; the disk is coherent.)

---

## 7. Regression surface re-audited (independently verified CLEAN — not inherited)

- **M01 aggregator port surface (§5/§6/§7/§8):** 16 producer→M01 sink rows (14 producers + M09/M12
  dual-side), each with a distinct ack-back port and a named CDC instance; 5×`cbb_req_ack_sync
  #(DataWidth=168, SyncStages=2)` fan-in CBBs (u_ff_cdc_gpgpu/mem/hipi/dft, u_ff_sync_clk); same-domain
  legs (LEG_SEC/LEG_CTRL) need none. Structurally coherent. *(Not gate-certified — see G3.)*
- **M02 counters + PLL ladder:** `order_wait_count_q[6:0] >= 7'd64`, `recover_retry_count_q[2:0] >=
  3'd3`, no-wrap asserts; PLL lock-wins-at-exact-deadline full-case ladder (`M02 FSM.md:137,163`). PASS.
- **M07 watchdog:** `watchdog_count_q[8:0] / >= 9'd256 / no-wrap / fires-at-256` consistent across
  DFT/FSM/verification (6-file). PASS. **(This is the correct pattern G1's M03 counter should match.)**
- **M13 120/51 CDC:** request 16+1+64+3+32+4=120, response 16+1+2+32=51; two `cbb_req_ack_sync`;
  RDATA[31:0] + WSTRB[3:0] carried; epoch16 both mailboxes. PASS.
- **M09/M12 dual-domain split:** two independent per-domain bundles (distinct valid/payload/
  event_epoch/ack), no scalar spans two domains; drain=1088 both sides (pinned counter-from-0,
  drain_empty-before-compare, `>=`); de-conflicted from M13/M16 `6'd32`. PASS.
- **M13/M16 drain counters:** `epoch_drain_count_q[5:0]`/`drain_abort_count_q[5:0]` >= 6'd32 (6-bit,
  representable, clean-drain evaluated before timeout). PASS (the C3F dead-counter fix holds).
- **CRC9:** width=9, poly=0x119, over 389 bits, tail[8:0]; RC-08 direct-recompute convention. PASS.
- **TSV=2342 / pins=2645:** `M01 MAS.md:30` TSV field-sum (1228+1114=2342); `tasks.md:12` pins=2645.
  Consistent. PASS.
- **RDL:** 8 FIRST_FAULT we-registers + FIRST_FAULT_CLEAR; elaborates 0-error. PASS.
- **M10 fairness:** tracked as OPEN G4 JasperGold obligation, not falsely proven (per R3). PASS (honestly open).
- **Freshness / self-hash / frozen RTL 0-diff / 18×6=108 / 0 open handoffs / YAML 38/38 / JSON:**
  all independently recomputed clean (§0).

---

## 8. Root-cause synthesis

C3I did exactly what its finding list named — it fixed the four first-fault/epoch defects (F-01/F-02/
F-03/F-07) at the port and authority layer, and those fixes are real and now gate-enforced by
C15/C16/C17/C18 with genuine mutation teeth. **But it treated F-04 (the gate blind spot) as "add
producer/YAML checks" when the finding specifically asked for checks that open `M01 MAS.md` and the
M05 authority.** Because that specific coverage was never added, the gate still does not read three
consumer/aggregator/CSR MAS surfaces — and two RTL-blocking defects that live exactly there ship
machine-green: **G1** (M03 8-bit `==256` dead watchdog → unbounded RECOVERY hang, a fresh instance of
the dead-counter class the design already fixed in M07/M13/M16) and **G2** (M05 §12/§13 self-declared
"authoritative" fault-code table contradicting `error_code.yaml`). **G3** is the machine cause: delete
all 16 M01 sink rows, or corrupt the §7 envelope arithmetic, or point an epoch input at a ghost
module — all pass 18/18. The machine spine is trustworthy for what it covers; the datapath it
certifies is structurally instantiable but **not yet functionally correct** (M03 liveness) or
**internally consistent** (M05 fault-code authority, epoch-source provenance).

---

## 9. Finding-inventory reconciliation (C3H → C3I → C3J)

For audit continuity, the count history:

- **C3H review body** enumerated **12** explicit findings: F-01(C) / F-02,F-03,F-04(3H) /
  F-05,F-06,F-07,F-08(4M) / F-09,F-10,F-11,F-12(4L) = **1C/3H/4M/4L**. Its **front-matter/§1 claimed
  1C/4H/5M/4L** — inconsistent with its own body: the header additionally counts the "gate-coverage
  HIGH" grouped *inside* F-04 and the F-08 MEDIUM (which F-08 itself says is "the same work item as
  F-04"). No finding was lost; the header double-counts the F-04/F-08 groupings.
- **C3I** transcribed the header as `CRITICAL=1, HIGH=4, MEDIUM=5, LOW=3` — silently changing **LOW
  4→3**. The dropped LOW is **F-12** (M02 retry-counter headroom), which C3I re-cast as an *action*
  (C3I-F-12 widening `[1:0]→[2:0]`) rather than a tracked LOW; the widening genuinely landed on disk,
  so nothing was lost in substance, but the LOW bookkeeping is inconsistent between the two artifacts.
- **C3J (this review)** does not inherit either count. It recomputes from live disk: **all 12 C3H
  findings verified closed** EXCEPT F-04 (partially — producer/YAML side closed, M01/M05 MAS side
  still open ⇒ carried as **G3**) and F-11 (reduced 3-way→2-way but numeric bound still unstated ⇒
  carried as **G6**). New this round: **G1** (CRITICAL, M03 — a pre-existing latent defect the C3H/C3I
  first-fault focus never scoped), **G2** (HIGH, M05 authority — same blind-spot family), **G4/G5**
  (epoch-source provenance + M02 §7 fan-out — the surviving tail of C3H F-06), **G7/G8** (dangling
  /tmp citation, M15 stale DECERR).

---

## 10. Verdict + stop point

- **CRITICAL=1, HIGH=2, MEDIUM=2, LOW=3.**
- **Harness gate FAIL** (`CRITICAL==0 && HIGH<=2` → 1 CRITICAL present).
- **Project strict gate FAIL** (`CRITICAL==0 && HIGH==0` → 1 CRITICAL, 2 HIGH).
- RTL readiness governed by the strict gate: **NOT READY.** `ready-for-rtl` **NOT opened**.

**Constraints honored (read-only):** no writes to idea/PRD/ARCH/MAS/RDL/scripts/mas.json/RTL/
`.claude/**`; no finding fixed; no residual written; no handoff opened or closed; `ready-for-rtl` not
declared. This review artifact is the **sole file written**. Frozen black-box RTL zero-diff
(git-verified, 0 porcelain lines on rtl/gpgpu + rtl/dram). All Python via `BB_CAD_PYTHON`; gate/
mutation evidence written only to `/tmp` mkdtemp copies and `--out /tmp/...` (no design-tree writes,
no `rm` of design artifacts; the committed `mas/semantic_contract_gate_evidence.json` is byte-identical
to the C3I stored value `a8ecd125…`).

Per the standing spec-review-iteration policy (pause before each retry — do not auto-iterate), **no
fix round is auto-started.** The correct next step is an explicitly-authorized directed fix round
(C3J-fix) closing:
1. **G1 (CRITICAL)** — widen M03 `recovery_drain_count_q` to `[8:0]` + `>= 9'd256` no-wrap (match M07);
2. **G2 (HIGH)** — reconcile/demote M05 §12/§13 vs `error_code.yaml`;
3. **G3 (HIGH)** — extend the gate to open `M01 MAS.md §7/§8` + `M05 §12/§13` + a tree-wide
   `count[N:0]==THRESHOLD` dead-counter check + depends-on-resolves check, each negative-mutation-tested;
4. **G4/G5 (MEDIUM)** — fix epoch-source depends-on (M05→M02) and complete/rename M02 §7 fan-out;

then a fresh independent recursive re-review. Flow stays at the **G3 user gate** pending that
authorization.
