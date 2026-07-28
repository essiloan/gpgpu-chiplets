---
title: "GPGPU Chiplets — G3 Recursive Independent Spec-Review (post-C3E, ruthless/read-only)"
type: spec-review
scope: G3_post_c3e_recursive_independent
design: gpgpu_chiplets
role: ruthless
created: 2026-07-12T15:12:17Z
reviewed_state: "on-disk == post-C3E; no C3F exists"
mas_json_self_hash: "288b8ab9763a34662d7a90aab2c5f1851d3e04e3dee2c555f353772d3dcb1158  (independently recomputed — MATCH)"
prior_fix_rounds_examined: [C1, C2, C3A, C3B, C3C, C3D, C3E]
inherited_conclusions: NONE (every CLOSED/GREEN/PASS/two-impl-agree/1088-safe claim re-derived from scratch)
readonly: true
files_written: [this artifact only]
rtl_modified: false
claude_harness_modified: false
idea_modified: false
mas_json_modified: false
residual_ledger_written: false
handoff_touched: false
ready_for_rtl: NOT-OPENED
method: "4 disjoint read-only reviewer sub-agents (control/AXI-CDC · clock/reset/FSM · HIPI/CRC/mem/TSV · RDL/schema/gate/governance) + main-agent independent reproduction & cross-adjudication of EVERY HIGH+ (no concatenation)"
severity_summary: {critical: 0, high: 4, medium: 3, low: 3}
harness_gate: FAIL       # critical==0 && high<=2  -> (0,4) FAIL
strict_zero_high_gate: FAIL   # critical==0 && high==0 -> 4 HIGH => FAIL
verdict: NOT-READY-FOR-RTL
---

# G3 Recursive Independent Spec-Review — post-C3E

> Fresh, independent, recursive re-audit. NO inheritance of any prior CLOSED/GREEN/PASS/
> "two implementations agree"/"1088 safe"/"gate has teeth" conclusion. The C1–C3E fix
> artifacts were used ONLY as a change index; every conclusion below is re-derived from
> current on-disk facts. Read-only: the sole write is this artifact. Regardless of result
> `ready-for-rtl` is NOT opened — stop at the G3 user gate.

## 0. Scope, method, and what was actually run

On-disk state reviewed is **post-C3E** (`mas.json` Nix self-hash `288b8ab9763a34662d7a90aab…`,
C3E artifact `spec_fix_g3_round_c3e_axil_bidirectional_cdc_20260712-145611Z.md` present; M13 is
the two-mailbox 120/51 bidirectional bridge; drain constant on disk = 1088; a new design-owned
`scripts/semantic_contract_gate.py` exists). There is **no C3F**; this review IS the requested
post-C3E strict pass.

**Method (per directive item 6):** four disjoint READ-ONLY reviewer sub-agents ran in parallel
over separate file ownership — (A) control-plane/AXI-CDC, (B) clock/reset/FSM/formal,
(C) HIPI/CRC/memory/TSV, (D) RDL/schema/scripts/governance. The main agent then **independently
reproduced every HIGH+ finding** by reading the cited `file:line` and re-running the machine
check itself — sub-agent conclusions were NOT concatenated; each is re-derived below with the
main agent's own evidence.

**Independent machine checks executed by the main agent (not reusing any C3E script):**
- YAML parse sweep (`yaml.safe_load`) over all 42 design YAML → **0 fail**.
- JSON parse sweep over all 12 design JSON → **0 fail**.
- SystemRDL elaboration (`systemrdl-compiler 1.32.2`) of `system_registers.rdl` → **OK, 88 fields**.
- `mas.json` Nix blank-field self-hash recomputed from scratch → **MATCH** `288b8ab9…`.
- Freshness of all `outputs[]` (sha256 vs on-disk) → **checked=128 drift=0 missing=0**.
- `scripts/semantic_contract_gate.py` rerun → **PASS (exit 0), 7/7**.
- Frozen RTL: `git status --porcelain rtl/gpgpu rtl/dram` → **0 lines** (zero diff).
- Independent M13 120/51 pack/unpack + single-OS + stale-epoch-drop model (`/tmp/rev_c3e_m13_adj.py`).
- Independent CRC9 dual-impl (LFSR + GF(2) long division), 5-bit-counter-vs-32 arithmetic model,
  RDL `we`/`hw` per-field export, gate negative-mutation + blind-spot repro (sandbox in `/tmp`).

