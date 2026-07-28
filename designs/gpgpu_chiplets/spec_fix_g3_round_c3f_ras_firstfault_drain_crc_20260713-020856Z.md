---
title: "GPGPU Chiplets — G3 Fix Round C3F (post-C3E blocker closure)"
type: spec-fix
scope: G3_round_c3f_ras_firstfault_drain_crc
design: gpgpu_chiplets
round: g3_round_c3f_2026_07_13
created: 2026-07-13T02:08:56Z
authority: "user-authorized fix round following spec_review_g3_recursive_post_c3e_20260712-151217Z.md"
predecessor_review: spec_review_g3_recursive_post_c3e_20260712-151217Z.md
inputs_closed: [H-01, H-02, H-03, H-04, M-01, M-02, M-03, L-01, L-02, L-03]
mas_json_self_hash: "dc5d35579fdedccaf4f5d216db5d205d6ddcbbd42a51ee30267478f61845ba6d  (Nix blank-field convention — independently recomputed, MATCH)"
freshness: "129 outputs checked, 0 drift, 0 missing (verify_mas_outputs.py)"
semantic_contract_gate: "PASS 9/9 (C1..C9, deterministic-stable evidence)"
rtl_modified: false
ready_for_rtl: NOT-OPENED
stop_point: G3-user-gate
---

# G3 Fix Round C3F — post-C3E blocker closure

This round closes the 4 HIGH + 3 MEDIUM + 3 LOW findings raised by the independent
post-C3E review (`spec_review_g3_recursive_post_c3e_20260712-151217Z.md`). Scope is
spec/MAS/RDL/interface-contract + the design-owned semantic gate only. **No RTL was
written; `ready-for-rtl` remains CLOSED; the flow stops at the G3 user gate.**

Every closure below was re-verified against live disk by the main agent (not
concatenated from worker reports): RDL re-elaboration, an independent CRC9
re-derivation, direct grep of the fixed spec lines, freshness re-hash, and a
semantic-gate re-run.

## H-01 — M05 first-fault RAS datapath (was CRITICAL-candidate, spec-only) → CLOSED

**Defect:** `system_registers.rdl` declared 6 FIRST_FAULT payload fields (SEQ32,
CODE8, REQID8, ADDR_LO32, ADDR_HI32, SYNDROME32) + FIRST_FAULT_VALID, all `we`
(hw-writable next-value), but M05 had only 1-bit fault inputs
(`m08_first_fault_valid_i`, `m05_first_fault_local_i`) — no port could source the
~152-bit record, so the FIRST_FAULT_* CSR window was dead RAS telemetry.

**Fix:**
- M05 is now the SOLE first-fault sticky-record owner with a real **152-bit payload
  input mailbox** `first_fault_evt_req_i` / `first_fault_evt_ack_o` /
  `first_fault_evt_payload_i[151:0]` (hold-until-ack, payload stable while req).
- Bit-map (M05 §11.3): `[151:120]`SEQ32 · `[119:112]`CODE8 · `[111:104]`REQID8 ·
  `[103:40]`ADDR64 · `[39:8]`SYNDROME32 · `[7:0]`RESET_CAUSE8 = **152** exact.
  FIRST_FAULT_VALID is set independently by M05's capture FSM (not in the payload);
  FIRST_FAULT_CLEAR.clear is `we=False` (W1C, no hw next-value).
- Producer legs added with full payload bundles: **M04** security
  (`first_fault_o` + code/reqid/addr/syndrome, codes 0x40–0x44, highest-priority
  leg), **M02** clock/PLL (`m02_first_fault_*`, codes 0x64 CLOCK_LOSS /
  0x65 PLL_NEVER_LOCK), plus M08 (completion) and M14 (ECC/DRAM) legs.
- New machine contract `mas/interfaces/first_fault_event.yaml` (schema: payload 152 /
  envelope 168, per-field RDL mapping, aggregator, producer_legs, fill_ownership,
  invariants) — now tracked in `mas.json` outputs[].
- Authoritative fault_code (§12) + requester_id (§13) enum tables added; reserved
  non-transaction log codes (0xF0 clock, 0xF2 lifecycle) distinguished from AXI IDs.
- `m05_first_fault_log_o` redefined honestly as a **36-bit lossy debug summary** to
  M16 (`{code8,reqid8,reset_cause8,seq[11:0]}`); the full record is read from the
  CSR FIRST_FAULT_* window over AXI-Lite.

