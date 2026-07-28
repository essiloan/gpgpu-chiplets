---
artifact: spec_review_g3_recursive_post_c3k
design: gpgpu_chiplets
round: C3L
kind: independent-recursive-strict-spec-review
date: 2026-07-14
utc: 20260714-020552Z
authority: >
  Fresh independent recursive ruthless spec-review commissioned after the C3K
  directed-fix round (spec_fix_g3_round_c3k_pre_rtl_semantic_closure_20260713-161741Z.md).
  Per the round mandate, the C3J review and the C3K fix artifact are treated ONLY as a
  change/finding index — NONE of their CLOSED / PASS 23-of-23 / mutation 45-of-45 /
  "would PASS" / "generalizes G1 tree-wide" conclusions are inherited. Every judgement
  below was re-derived from live disk by the main agent, cross-checked against four
  mutually-exclusive read-only reviewer lanes.
finding_authority_index:
  - spec_review_g3_recursive_post_c3i_20260713-141432Z.md   # C3J review (G1-G8)
  - spec_fix_g3_round_c3k_pre_rtl_semantic_closure_20260713-161741Z.md  # C3K fix
inputs_scope: >
  live idea/PRD/arch_spec (incl. REG/system_registers.rdl, ID/error_code.yaml,
  ID/requester_id_map.yaml, SYS/counter_validation_manifest.yaml, SYS/open_item_ledger.yaml,
  SYS/requirement_traceability.yaml, SYS/ppa_budget.yaml), all 18x6 MAS module files,
  mas/interfaces/*.yaml (first_fault_event.yaml, axi4_lite_32.yaml, wide_tsv.yaml, ...),
  mas/module_tree.md, mas/mas.json, cbb/rtl/cdc/cbb_req_ack_sync.sv, scripts/semantic_contract_gate.py
  + semgate_mutation_harness.py + evidence JSON, frozen RTL (rtl/gpgpu + rtl/dram).
write_scope: >
  spec_review_g3_recursive_post_c3k_20260714-020552Z.md ONLY. No idea/PRD/ARCH/MAS/RDL/
  scripts/mas.json/RTL/.claude/** modified. No fix, no residual ledger, no handoff, no
  ready-for-rtl. Read-only review.
machine_spine:
  semantic_contract_gate: "PASS (ok=23 fail=0 error=0 / 23); evidence_sha256 e60c909e5f5b0d786c524925e2336b3ff01a4543c9b770b4bab9efe908f1383e (byte-identical over two runs)"
  mutation_suite: "45/45 caught (baseline unmutated copy PASS 23/23)"
  freshness_verify_mas_outputs: "ok=true (checked=130, drift=0, missing=0, skipped_self=1)"
  rdl_elaborate: "OK 0-error (systemrdl)"
  yaml_sweep: "44/44 parse OK"
  json_sweep: "13/13 parse OK"
  module_completeness: "18 x 6 = 108 files, 0 missing"
  counter_manifest_invariant: "13/13 listed entries PASS — BUT the manifest is NON-EXHAUSTIVE (see G-C3L-1)"
  frozen_rtl: "git zero-diff (rtl/gpgpu + rtl/dram)"
  self_hash: "Nix blank-field convention (64-zero, indent=2, ensure_ascii=True, trailing NL) independently reproduced -> 9f2585b38c5bbcf79390b683e59363a72803f8415ced94aa995bfd8587a095ed MATCH"
findings: { CRITICAL: 1, HIGH: 3, MEDIUM: 2, LOW: 2 }
harness_gate:  "FAIL (predicate CRITICAL==0 && HIGH<=2; actual CRITICAL=1, HIGH=3)"
project_strict_gate: "FAIL (predicate CRITICAL==0 && HIGH==0; actual CRITICAL=1, HIGH=3)"
verdict: STRICT-FAIL-AND-HARNESS-FAIL
ready_for_rtl: "NOT OPENED — stop at G3 user gate. A directed fix round + a fresh independent re-review are required before readiness can be reconsidered."
---

# gpgpu_chiplets — G3 C3L independent recursive strict spec-review (post-C3K)

## 0. What this review is (and is not)

This is a **fresh, independent, ruthless, read-only** recursive spec-review executed
**after** the C3K directed-fix round. Its mandate: recompute the harness gate
(`CRITICAL==0 && HIGH<=2`) and the project strict gate (`CRITICAL==0 && HIGH==0`) from
live disk, inheriting **no** conclusion from the C3J review or the C3K fix artifact —
those are a **change index only**. The C3K artifact's own words set the bar:

> "A machine PASS is necessary, not sufficient — C3H proved a 14/14 gate can be green
> over a CRITICAL, and C3J proved an 18/18 gate can be green over two blocking defects."

This review confirms that pattern **recurs a third time**: the C3K machine spine is
fully green (gate 23/23, mutations 45/45, freshness/RDL/self-hash all valid — §1), and
its G1–G8 closures are **genuine** (§3) — yet **one CRITICAL and three HIGH** blocking
defects survive, because the hardened gate still does not open the layers where they
live: the M11 counter (not in the manifest C23 iterates), the M05 non-first-fault CSR
source plane, and the epoch-**output** side of the connectivity graph.

**Posture:** read-only. No idea/PRD/ARCH/MAS/RDL/scripts/mas.json/RTL/`.claude/**`
modified; no fix; no residual; no handoff; no ready-for-rtl. The pipeline halts at the
G3 user gate. The single write is this artifact.

**Method.** Four mutually-exclusive read-only reviewer lanes (L1 reset/clock/FSM/counter;
L2 first-fault/epoch/CDC; L3 fabric/AXI/HIPI/TSV/memory; L4 CSR/RDL/DFT/PPA/governance)
were dispatched. **Every CRITICAL and HIGH below was then independently reproduced by the
main agent directly from live disk** (grep/sed evidence in §2/§4), not accepted on a
lane's say-so. Lane conclusions that could not be reproduced are not reported as findings.

## 1. Machine spine (independently re-run, all green — necessary, not sufficient)

All commands run via `BB_CAD_PYTHON=/home/s8/Babel/.venv/bin/python` from
`designs/gpgpu_chiplets/`:

```
scripts/semantic_contract_gate.py           → PASS ok=23 fail=0 error=0 / 23
                                              evidence_sha256 e60c909e… (run twice, byte-identical)
scripts/semgate_mutation_harness.py         → baseline PASS 23/23; MUTATION SUITE 45/45 caught
.claude/skills/bb-mas/scripts/verify_mas_outputs.py --mas-path mas/mas.json
                                              → ok=true checked=130 skipped_self=1 drift=0 missing=0
systemrdl elaborate (arch_spec/REG/system_registers.rdl)  → OK 0-error
YAML sweep 44/44 OK ; JSON sweep 13/13 OK ; 18×6 = 108 module files, 0 missing
counter_validation_manifest invariant: 13/13 LISTED entries representable/reachable
git status --short rtl/gpgpu rtl/dram       → (empty) 0-diff
mas.json self-hash (Nix 64-zero blank-field, indent=2, ensure_ascii=True, +\n)
                                              → 9f2585b38c5bbcf7…095ed  MATCH stored
```

**The machine spine is green and the C3K numbers reproduce exactly.** This section is
recorded to establish that the FAIL verdict below is a *semantic* verdict, not a machine
regression. The gate's own coverage is the problem, not its arithmetic (§5).

## 2. CRITICAL findings

### [OPEN] G-C3L-1 (CRITICAL) — M11 `link_down_recovery_count_q` is a dead counter: 13-bit register compared `== 8192` (=2^13, unrepresentable) → LINK_DOWN→FATAL escape can NEVER fire → HIPI link-down hangs forever

This is the **identical dead-counter class** the project already fixed as G1 in M03
(`[7:0]==256`), and earlier in M07 (`[7:0]==256`) and M13/M16 (`[4:0]==32`) — every one
widened by a bit and switched to `>=`. **M11's counter never got that fix, and it is not
in the counter manifest, so C23 structurally cannot see it.**

- **Files / lines (live disk, main-agent reproduced):**
  - `mas/M11_hipi_endpoint/MAS.md:52` — declares the register width **13** and "Saturates
    at LINK_DOWN_RECOVERY_TIMEOUT=8192 clk_hipi".
  - `mas/M11_hipi_endpoint/tasks.md:90` — `link_down_recovery_count_q[12:0]`.
  - `mas/M11_hipi_endpoint/FSM.md:39` — `LINK_DOWN | link_down_recovery_count_q ==
    LINK_DOWN_RECOVERY_TIMEOUT (8192 clk_hipi …) … | FATAL`.
  - `mas/M11_hipi_endpoint/MAS.md:121` (RVC-06 row), `verification.md:56`, `verification.md:103`
    — all state the escape as `== LINK_DOWN_RECOVERY_TIMEOUT` / `== 8192`.
- **The arithmetic:** width 13 = `[12:0]`, max representable value = **8191**. Threshold
  = **8192 = 2^13**. A 13-bit up-counter can never equal 8192 (it saturates/wraps at
  8191). `count_q == 8192` is permanently false. This is precisely the manifest's own
  `dead_counter_bug: "count[N:0]==THRESHOLD where 2^(N+1)<=THRESHOLD"` (N=12, 2^13=8192 ≤ 8192).
- **Spec basis / RTL consequence:** with the FATAL arc dead, a HIPI link that drops and
  never retrains stays in **LINK_DOWN forever** — the RVC-03/06 "bounded recovery arc" is
  unbounded, the promised `0x61 HIP_RETRAIN_LIMIT` first-fault never sources, and the
  frozen assertion `assert_m11_link_down_timeout_to_fatal` / the verification.md:56 claim
  "No path stays in LINK_DOWN beyond 8192 clk_hipi" is **unsatisfiable** (fails formal).
  A safety-critical RAS escalation on the die-to-die link is silently lost, and the link
  FSM livelocks.
- **Minimal closure:** widen to `[13:0]` (14-bit, 2^14=16384 > 8192) **and** change the
  comparator to `>= 14'd8192` at every site (FSM.md:39, MAS.md:121, verification.md:56/103,
  tasks.md), with an explicit saturate-no-wrap; then **add an M11 entry to
  `counter_validation_manifest.yaml`** and add `M11` to the C23 `live_targets` cross-verify
  map. (Fixing only the counter without the manifest/gate leaves G-C3L-1's blind spot open.)
- **Independent reproduction:** `grep -rn 'link_down_recovery_count\|8192' mas/M11_hipi_endpoint/`
  shows the 13-bit width and the `==8192` compare at the sites above;
  `grep 'M11\|link_down\|8192' arch_spec/SYS/counter_validation_manifest.yaml` returns
  **zero hits** (absent from the manifest). Corroborated by reviewer lanes L1 and L3
  independently.

## 3. C3K G1–G8 closures — independently re-verified as GENUINE

Before the new findings, the C3K closures were re-checked from live disk. They hold — the
FAIL below is NOT a regression of any G1–G8 item:

- **G1 (M03 RECOVERY watchdog) — genuinely closed.** `recovery_drain_count_q[8:0]` (9-bit)
  and `>= 9'd256` are the live clauses at FSM.md/MAS.md/datapath.md/tasks.md/verification.md;
  the residual `==256`/`[7:0]`/`8-bit` strings are fix-rationale prose describing the old
  bug, not live contract. Priority (POR > security > clean-drain-before-timeout > timeout>=256
  > increment) is explicit. Manifest entry M03 = `[8:0]/>=256/512>256`. (L1 confirmed.)
- **G2 (M05 §12/§13 second-authority) — genuinely closed.** `error_code.yaml` is sole
  fault-code authority (`fault_code_partition.live` 33 codes) and `requester_id_map.yaml`
  sole reqid authority; M05 §12 is tagged an INFORMATIVE DERIVED VIEW, does NOT self-declare
  "authoritative", 0x34 is withdrawn-only. C21 (`scripts/semantic_contract_gate.py`
  `check_m05_derived_view`) genuinely OPENS M05 §12.1/§12.2/§13, parses the rows, and does a
  real bidirectional set-equality with anti-vacuity hard-fail on 0 rows. Non-vacuous. (L4 confirmed.)
- **G3/G4/G5 (M01 sink rows / epoch driver graph / M02 §7 fan-out) — closed for what they
  cover.** C19 opens M01 §8 (16 producer sink rows, distinct acks); C20 reconciles the 168-bit
  envelope field-by-field across four authorities; C22 sweeps every `current_epoch*_i` INPUT
  forward+reverse to M02 as sole owner. The 168-bit envelope (16+32+8+8+64+32+8) and 152-bit
  payload (32+8+8+64+32+8) arithmetic are exact; M11 stamps event_epoch from SYSTEM
  `current_epoch_hipi_i`, not `link_epoch_q`. (L2 confirmed.) **The residual gap is the epoch
  OUTPUT side, which C22 does not check — see G-C3L-3.**
- **G6/G7/G8 (HIPI serialization bound / frozen-matrix citations / M15 DECERR) — closed.**
  `grep -rn 'frozen matrix' mas/` = 0 hits. The 28-cycle HIPI serialization bound arithmetic
  (2·12+4) is sound against the real `cbb_req_ack_sync.sv` four-phase handshake. M14/M15 agree
  on RC-13 SLVERR+poison. (L1/L3 confirmed.)

The C3K machine hardening (C19–C23, 45 mutations) is real work and closed the specific C3J
escapes it targeted. The findings below are defects **outside** the G1–G8 authority C3K was
mandated to close — two of which (G-C3L-1's counter class, G-C3L-3's epoch-output dangle)
C3K's own §6 explicitly flagged as unadjudicated hand-offs to this review.

## 4. HIGH findings

### [OPEN] G-C3L-2 (HIGH) — M05 non-first-fault status/RAS CSR plane is unsourced: the §3 IRQ equation ORs three registers that no M05 port can drive, and ~24 `hw=w` status/RAS registers have no ingress → provably-dead telemetry + three dead IRQ OR-terms

- **Files / lines (main-agent reproduced):**
  - `mas/M05_system_csr/MAS.md:96-98` — `irq_pending = … OR (ECC_STATUS[31:0]!=0) OR
    (ALERT_CAUSE[31:0]!=0) OR (POISON_GENERATED_CNT[31:0]!=0)`.
  - `mas/M05_system_csr/MAS.md:112-114` — §11 assigns their sources: `ECC_STATUS` ← "ECC
    scrubber / DRAM path"; `ALERT_CAUSE` ← "RAS alert aggregator"; `POISON_GENERATED_CNT` ←
    "poison-injection path".
  - `mas/M05_system_csr/MAS.md:24-55` — the COMPLETE M05 input port surface: `m02_status_i[31:0]`,
    `m03_activity_state_i[2:0]`, `m03_telemetry_i[63:0]`, `m04_lifecycle_i[1:0]`,
    `m04_clear_authorized_i`, the M01 first-fault mailbox, `m08_ras_alert_pending_i` (**1 bit**),
    and the M08 completion/launch payload. There is **no M14/DRAM input, no ECC-status input,
    no 32-bit alert-cause input, no poison-count input.**
  - `arch_spec/REG/system_registers.rdl:178,186,195` — `ECC_STATUS_t`, `ALERT_CAUSE_t`,
    `RAS_CNT_t` are `hw=w` with **NO `we`** (contrast the FIRST_FAULT/COMPLETION registers
    at :153-168 which carry `we` — a real strobe-latched next-value path).
- **Spec basis / RTL consequence:** an `hw=w` register with no next-value driver elaborates
  tied to 0. So `ECC_STATUS`, `ALERT_CAUSE`, `POISON_GENERATED_CNT` (and the ~24-register
  status_window + ras_perf_window at rdl:328-362) are permanently 0 in RTL — **three of the
  five IRQ OR-terms are dead**, and the documented SYS-009 status CSRs / SYS-044 telemetry are
  non-functional. This is the *same* "RTL tied them to 0 (dead RAS telemetry)" failure class
  that M05:329 says was fixed for FIRST_FAULT — never extended to these registers. The 1-bit
  `m08_ras_alert_pending_i` (MAS.md:40) is not referenced in the §3 equation at all (dangling
  input). No open-item in `open_item_ledger.yaml` defers CSR sourcing (the only M05 mention is
  PPA bookkeeping at :328).
- **Severity = HIGH, not CRITICAL (explicit judgement):** the PRIMARY safety path survives —
  an uncorrectable ECC / RAS event still latches a first-fault via the M01 aggregator →
  152-bit payload mailbox → `FIRST_FAULT_VALID`, which is a *separate, wired* IRQ OR-term. So
  the fault is still recorded and still raises `irq_o`; the dead terms are a redundant/secondary
  telemetry and status-visibility plane. It is nonetheless a real, unambiguous spec defect
  (provably-dead logic + register sources naming ports that do not exist), forcing an RTL guess.
- **Minimal closure:** add the missing M05 ingress (an ECC/DRAM status bundle from M14, a
  32-bit alert-cause aggregation, poison/RAS counter increment strobes) with the same `we`
  next-value plumbing FIRST_FAULT received, OR re-scope §3 to the real `m08_ras_alert_pending_i`
  term and mark the unsourced registers as explicitly deferred open-items. Make the §3 equation
  and the port surface consistent.
- **Independent reproduction:** `sed -n '96,98p;112,114p'` + the port-table grep above; RDL
  `grep -nE 'ECC_STATUS|ALERT_CAUSE|RAS_CNT' arch_spec/REG/system_registers.rdl` shows `hw=w`
  no-`we`. Raised by L4; reproduced by the main agent.

### [OPEN] G-C3L-3 (HIGH) — M09/M12 epoch OUTPUT ports declared "to M05" have no matching M05 input and no backing RDL register → unconnected outputs + unverifiable telemetry (this is C3K's own §6 observation, still unadjudicated)

- **Files / lines (main-agent reproduced):**
  - `mas/M09_gpgpu_mem_cdc_bridge/MAS.md:52-55` — `current_epoch_gpgpu_o`, `current_epoch_mem_o`
    ("to M05 (cross-domain forward)"), `reset_epoch_o[1:0]` ("to M05"),
    `epoch_drain_count_o[15:0]` ("to M05 (CSR snapshot)").
  - `mas/M12_hipi_mem_cdc_bridge/MAS.md:58-61` — the hipi-side equivalents, all "to M05".
  - `mas/M05_system_csr/MAS.md:24-55` — zero epoch/drain/reset_epoch input ports; §11 window
    lists no DRAIN_COUNT/RESET_EPOCH register; RDL `grep` for `DRAIN_COUNT|epoch_drain|RESET_EPOCH`
    register = 0 hits.
- **Spec basis / RTL consequence:** these are spec'd top-level `out` ports whose sole named
  destination (M05) has no matching input and no backing CSR. At M01 integration they are
  unconnected outputs (Innovus/lint dangling-net), and the DFT/verification observability
  promise (`M09/M12 DFT.md:14` "observable via M05 CSR snapshot"; verification "verify
  epoch_drain_count_o reaches 1088") is **unverifiable** — there is no readable CSR. The
  `current_epoch_*_o` pair is additionally self-contradictory: `M09 datapath.md:39` /
  `M12 datapath.md:42` and `M02 §7` describe them as **module-internal** Gray-sync cross-domain
  forwards, not signals M05 receives — so either they must not be top-level ports, or the
  destination is wrong.
- **Note on severity:** the FATAL *observability* is NOT lost — `epoch_handoff_fatal_o` reaches
  the safety record via the first-fault leg (M05:128 confirms M05 aggregates the fatal, not the
  raw drain-count). So the safety record is intact; the defect is the dangling telemetry/status
  ports + broken observability contract → HIGH, not CRITICAL. **C3K explicitly recorded this in
  its §6 "New observation (recorded, NOT fixed)" and handed it to this review; C22 checks epoch
  INPUTS only, so the gate never saw it.** (M14 MAS.md:25-27 and M03 MAS.md:32-38 carry the same
  class of "to M05" status outputs with no M05 sink — same root cause, folded into G-C3L-2/3.)
- **Minimal closure:** either add the M05 CSR fields (`M09/M12_DRAIN_COUNT`, `RESET_EPOCH`
  status) + matching M05 input ports + RDL fields, OR (if telemetry is dropped) delete these
  output ports from the M09/M12 port tables + mas.json + DFT/verification claims and tombstone
  them (as was done for M13's legacy `reset_epoch_o` in L-B). Demote the `current_epoch_*_o`
  pair to module-internal signals if they are truly internal forwards.
- **Independent reproduction:** grep of M09/M12 MAS output rows + M05 port-table + RDL register
  grep, all above. Raised by L2; reproduced by the main agent.

### [OPEN] G-C3L-4 (HIGH) — the C23 "tree-wide dead-counter gate" is non-exhaustive: it iterates only the 13 curated manifest entries with a hard-coded M03/M07 live cross-verify, and performs NO reverse-coverage sweep — so any FATAL/timeout counter absent from the manifest (G-C3L-1's M11) is invisible

- **Files / lines (main-agent reproduced):** `scripts/semantic_contract_gate.py:2073-2161`
  (`check_counter_manifest`). The loop iterates `man["counters"]` (the 13 entries) and applies
  the representability/comparator invariant to each; the "teeth" (`live_targets`, lines
  2123-2126) open real module text for **only** `M03` and `M07`. There is no code path that
  enumerates `*_count_q`/`*_accum_q` registers across the MAS/FSM tree and fails if a
  FATAL/timeout-bound counter is missing from the manifest.
- **Spec basis / RTL consequence:** the manifest header (`counter_validation_manifest.yaml:4-12`)
  claims it lists "every safety-critical timeout/retry counter … grepped from the live MAS",
  and the C3K artifact claims C23 "generalizes G1 into a tree-wide dead-counter gate covering
  M02/M03/M06/M07/M09/M10/M12/M13/M16". **Both claims are materially false:** the manifest omits
  M11 `link_down_recovery_count_q` (a genuine dead counter → G-C3L-1), M08 `WATCHDOG_CYCLES`
  20-bit watchdog, M14 `WR_RSP_TIMEOUT_CYCLES`/`THERMAL_FATAL_*` counters, and M18
  `frame_bit_count_q`. The gate gives false confidence: it perfectly validates 13 counters while
  a dead one hangs the HIPI link outside its view — the exact "a gate check that can only pass
  over the layer where the bug lives" failure mode this review series keeps rediscovering.
- **Minimal closure:** add a reverse-coverage sub-check that greps all `mas/M*/{FSM,datapath,
  tasks,MAS}.md` for counter registers bound to a FATAL/timeout/first-fault arc and HARD-FAILs
  if any is not present in `counter_validation_manifest.yaml`; and extend the live cross-verify
  `live_targets` beyond M03/M07 to every listed entry (so a manifest that mis-states a width vs
  the live module text is caught). This is a gate/manifest fix and is explicitly **out of scope
  for this read-only round** — recorded as the minimal next-fix condition, not performed here.
- **Independent reproduction:** read of `check_counter_manifest` body; the M11-absent grep from
  G-C3L-1. Raised by L1 and L3; reproduced by the main agent.

## 5. MEDIUM findings

### [OPEN] G-C3L-5 (MEDIUM) — M17 `abort_drain_count_q` direction/compare contradiction
- `mas/M17_dft_scan_mbist_controller/datapath.md:30` declares `abort_drain_count_q[2:0]` as
  **reload=ABORT_DRAIN_CYCLES(4); decrement-on-stay in ABORT_EXIT** (a DOWN-counter), but
  `mas/M17.../FSM.md:33` exits `ABORT_EXIT` on `abort_drain_count_q == ABORT_DRAIN_CYCLES (4)`.
  A counter loaded to 4 and decrementing equals 4 only on the load cycle → immediate exit; the
  intended 4-cycle drain is only reached by an up-counter. `verification.md:20/35`
  ("ABORT_DRAIN_CYCLES+1", "counter at 1 and at 0") deepens the ambiguity.
- **Consequence:** the RTL author cannot tell whether ABORT_EXIT waits 4 cycles or exits
  immediately. Low silicon risk (scan-abort clean-exit, bounded by construction, no FATAL), but
  a real spec self-contradiction forcing a guess. **Minimal closure:** pick one direction — if
  down-counter, FSM exit must be `== 0`; if `==4` is intended, datapath must say up-count-from-0.

### [OPEN] G-C3L-6 (MEDIUM) — M09/M12 stale `1057` bounded-liveness annotation (missed in the 1056→1088 sweep)
- `mas/M09_gpgpu_mem_cdc_bridge/verification.md:56` proves "EPOCH_DRAIN … within
  M09_DRAIN_TIMEOUT_CYCLES+1 (**1057**)" while the frozen constant is now **1088** (so +1 = 1089).
  The C3D 1056→1088 margin re-freeze updated the constant and the fatal-compare asserts
  everywhere else, but this liveness-proof `+1` annotation (and the M12 equivalent) still reads
  1057. **Consequence:** a formal bounded-liveness proof written to 1057 is under-constrained vs
  the real 1088-cycle bound (proves a tighter bound than the design guarantees — vacuously
  passable / misleading). **Minimal closure:** update the `+1` liveness annotations to 1089 (or
  reference the constant symbolically). No port/logic change.

## 6. LOW findings

### [OPEN] G-C3L-7 (LOW) — M18 `frame_bit_count_q[5:0] == FRAME_MAX_BITS(32)` uses the `==` form the design elsewhere hardened to `>=`
- `mas/M18.../datapath.md:27` + `FSM.md:46`: 6-bit counter, threshold 32. 32 IS representable
  (max 63) and reachable, so this is **NOT** a dead counter. But it uses `==` where M07/M10/M13/
  M16 were hardened to `>=`, with no stated no-wrap guarantee; a beat that skips the exact value
  32 bypasses the FRAMING_ERROR_FATAL guard. **Minimal closure:** change to `>= FRAME_MAX_BITS`
  with a no-wrap assertion, or document why monotonic +1 makes `==` provably safe here.

### [OPEN] G-C3L-8 (LOW) — M01 aggregator instantiation is `(...)` placeholder-only in tasks.md
- `mas/M01_gpgpu_chiplet_top/tasks.md` instantiates every sub-module as `u_mNN_name (...)` with
  no per-net wiring and zero "epoch" mentions. Expected at spec stage, but it means neither the
  gate (C19 reads §8 rows, not the netlist) nor a reader can verify per-net first-fault leg
  connectivity from M01 tasks.md — instantiability rests on module_tree.md + first_fault_event.yaml.
  **Minimal closure:** none required at spec stage; flagged so the RTL integrator wires the 16
  producer bundles + 5 CDC CBBs explicitly and does not inherit the placeholder as "done".

## 7. Finding-inventory reconciliation (C3J → C3K → C3L)

The C3J review (finding authority for C3K) recorded **G1..G8 = 1C/2H/2M/3L**. C3K claims all
eight closed. This review independently confirms **G1..G8 are genuinely closed** (§3) — none
regressed. The C3L findings are **NEW**: defects present on disk that the G1–G8 authority never
scoped.

| C3L id | class | in C3K G1-G8? | notes |
|--------|-------|---------------|-------|
| G-C3L-1 | CRITICAL | NO | dead-counter class (same as G1) but in M11, outside the manifest C23 iterates |
| G-C3L-2 | HIGH | NO | M05 non-first-fault status/RAS plane unsourced (dead-telemetry class, not the first-fault path G2 fixed) |
| G-C3L-3 | HIGH | partially — C3K §6 | M09/M12 epoch OUTPUT "to M05" dangle; C3K explicitly recorded but did NOT fix it |
| G-C3L-4 | HIGH | NO | C23 manifest non-exhaustive + M03/M07-only teeth — the gate blind spot that hides G-C3L-1 |
| G-C3L-5 | MEDIUM | NO | M17 down-counter vs `==` exit contradiction |
| G-C3L-6 | MEDIUM | NO | M09/M12 stale 1057 liveness annotation |
| G-C3L-7 | LOW | NO | M18 `==32` vs design-wide `>=` |
| G-C3L-8 | LOW | NO | M01 `(...)` placeholder wiring |

Two of the four blocking findings (G-C3L-1 counter class, G-C3L-3 epoch-output dangle) were
foreseeable from C3K's own §6 hand-off — C3K noted the M09/M12 "to M05" outputs and that C22
"does not yet check epoch-OUTPUT destinations … a candidate hardening for the next round." This
review adjudicates them: G-C3L-3 is a real HIGH, and the counter-manifest non-exhaustiveness C3K
did not flag is G-C3L-4, which in turn hides the G-C3L-1 CRITICAL.

## 8. Gate blind spots (why 23/23 + 45/45 is green over 1C/3H)

1. **C23 iterates a curated 13-entry manifest with no reverse-coverage sweep** and live teeth on
   M03/M07 only → M11's dead counter is invisible (G-C3L-1 / G-C3L-4).
2. **C22 checks epoch INPUTS (`current_epoch*_i`) only, never epoch OUTPUTS** (`*_epoch*_o`,
   `epoch_drain_count_o`, `reset_epoch_o`) → M09/M12 dangling "to M05" outputs pass (G-C3L-3).
3. **No check reconciles non-first-fault `hw=w` RDL registers against M05 ingress.** The gate
   deeply validates the FIRST_FAULT datapath (C9–C20) but has no equivalent producer-port
   cross-read for the status_window / ras_perf_window registers or the §3 IRQ OR-terms → the M05
   dead-telemetry plane passes (G-C3L-2). Producer-declared "to M05" status outputs (M03/M14)
   likewise go unmatched against M05's actual input surface.

These are review observations. **This round does not modify the gate** (read-only mandate);
G-C3L-4 states the minimal gate-hardening condition for a future fix round.

## 9. Evidence — commands run (this review, live disk, read-only)

```
BB_CAD_PYTHON=/home/s8/Babel/.venv/bin/python
scripts/semantic_contract_gate.py                       -> PASS 23/23  evidence e60c909e... (x2 identical)
scripts/semgate_mutation_harness.py                     -> baseline 23/23; 45/45 caught
.claude/skills/bb-mas/scripts/verify_mas_outputs.py --mas-path mas/mas.json -> ok=true 130/0/0 skip_self=1
systemrdl elaborate arch_spec/REG/system_registers.rdl  -> OK 0-error
YAML 44/44 ; JSON 13/13 ; 18x6=108 files 0 missing
mas.json self-hash (Nix 64-zero,indent2,ascii,+NL)      -> 9f2585b3...095ed MATCH
git status --short rtl/gpgpu rtl/dram                    -> (empty) 0-diff
grep link_down_recovery_count/8192 M11                   -> 13-bit [12:0], ==8192 (G-C3L-1)
grep M11/8192 counter_validation_manifest.yaml           -> 0 hits (absent -> G-C3L-1/G-C3L-4)
sed 96,98p;112,114p M05 MAS + full port-table grep       -> 3 unsourced IRQ terms, no ECC/poison/alert-32 input (G-C3L-2)
grep epoch _o rows M09/M12 + M05 epoch-input grep + RDL  -> 0 M05 sink, 0 DRAIN_COUNT/RESET_EPOCH reg (G-C3L-3)
read check_counter_manifest / check_epoch_driver_graph   -> no reverse-sweep / inputs-only (blind spots)
```

## 10. Verdict

- **Findings:** CRITICAL=1 (G-C3L-1), HIGH=3 (G-C3L-2, G-C3L-3, G-C3L-4), MEDIUM=2 (G-C3L-5,
  G-C3L-6), LOW=2 (G-C3L-7, G-C3L-8).
- **Harness gate** `CRITICAL==0 && HIGH<=2`: **FAIL** (CRITICAL=1, HIGH=3).
- **Project strict gate** `CRITICAL==0 && HIGH==0`: **FAIL** (CRITICAL=1, HIGH=3).
- **Overall: STRICT-FAIL-AND-HARNESS-FAIL.**
- **Machine PASS != semantic readiness:** the C3K spine (gate 23/23, mutations 45/45,
  freshness/RDL/self-hash/frozen-RTL all green) reproduces exactly, and G1–G8 are genuinely
  closed — but a CRITICAL dead counter and three HIGH integration/telemetry defects survive in
  the layers the hardened gate still does not open.

**Confirmed independently closed:** G1–G8 (§3). **Not closed / newly found:** G-C3L-1..8
(§2,4,5,6). **Gate blind spots:** counter-manifest non-exhaustiveness, epoch-output side,
non-first-fault CSR sourcing (§8).

**Suggested minimal next-fix scope (for a USER-AUTHORIZED fix round — NOT performed here):**
(1) widen M11 `link_down_recovery_count_q` to `[13:0]` / `>= 14'd8192` + add it to the manifest +
C23 `live_targets`; (2) source or explicitly defer the M05 status/RAS registers and reconcile the
§3 IRQ equation with the port surface; (3) resolve the M09/M12 (and M03/M14) "to M05" epoch/status
outputs (add M05 sink + RDL fields, or tombstone the ports); (4) add the C23 reverse-coverage
sweep + C22 epoch-output closure so these classes cannot recur silently; (5) M17/M18/M09-M12
annotation clean-ups.

## 11. Posture — STOP at G3 user gate

- **No** `ready-for-rtl` handoff opened; **no** handoff closed (0 open handoffs on disk).
- **No** RTL authored or modified (frozen GPU/DRAM boundary intact, `rtl/gpgpu` + `rtl/dram` 0-diff).
- **No** idea/PRD/ARCH/MAS/RDL/`scripts`/`mas.json`/`.claude/**` change; **no** fix, **no**
  residual ledger, **no** gate edit. The single write is this review artifact.
- Even though the strict gate FAILED here, the mandate is explicit that even a PASS would only be
  reported as "handoff may be opened under separate explicit user authorization" — never
  auto-opened.

**Next step is the user's:** authorize a directed fix round for G-C3L-1..8 (which must then be
followed by another fresh independent review — a green machine spine will not substitute), or
direct otherwise. The pipeline halts here at the G3 user gate.