Read/verified surface: **all 128 freshness-tracked outputs** machine-checked; **~55 files**
targeted-read across the finding surface (M02/M03/M05/M06/M07/M08/M09/M11/M12/M13/M16 MAS+FSM+
datapath+tasks+verification, `system_registers.rdl`, `semantic_contract_gate.py`, interfaces/
*.yaml, address_map, profile_matrix, crc9 generator, open_item_ledger, mas.json). I did **not**
line-read all ~195 spec files; findings below cite exact `file:line`.

## 1. Verdict

- **CRITICAL: 0 · HIGH: 4 · MEDIUM: 3 · LOW: 3.**
- **Harness gate (critical==0 && high≤2): FAIL** (0 critical, 4 high).
- **Strict zero-HIGH gate (critical==0 && high==0): FAIL** (4 high).
- **`ready-for-rtl` NOT opened.** Four HIGH findings block RTL:
  - **H-01** M05 FIRST_FAULT payload (6 `we` fields) has no connectable source port (CRITICAL-candidate).
  - **H-02** M13 epoch-handoff drain-timeout counter is unreachable (5-bit `[4:0]` vs `==32`) → permanent hang.
  - **H-03** M16 JTAG gateway has the identical unreachable drain-abort counter.
  - **H-04** withdrawn CRC9 golden vectors presented as ACTIVE across 5 machine/test-authoritative locations.
- Independently **confirmed-closed** since the post-C3C/C3D reviews: CRC9 math (dual-impl reproduces
  active V1..V5), drain=1088 with counter/compare semantics pinned (the prior 1-cycle knife-edge is
  gone), Y-01 YAML parse (both HIPI YAMLs now parse), M13 120/51 bidirectional field conservation
  (WSTRB fwd + RDATA rev), machine layer (self-hash/freshness/frozen-RTL/gate all green), gate catches
  all 7 prescribed negative mutations, TSV/pin arithmetic, OI-ledger/REQ traceability.

The machine layer is GREEN and the C3E bidirectional-bridge *contract* is sound — but four
semantic defects that the machine gates structurally cannot see (an un-sourceable CSR payload, two
dead FSM timeout escapes, and a machine-artifact active-vs-withdrawn contradiction) block a strict
pass.

## 2. HIGH findings

### H-01 — M05 FIRST_FAULT payload: 6 `we=True` RDL fields have NO connectable source port (CRITICAL-candidate)
- **Severity: HIGH** (CRITICAL-candidate — blocks correct RTL emission of a core RAS feature and
  silently zeroes fault telemetry; graded HIGH only for parity with H-02/H-03's "spec-only,
  pre-RTL, blocks-future-emission" basis. This is arguably the most severe finding in the review;
  either grade fails both gates.)
- **Conflicting implementations (both quoted):**
  - `arch_spec/REG/system_registers.rdl:160-164` defines `FIRST_FAULT_SEQ/CODE/REQID/ADDR(_LO/_HI)/
    SYNDROME` each as `field { sw=r; hw=w; we; reset=0x0; }`. Independent `systemrdl-compiler`
    export confirms all 6 (+ VALID) carry `we=True, hw=AccessType.w` → the generated CSR emits a
    per-field write-enable **and a next-value data input** (SEQ32+CODE8+REQID8+ADDR_LO32+ADDR_HI32+
    SYNDROME32 = **137 bits** of next-value input).
  - **But M05's entire input-port surface carries only 1-bit fault signals:**
    `M05_system_csr/MAS.md:37` `m08_first_fault_valid_i` (**in, 1**), `:39` `m05_first_fault_local_i`
    (**in, 1**), `:40` `m05_first_fault_log_o[63:0]` (**out** — cannot source anything, and 64<137).
    Every upstream producer exports only a valid bit: `M14/MAS.md:27` `first_fault_o` (**out, 1**),
    `M08/MAS.md:49` `first_fault_valid_o` (**out, 1**), `:52` `epoch_fault_o` (**out, 1**),
    `M02/MAS.md:130-136` `fault_cause_o`/`order_blocked_fatal_o` (cause bits, not the CSR payload).
    Grep for any `first_fault_(seq|code|reqid|addr|syndrome)_i` / `fault_record_i` / `fault_payload`
    across `mas/M05*/**` and `mas.json` → **0 hits**.