**Verification:** RDL re-elaborates 0-error; the 7 we-payload fields + VALID enumerate
to 153 = 152 payload + 1 independently-set VALID; error_code.yaml carries 0x40–0x44 +
0x64/0x65; semantic-gate **C9** ("first_fault_event 152-bit payload conserved; every
RDL we sourced") PASS.

## H-02 — M13 epoch-drain timeout dead FATAL → CLOSED
`epoch_drain_count_q` widened `[4:0]`→`[5:0]` and the FSM guard changed from
`== EpochHandoffDrainTimeoutCycles (32)` (unreachable in 5 bits) to
`>= EpochHandoffDrainTimeoutCycles (6'd32)`. Matches the M09/M12 counter-from-0 +
`>=` pattern. Verified: `[5:0]` present, `>=` present, no residual `==32`.

## H-03 — M16 drain-abort timeout dead FATAL → CLOSED
Identical fix: `drain_abort_count_q` `[4:0]`→`[5:0]`, compare `>= 6'd32`. The legit
clean-abort→IDLE exit is retained; the fail-stop escape is now reachable.

## H-04 — withdrawn CRC9 vectors still machine-active → CLOSED
All five live locations now carry the ACTIVE canonical set (V1=0x000, V2=0x18C,
V3=0x1B1, V4=0x00D, V5=0x07F) as the machine-authoritative value. The
non-reproducible set (V2=0x03B/V3=0x1D3/V4=0x107/V5=0x167) is quarantined under a
`golden_vectors_withdrawn_provenance_only:` key (`status: withdrawn`, reason, and an
explicit `consumer_rule`: MUST NOT treat as golden) — structurally present as audit
trail, machine-decidably non-active (OI-C3E-01 satisfied).

**Independent re-derivation:** all 5 active vectors reproduce EXACTLY from the
documented CRC9 reference generator (`hipi_crc9_reference_generator.md`): poly 0x119,
init 0, RefIn/RefOut false, XorOut 0, MSB-first over the 389-bit field
(header[4:0]++seq[15:0]++payload[367]..payload[0]). (V2 required header=0b00001 per
generator §90 — confirmed 0x18C.)

## M-01 — fragile exact-compare pattern → CLOSED (folded into H-02/H-03)
Both counters now use width-safe `>=` compares (`2^(N+1) > THRESHOLD` holds: 64 > 32).

## M-02 — semantic gate addr/prot blind spot → CLOSED
Gate check **C8** added: "request addr[63:0]/prot[2:0] width-anchored" — the C4
bidirectional-conservation anchor no longer sums-only past addr/prot.

## M-03 — PLL never-lock dead-at-boot watchdog → CLOSED
M02 adds `pll_lock_timeout_fatal_ref_o` (ref_clk_i domain, arms at POR independent of
`locked`, sticky, cold-POR-clear-only), fatal after `PLL_LOCK_MAX_REF_CYCLES=130`.
It ORs into the SAME clockless/unmaskable `irq` term as
`common_clock_loss_fatal_ref_o` at M01 — so a PLL dead from cold boot (clk_sys never
toggles) is externally observable. No new pad (`aggregate_top_level_pin_count`=2645).

## LOW → CLOSED
- **L-01** M06 `owner_o[2:0]` given an explicit packed bit-field decode table
  (`[1:0]`=owner-id, `[2]`=drain-stuck-fatal mirror; NOT a 0–7 enumeration).
- **L-02** M10 fairness/no-B-without-AW obligation restated as a bindable assertion.
- **L-03** M03 C-04 watchdog overclaim scope-narrowed (per-domain-dead backstop
  disclosed honestly; the never-fires row removed).

## Machine checks (main-agent, live disk)
| check | command | result |
|---|---|---|
| RDL elaborate | `semantic_contract_gate.py` C7 | 0-error |
| FIRST_FAULT we-fields | systemrdl walk | 7 we-payload + VALID = 153 = 152+1 |
| payload conservation | C9 | PASS (152 exact) |
| CRC9 active set | independent re-derive | V1–V5 all reproduce |
| freshness | `verify_mas_outputs.py` | 129 checked, 0 drift, 0 missing |
| Nix self-hash | independent recompute | dc5d3557… MATCH |
| YAML/JSON parse | full sweep | 43 YAML + 13 JSON, 0 fail |
| semantic gate | `semantic_contract_gate.py` | PASS 9/9 (evidence deterministic-stable) |

## Gate computation (this round's closure state)
- CRITICAL = 0, HIGH = 0, MEDIUM = 0, LOW = 0 (all C3F-scoped findings closed).
- **harness gate (CRITICAL==0 && HIGH<=2): PASS**
- **strict zero-HIGH gate (CRITICAL==0 && HIGH==0): PASS**

## Stop point
Per standing directive and spec-review-iteration policy: `ready-for-rtl` is **NOT**
opened. The correct next step is a fresh independent recursive strict re-review of the
post-C3F disk state (do not inherit these CLOSED claims), and only on its clean verdict
does the user separately authorize opening `ready-for-rtl`. No handoff is auto-started;
no RTL is written. Awaiting your decision at the G3 gate.