- **Impact:** the generated CSR next-value inputs for 6 fields are unconnectable in the frozen M05
  contract. An RTL generator either ties them to 0 (the first-fault record permanently reads
  all-zero except VALID — a dead RAS observability window, REQ-M05-F03 / SYS-014) or must invent
  ports outside the frozen MAS. This is exactly the "elaboration success ≠ semantic generatability"
  failure the C3C M-01 closure was supposed to guarantee against — and the semantic gate's C7
  (which only elaborates + counts fields) structurally cannot see it. `M05/MAS.md:14` claims M05
  "aggregates first-fault records from M02/M04/M14" and `:109` names a "first-fault aggregator
  (M02/M04/M14/M08)" source, but the ~137-bit payload **port does not exist** — the prose asserts a
  datapath the contract cannot carry.
- **Minimal fix (reviewer does NOT apply):** add the fault-record payload to M05's contract —
  either one aggregated `*_first_fault_record_i[136:0]` bundle (seq/code/reqid/addr_lo/addr_hi/
  syndrome) with hold-until-latch, or per-source payload ports from the M02/M04/M08/M14 aggregation
  path — and document the bit-mapping to the six FIRST_FAULT_* fields in `M05/MAS.md §1` +
  `tasks.md §5`. (Alternatively, if the fault payload is genuinely captured elsewhere and M05 only
  holds VALID, demote those 5 fields to `hw=r`/host-written and record the real capture path — but
  then the RDL `we` closure claim must be withdrawn.)

### H-02 — M13 epoch-handoff drain-timeout is unreachable (5-bit counter vs threshold 32) → permanent control-plane hang
- **Severity: HIGH** (CRITICAL-candidate — dead FATAL escape + permanent hang on a corner path;
  falsifies a named assertion. Graded HIGH: spec-only, pre-RTL, corner-path timeout escape rather
  than normal-path data loss.)
- **Conflicting implementations (both quoted):**
  - Counter width — `M13.../datapath.md:24`: "epoch handoff registers (local_epoch_q[15:0],
    **epoch_drain_count_q[4:0]**)"; reinforced `FSM.md:68` "a drain counter `epoch_drain_count_q[4:0]`".
  - FATAL threshold + compare — `M13.../FSM.md:87`: "| EPOCH_DRAIN | **epoch_drain_count_q ==
    EpochHandoffDrainTimeoutCycles (32)** | EPOCH_FATAL |"; param `EpochHandoffDrainTimeoutCycles=32`
    at `MAS.md:113` / `tasks.md:12`; assertion `assert_m13_epoch_handoff_drain_timeout_fatal_8`
    (`FSM.md:108`) is written around `epoch_drain_count_q==32`.
- **Independent arithmetic (main agent):** a `[4:0]` register holds 0..31; the value 32 needs 6
  bits. With an exact `== 32` compare the comparator constant-folds to always-false (a from-0
  wrapping counter reaches 31 then wraps to 0, never 32). Verified by model: `width=5 max=31
  threshold=32: representable=False reached-by-wrapping-counter=False`.
- **Impact:** an RTL generator emits `logic [4:0] epoch_drain_count_q;` and
  `if (epoch_drain_count_q == 6'd32) -> EPOCH_FATAL`; synthesis prunes the FATAL branch as dead
  logic. On any epoch-mismatch or reset-mid-flight that does not drain cleanly, M13 sits in
  EPOCH_DRAIN forever with `ready_src_o=0`; the M11 control master (and any JTAG owner via M16)
  blocks indefinitely; `epoch_handoff_fatal_o` never pulses → no first-fault → no M03
  LOCKED_FAIL_STOP escalation. `assert_m13_epoch_handoff_drain_timeout_fatal_8` is falsified in
  formal. **Contrast the correct sibling** `M12.../FSM.md:29` `epoch_drain_count_q[15:0]` + `:90`
  `>= M12_DRAIN_TIMEOUT_CYCLES (1088)` — M13/M16 never received the C3D counter/compare pinning.
- **Minimal fix:** widen to `epoch_drain_count_q[5:0]` (or wider) AND change the compare to `>=`
  (`epoch_drain_count_q >= 6'd32`), matching the M09/M12 pattern; re-state the datapath width and
  the FSM/verification threshold together so `width >= ceil(log2(threshold+1))`.

### H-03 — M16 JTAG debug gateway has the identical unreachable drain-abort counter
- **Severity: HIGH** (same defect class as H-02; smaller blast radius — lifecycle-gated debug — but
  the timeout→FATAL safety escape is equally dead).
- **Conflicting implementations (both quoted):**
  - Counter width — `M16.../datapath.md:22`: "entry.epoch_q[15:0] + **drain_abort_count_q[4:0]** for
    C-06 reset_epoch_handoff."
  - Threshold + compare — `M16.../FSM.md:55`: "| DRAIN_ABORT | **drain_abort_count_q <
    JtagEpochHandoffDrainTimeoutCycles** AND … | DRAIN_ABORT (continue) |" and `:56`: "| DRAIN_ABORT
    | **drain_abort_count_q == JtagEpochHandoffDrainTimeoutCycles** | FATAL |"; param `=32` at
    `MAS.md:43` / `tasks.md:12`; assertion `assert_m16_epoch_handoff_drain_timeout_fatal_11`
    (`verification.md:24`, `FSM.md:98`).
- **Impact:** `< 32` is always true at max 31 (the continue-arc never exits upward) and `== 32` is
  never true (the FATAL-arc is dead) → a JTAG AXI-Lite txn outstanding across a reset/epoch boundary,
  or a TRST-during-txn that cannot clean-abort, loops in DRAIN_ABORT with no timeout escape;
  `epoch_handoff_fatal_o` never fires; `assert_m16_..._11` is falsified. (M16 does retain a legitimate
  `clean abort -> IDLE` exit at `FSM.md:57`, so DRAIN_ABORT is not a total sink — but the timeout
  fail-stop is still unreachable.)
- **Minimal fix:** identical to H-02 — `drain_abort_count_q[5:0]` + `>=` compare.

### H-04 — withdrawn CRC9 golden vectors presented as ACTIVE in 5 machine/test-authoritative locations
- **Severity: HIGH** (independently raised by BOTH Domain C and Domain D; a machine-and-test
  contract carries two contradictory golden sets with no machine-decidable disambiguation, and the
  canonical-looking fields carry the WRONG set. This is the C3E-self-admitted OI-C3E-01 — but it is
  materially larger than the "mas.json 573/592, LOW/provenance" scope C3E assigned it.)
- **The active (correct) set** — independently reproduced by two from-scratch impls (bitwise
  MSB-first LFSR + GF(2) long division by G=0x319) over the 389-bit field, agreeing with each other
  AND the authoritative generator `arch_spec/SYS/hipi_crc9_reference_generator.md:89-93`:
  **V1=0x000, V2=0x18C, V3=0x1B1, V4=0x00D, V5=0x07F**.
- **The withdrawn (non-reproducible) set** — `V2=0x03B, V3=0x1D3, V4=0x107, V5=0x167` — still
  presented as **live** at:
  1. `mas/mas.json:573` — key `crc9_profile`, value: "…Golden vectors V1=0x000,**V2=0x03B,V3=0x1D3,
     V4=0x107,V5=0x167** (clean-check residual 0x000)." — **no** machine-decidable withdrawn marker.
  2. `mas/mas.json:592` — key `crc9_rx_rule`, value: "…5 golden vectors **unchanged**
     (V1=0x000,**V2=0x03B**,…)." — affirmatively asserts the withdrawn values are current.
  3. `arch_spec/SYS/hipi_standard_profile_matrix.yaml:66` — machine key `golden_vectors_v1_to_v5`
     (inside the `&crc9_profile` authoritative anchor) yaml-extracts to the withdrawn set with
     "…the values themselves are **UNCHANGED**." (main agent extracted via `yaml.safe_load`).
  4. `mas/M11_hipi_endpoint/tasks.md:103` — the live `m11_crc9_golden_vectors` directed-test row:
     "CRC9 regression over V1..V5 …: V1=0x000, **V2=0x03B, V3=0x1D3, V4=0x107, V5=0x167**" —
     contradicts `tasks.md:25` (active set, same file).
  5. `mas/M11_hipi_endpoint/MAS.md:121` — RC-08 row: "The 5 golden vectors (V1=0x000, **V2=0x03B,
     V3=0x1D3, V4=0x107, V5=0x167**) **STAY**".
- **Impact:** the correct active set is **absent from every mas.json CRC *field*** (it appears in
  mas.json only inside a free-text closure narrative at `:2332`). A downstream RTL/verification-vector
  generator or a second reviewer that reads the canonical machine field `crc9_profile` (mas.json) or
  the machine key `golden_vectors_v1_to_v5` (profile-matrix), or the test-author that reads
  `tasks.md:103`, builds the **broken, non-reproducible** regression — a verification false-fail (or a
  false-pass masking a broken CRC engine). No HIPI RTL exists yet (pre-RTL), so nothing has shipped →
  HIGH not CRITICAL; but these are exactly the fields the next stage consumes. Graded by real machine
  impact, NOT auto-exempted as "historical" (directive item 5): mas.json and the profile-matrix are
  machine artifacts, and the withdrawn values sit in ordinary string/array values, positively labeled
  "UNCHANGED"/"STAY", with the disambiguating "tombstoned" note only near the *newest* block.
- **Correct pattern already exists in-repo:** `mas/interfaces/hipi_external_paif_flit.yaml:157-162`
  quarantines the old set under a `golden_vectors_withdrawn_provenance` key; `wide_tsv.yaml:349`
  uses `superseded_prior_values`. The 5 stale-active locations were simply not updated to match.
- **Minimal fix:** at each of the 5 locations replace the `0x03B/0x1D3/0x107/0x167` literals with
  the active `0x18C/0x1B1/0x00D/0x07F` (or a pointer to the generator doc), and in mas.json add the
  active set as a real machine field (e.g. `crc9_golden_vectors_active`) so no consumer must parse
  prose; drop the "UNCHANGED"/"STAY" assertions.

## 3. MEDIUM findings

### M-01 — M13/M16 use a fragile exact `==` timeout compare; siblings deliberately use `>=` + margin
- **Severity: MEDIUM** (independent of the width bug in H-02/H-03: even after widening, an exact
  `==` equality against the timeout constant is fragile).
- **Evidence:** `M13.../FSM.md:87` gates FATAL on `epoch_drain_count_q == …(32)`; `M16.../FSM.md:56`
  on `drain_abort_count_q == …`. Contrast `M09/M12.../FSM.md` which C3D re-pinned to counter-from-0,
  drain_empty-before-compare, and **`>=`** (`M12/FSM.md:66,90`). A single missed increment
  (clock-enable gating, an extra observe-register stage) makes an exact-`==` comparator skip the
  match value and hang even after the width is fixed.
- **Minimal fix:** adopt the M09/M12 `>=` + counter-from-0 pinning for M13/M16 (folds naturally into
  the H-02/H-03 fix).

### M-02 — semantic_contract_gate.py structural blind spot: `addr`/`prot` widths are sum-anchored only, no cross-file check
- **Severity: MEDIUM** (the gate is real and catches all 7 prescribed negative mutations — verified
  — but has a specific hole; exploiting it needs a coordinated sum-preserving multi-field edit).
- **Evidence (main agent reproduced):** C2 anchors only the field-sum (120/51) + `active_contract_
  widths`; C4 individually anchors `wstrb/rdata/is_write/is_read/wdata/resp`; C6 anchors `epoch` —
  but **`addr` and `prot` have no per-field anchor** (`semantic_contract_gate.py:212-226` contain no
  `addr`/`prot` `.get()`), and no check ever cross-reads the M13 `MAS.md` packed-word widths against
  the interface YAML (C2/C4/C6 all read only `axi4_lite_32.yaml`). Sandbox repro: mutating the
  interface YAML `addr 64→60, prot 3→7` (sum preserved = 120) → gate returns **exit 0 (PASS, BLIND)**.
- **Impact:** a sum-preserving mis-declaration of the security-critical `addr` width (or `prot`) —
  even made consistently across the YAML and M13 MAS.md — passes the gate green; the generated CDC
  packing width for addr/prot would be wrong while the gate reports PASS. The other fields are
  protected; only addr+prot are exposed.
- **Minimal fix:** add `EXPECT_ADDR_WIDTH=64` / `EXPECT_PROT_WIDTH=3` per-field anchors in C4,
  and/or add a check that parses the M13 `MAS.md` packed-word bit-ranges and asserts equality with
  the `axi4_lite_32.yaml` field widths (closing the "all checks read one file" gap).

### M-03 — ref-domain common-mode watchdog cannot fire for a PLL dead-on-arrival at cold boot (pre-arm blind spot)
- **Severity: MEDIUM** (the runtime common-mode case — the original M-04 — is genuinely CLOSED;
  this is a narrower residual sub-case).
- **Evidence:** the C3D ref-domain watchdog arms only after BOTH `locked_ref_sync==1` AND ≥1
  heartbeat toggle (`M02/FSM.md:110`), with `assert_m02_common_loss_no_false_fire_pre_arm_17`
  guaranteeing it cannot fire pre-arm (`FSM.md:120`). The heartbeat is a clk_sys divider
  (`MAS.md:145`). If the shared PLL is **dead from cold boot** (never locks), `locked_ref_sync`
  stays 0 and clk_sys never toggles → the watchdog stays `WD_DISARMED` forever and, by its own
  no-false-fire invariant, cannot latch `common_clock_loss_fatal_ref_o`.
- **Impact:** a PLL/VCO dead-on-arrival produces a silent no-boot: M03 never leaves RESET, M02's
  per-domain latches are clocked by dead domains, and the ref watchdog is disarmed — no in-chip
  fail-stop/irq. Plausibly caught only by an unspecified board/host boot-timeout; no OI captures it.
  (The runtime "PLL dies after lock" case IS covered by the ref-domain watchdog with clockless irq —
  independently confirmed closed below.)
- **Minimal fix:** either add a `ref_clk_i`-domain "lock-by-deadline" arm-or-fatal timer (arm even
  absent `locked`, so a never-lock boot latches fatal), or explicitly scope the dead-at-boot case to
  an external host boot-watchdog and register it as an OI.

## 4. LOW findings

- **L-01 — M06 `owner_o[2:0]` bit-field packing is provenance-only but under-pinned**
  (`M06.../MAS.md:27`): the port packs `[1:0]`=owner-encoding + `[2]`=`fatal_drain_stuck_o` mirror,
  referencing a removed duplicate `owner_o[1:0]` (C3C M-02). Internally consistent, but an RTL
  generator could emit `[2]` as a third owner-encoding bit rather than a fatal mirror. Fix: state
  the bit-field packing as an explicit sub-table.
- **L-02 — M10 arbiter fairness bound is a disclosed-but-unproven obligation**
  (`M10.../FSM.md:107-108,247`): `assert_m10_opportunity_bound_safety` carries "Formal proof remains
  the HONEST OBLIGATION `OI-M10-ARB-BSV-01` (NOT yet proven)". Correctly disclosed and ledgered
  (close_by G4); the FSM states are all reachable and bounded. Informational — starvation-freedom is
  asserted, not yet proven.
- **L-03 — M03 transition-table row with a permanently-false guard, self-documented**
  (`M03.../FSM.md:36`): `OPERATIONAL | recovery_drain_count_q==RecoveryDrainTimeoutCycles (cannot
  occur here, listed for completeness) | — | n/a`. The guard can never fire in OPERATIONAL (the
  counter only runs in RECOVERY); annotated "cannot occur here". Cosmetic; recommend deleting the
  row or moving it to a note so a reader does not mistake it for a live arc.

## 5. Independently confirmed-CLOSED (no inheritance)

- **CRC9 math — CLOSED (reproduced).** Two from-scratch impls (MSB-first LFSR; GF(2) long division
  by G=0x319) over the 389-bit field agree with each other AND the authoritative generator:
  **V1=0x000/V2=0x18C/V3=0x1B1/V4=0x00D/V5=0x07F**. The *math* is sound; the defect (H-04) is that
  the *withdrawn* set is still presented as active in 5 machine/test surfaces.
- **M09/M12 drain = 1088 — CLOSED (re-derived).** On-disk in both FSMs + `mas.json:376,688`
  (`DrainTimeoutCycles: 1088`, `1055 modeled + 33 margin`). C3D **pins** counter-from-0,
  drain_empty-evaluated-before-compare, and `>=` compare (`M09/M12 FSM.md §2.2`) — the exact three
  semantics the post-C3C H-03 flagged as unpinned; the prior 1-cycle knife-edge is gone
  (independent probe: worst counter 1058 < 1088). 1032/1056/1860/7428 tombstoned in machine-decidable
  `_withdrawn_*` keys.
- **Y-01 YAML parse — CLOSED.** All 42 design YAML `safe_load` clean (0 fail), including
  `hipi_external_paif_flit.yaml` and `hipi_standard_profile_matrix.yaml` (the prior ~line-301 /
  ~line-103 parse failures are resolved).
- **M13 120/51 bidirectional field conservation — CLOSED (modeled).** Independent pack/unpack:
  request sum=120, response sum=51, both words collision-free at maximal width; all 4 WSTRB byte-lane
  patterns conserved forward; RDATA[31:0] returns bit-for-bit reverse; is_write/is_read direction
  flags present; single-outstanding refuses a 2nd issue; stale-epoch response dropped with pending
  preserved (never delivered to M11). The C3E H-A/M-A closures (RDATA return, WSTRB) hold.
- **semantic_contract_gate.py teeth — CLOSED for the 7 prescribed mutations.** All of
  wstrb-4→8 (sum-consistent and inconsistent), field-delete, WSTRB-drop, RDATA-drop, epoch-8, and
  direction-reversal return exit 1 (caught by C2/C4/C6). The only gap is the narrow addr/prot
  sum-only blind spot (M-02).
- **Machine layer — CLOSED.** frozen RTL zero-diff; `mas.json` Nix self-hash reproducible
  `288b8ab9…`; freshness 128/0/0; RDL elaborates 88 fields with exactly 14 `we!=False`;
  OI-ledger has structured owner/close-gate/status (no bare RTL-affecting TBD); every module M01–M18
  carries REQ ids; TSV/ECC/thermal arithmetic (1228+1114=2342, 8 slices, 40-bit thermal) sums clean.
- **Runtime common-mode clock loss (original M-04) — CLOSED.** A ref-clk-domain watchdog on clk_sys
  now exists (`M02/MAS.md §9`, `FSM.md §7`) with a clockless unmaskable irq (`M01/MAS.md:31,39`),
  CDC-12 registered, and the C3C "SOLE closure" overclaim explicitly withdrawn+scoped to per-domain
  loss (`M03/FSM.md:83-97`). Only the dead-at-boot pre-arm sub-case remains (M-03).

## 6. Gate computation

| Gate | Predicate | Counts | Result |
|---|---|---|---|
| Harness | `critical==0 && high<=2` | 0 crit, 4 high | **FAIL** |
| Strict zero-HIGH | `critical==0 && high==0` | 0 crit, 4 high | **FAIL** |

Both gates FAIL on 4 HIGH. Per standing policy `ready-for-rtl` requires the **strict** gate **plus**
explicit user authorization; strict FAILs, so RTL is not authorized regardless. (Note: had the two
CRITICAL-candidate findings H-01/H-02 been graded CRITICAL as the domain reviewers proposed, the
harness gate would fail on `critical>0` as well; the verdict is unchanged either way.)

## 7. Constraints honored

Read-only. Only this artifact written. No RTL / `.claude/**` / `idea/` / `mas.json` / `scripts/**`
modification; no synthesis; no residual ledger; no handoff opened or closed; **`ready-for-rtl` NOT
opened**. Frozen `rtl/gpgpu/**` + `rtl/dram/**` verified zero git diff. All analysis scripts and
gate-mutation sandboxes confined to `/tmp`. No prior conclusion inherited — every closure above was
re-derived (CRC reproduced, RDL re-elaborated + `we`/source re-audited, drain re-modeled, self-hash
recomputed, gate re-mutated, YAML re-parsed, M13 conservation re-modeled).

## 8. Stop point

**G3 user gate.** Post-C3E strict result: **CRITICAL 0 / HIGH 4 / MEDIUM 3 / LOW 3** — harness gate
**FAIL**, strict zero-HIGH gate **FAIL**. Four HIGH findings block RTL: **H-01** (M05 FIRST_FAULT
payload un-sourceable — CRITICAL-candidate), **H-02** (M13 dead drain-timeout counter), **H-03** (M16
identical dead drain-abort counter), **H-04** (withdrawn CRC vectors presented as active across 5
machine/test surfaces). Recommended next step is a **directed fix round C3F** scoped to H-01..H-04
(folding in M-01 exact-compare, M-02 gate addr/prot anchor, M-03 dead-at-boot OI, and the three LOW),
then a further independent strict re-review. Awaiting your decision — no round is auto-started, and
`ready-for-rtl` stays closed.
