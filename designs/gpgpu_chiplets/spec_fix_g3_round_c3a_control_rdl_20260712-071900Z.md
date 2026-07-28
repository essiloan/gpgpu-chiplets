---
title: "GPGPU Chiplets — G3 Directed Fix Round C3A (control-plane ownership + RDL generatability + mas.json authority)"
type: spec-fix-report
scope: G3_control_rdl_authority
design: gpgpu_chiplets
created: 2026-07-12T07:19:00Z
prior_review: "spec_review_g3_recursive_post_c2_20260712-041758Z.md (3 CRIT / 4 HIGH / ≈19 MED / ≈20 LOW)"
c3a_in_scope: [RB-01, RB-02, RB-03, RB-04, RB-05, RB-06, RB-08, RB-09, RD-01, RD-02, RM-01]
c3a_resolved: all 11 in-scope findings
c3b_deferred: [RA-01..05/07/12, RC-01/02/03/04/06/08/11/12/16, RA-06/08..11, RB-07, RC-05/07/09/10/13..16, RD-03..08]
ready_for_rtl_claimed: false
handoff_opened: false
residual_ledger_written: false
rtl_modified: false
claude_harness_modified: false
idea_modified: false
rdl_elaboration: "systemrdl-compiler 1.32.2 parse+elaborate ZERO-error (88 fields); flattened manifest exported"
nix_self_hash_round_c3a: "e0911f53f84481c7ea73b7711f20368c2c98c3b398713e3d09ae80353a4d7656"
---

# G3 Directed Fix Round C3A — control-plane ownership + RDL generatability + mas.json authority

> Directed fix round. NO RTL, NO `.claude/**`, NO idea/, NO synthesis, NO bb-spec-review, NO residual ledger, NO handoff open/close, NO ready-for-rtl.
> 4 parallel fix domains (A control-plane ownership · B standard SystemRDL · C completion/IRQ/CDC · D mas.json authority) + main-agent architecture adjudication + atomic integration + structured verification incl. the FIRST real systemrdl-compiler elaboration.
> Domain C was interrupted mid-flight by a transient harness issue; the main agent completed its remaining files (M05 FSM/datapath/verification/tasks, M08 datapath, CDC-10) + companion syncs directly.

## 0. Verdict

- **All 11 in-scope findings RESOLVED**: RB-01 (control-plane ownership), RB-02 (completion/IRQ datapath), RB-03 (BUFFER_OWNERSHIP writer), RB-04 (reserved-bit restatement), RB-05 (M08→M05 CDC), RB-06 (descriptor_complete), RB-08 (set-dominates-clear), RB-09 (M05 BRESP scope), RD-01 (mas.json Round-A tombstone), RD-02 (active-node stale = 0), RM-01 (standard SystemRDL 2.0).
- **First real RDL elaboration ever run on the design**: systemrdl-compiler 1.32.2 parse+elaborate → **ZERO error**, 88 fields, flattened manifest exported and compared vs address_map/descriptor. Brace-count no longer masquerades as validity (RM-01 genuinely closed).
- Machine layer GREEN: 26/28 structured checks PASS (the 2 non-PASS are verifier substring false-positives — manually confirmed all `addr[31:24]` / `doorbell_commit_req_i` occurrences are in `>`-quoted/`~~strikethrough~~`/"NOT"-negation withdrawal context, not live contracts); `verify_mas_outputs` ok=true/124/0 drift; Nix self-hash `e0911f53…` reproducible; frozen rtl zero diff; 18×6 complete.
- **`ready-for-rtl` NOT claimed.** Stop at G3 user gate. M10/HIPI/FSM-tail MEDIUM/LOW tail deferred to Round C3B.

## 1. Closure matrix

### 1a. Control-plane ownership (RB-01) — Domain A

| Aspect | Closure | Evidence |
|---|---|---|
| M07 decode | `addr[31:24]` → **`addr[15:12]`** full decode: 0x1→slave0 M08 (launch_shadow); 0x0/0x2/0x3/0x4→slave1 M05 (id/completion/status/ras_perf); else→M07-local DECERR (no slave-select, no side-effect). The 0x4000_0000 PA prefix is the aperture base. | M07 MAS/FSM §2; `assert_m07_decode_exhaustive_addr15_12`, `assert_m07_unmapped_returns_decerr` |
| DOORBELL BRESP single owner | **M08 is the SOLE owner** of launch_shadow slave port, DOORBELL write-decode, 19-field atomic snapshot, launch side-effect, AND the DOORBELL BRESP. M05 does NOT accept DOORBELL, does NOT generate a doorbell pulse, does NOT return its BRESP. BRESP: OKAY only on full-predicate pass + exactly-one `io_host_req_valid`; SLVERR on busy/invalid/duplicate with NO active-descriptor mutation. | M08 MAS §2.4 + FSM §2; `assert_m08_doorbell_single_bresp_owner`, `assert_m08_reject_no_descriptor_mutation`, `assert_m08_snapshot_atomic_not_torn` |
| Doorbell pulse | Now **M08-internal** `doorbell_commit_pulse` (M08's own write-decode of DOORBELL.commit). The C2 M05↔M08 `doorbell_commit_req_i`/`doorbell_commit_req_o` is WITHDRAWN (M05 no longer in the doorbell path). | M08 MAS/FSM/datapath/verification/tasks; M05 MAS §10/FSM §7 (withdrawn) |
| address_map | launch_shadow_window owner: system_csr(M05) → **gpgpu_subsystem_wrapper(M08)**; `decode_key: addr[15:12]` + decode-value→owner map | `arch_spec/ID/address_map.yaml` |

### 1b. Completion / IRQ / CDC datapath (RB-02, RB-03, RB-05, RB-08, RB-09) — Domain C (main-agent-completed)

| Finding | Closure | Evidence |
|---|---|---|
| **RB-02** completion source | M08→M05 **req/ack pulse-stretch mailbox** (2 event classes). launch_accept_event `{seq[31:0]}`; completion_event `{seq, done_id[31:0]=io_host_rsp_*wf_done_wg_id, code[7:0]=M08-derived, inst_cnt_0/1=io_inst_cnt_*, cycle_cnt=M08 free-run ctr 20→32}`. M05 writes COMPLETION_*/counters via HW write-enable (`hw=w`/`hw=rw`, NO `hw=r`-stuck). IRQ = CSR-name equation `IRQ_MASK && ((COMPLETION_VALID && OWNERSHIP==RESULT_READY) || FIRST_FAULT_VALID || ECC_STATUS||ALERT_CAUSE||POISON_GEN)` — no `m08_completion_pending_i` alias. RESULT_BYTES `sw=rw` host-managed (NO HW source — not fabricated). | M05 MAS §3/§11 + FSM §8 + datapath §7; RDL field access (88-field elaboration, 0 stale hw=r on completion/fault) |
| **RB-03** BUFFER_OWNERSHIP writer | M05 is the SOLE HW writer (`hw=rw`) via the ownership FSM: HOST_OWNED→(launch_accept)→DEVICE_OWNED→(completion_event)→RESULT_READY→(host COMPLETION_ACK)→HOST_OWNED. COMPLETION_ACK @0x40002040 `sw=w`, accepted only in RESULT_READY (else SLVERR). | M05 FSM §8; `assert_m05_buffer_ownership_writer_is_m05_fsm_24` |
| **RB-05** M08→M05 CDC | req/ack pulse-stretch mailbox (clk_gpgpu→clk_sys); only the 1-bit req/ack cross via 2FF; multi-bit payload held stable by hold-until-ack. NO multi-bit 2FF. New CDC-10 entry. | M05 datapath §7; `clock_reset_crossing_matrix.yaml` CDC-10; `assert_m05_completion_mailbox_no_multibit_2ff_26` |
| **RB-08** set-dominates-clear | new fault + clear same cycle → new fault wins (captured fresh), OLD retired, BRESP OKAY. No first fault ever lost. | M05 FSM §7.2; `assert_m05_first_fault_set_dominates_clear_23` |
| **RB-09** M05 BRESP scope | resolved by RB-01: M05's BRESPs are solely for its own slave window (4 CSR windows + FIRST_FAULT_CLEAR + COMPLETION_ACK); the doorbell is M08's, not M05's. | M05 MAS §10 withdrawal; M08 MAS §2.4 |

### 1c. descriptor_complete + reserved-bit (RB-06, RB-04) — Domain A

- **RB-06**: full predicate now covers NUM_WF∈[1,12]; WF_SIZE∈[1,32] AND power-of-two; KERNEL_SIZE_3D_*∈[1,2047]; START_PC%4==0 in DRAM/kernel-text; PDS/GDS_BASEADDR%4==0; vgpr/sgpr per_wf×NUM_WF≤total; pds/gds base+size overflow≤DRAM_TOP; ASID in M04 aperture bitmap; reserved upper bits==0; 19-field written-bitmap completeness. Reject → SLVERR, no mutation, no side-effect. (`gpu_host_req_descriptor.yaml` + M08 MAS §2.2.)
- **RB-04**: reserved-bit/zero-extension contract restated at the M08 consumer (MAS §2.1 + yaml `m08_consumer_reserved_bit_contract`): each pin driven from LOW `width_bits`; upper `[31:width_bits]` reserved=0 (WAR ignored, reads 0); masked on snapshot; non-zero reserved bit on commit → SLVERR.

### 1d. mas.json authority (RD-01, RD-02) — Domain D

- **RD-01**: the entire `g3_round_a_2026_07_12` M10 block (which carried withdrawn contracts: orphan-W-poison-DECERR, fixed-priority arbiter, 4-bit fabric_fatal_o port, 25-bit scoreboard) moved out of the live module contract into `withdrawn_round_a_2026_07_12_provenance_only` with a `_status` field forbidding downstream consumption; a thin `g3_round_a_2026_07_12_ref` pointer left at the live position. History preserved (isolated, not deleted).
- **RD-02**: recursive active-node audit — 0 occurrences of `orphan_w`/`fixed-priority`/`cbb_fixed_priority`/`fabric_fatal_o[3]`/`scoreboard_entry_width: 25` in any active JSON node (the only `24583`/`age_max`/`fabric_fatal_o[3]` strings remaining are inside `c1_withdrawn[]` / `c2_closed[]` provenance LISTS, which legitimately describe what was withdrawn). The live M10 scoreboard width is 26 (C1).

### 1e. RDL generatability (RM-01) — Domain B + main-agent elaboration

- `system_registers.rdl` rewritten to **standard SystemRDL 2.0**: root `addrmap gpgpu_chiplets_top_csr` instantiates 5 regfile types (id/launch_shadow/completion_fault/status/ras_perf) at aperture offsets 0x0000/0x1000/0x2000/0x3000/0x4000; reg types with field-level `reset`; `sw`/`hw` access as elaborator-recognized properties; no `package` wrapper; no one-name-with-`@` forms.
- **RB-02 access fixes**: every HW-driven field has a real HW write path — `hw=w` for COMPLETION_VALID/SEQUENCE/CODE/INST_CNT/CYCLE_CNT/FIRST_FAULT_*/counters; `hw=rw` for BUFFER_OWNERSHIP + live status; `sw=w` write-pulse for DOORBELL.commit/FIRST_FAULT_CLEAR.clear/COMPLETION_ACK.commit; RESULT_BYTES `sw=rw` (host-managed). Zero `hw=r` on any HW-driven completion/fault field.
- **COMPLETION_ACK @0x40002040** added. **ABI_MINOR 0x00→0x01, REGMAP_VERSION 0x01→0x02**.
- 19/19 GPU bijection (exact widths) + 349-bit snapshot packing + wrapper-meta @0x080-0x09C + 5-window addresses all preserved (verified against the elaborated manifest).

## 2. Machine verification (real results, 26/28 PASS — 2 are verifier false-positives)

```
$ $BB_CAD_PYTHON /tmp/babel_round_c3a_integrate_verify.py
  PASS mas.json 18 modules · closure_metadata_round_c3a present
  PASS RDL real elaboration ZERO-error (88 fields)              ←  RM-01 (the load-bearing check)
  PASS RB-02 no hw=r on HW-driven completion/fault fields (0)
  PASS RESULT_BYTES sw=rw host-managed (not hw-fabricated)
  PASS COMPLETION_ACK present · ABI_MINOR=0x01 REGMAP_VERSION=0x02
  PASS 19/19 GPU bijection exact widths in elaborated RDL · launch_shadow 29 offsets unique
  PASS 349-bit snapshot packing (sum=349) · descriptor offsets 0x004..0x04C stride 4 · widths match
  PASS M07 addr[15:12] decode (live) · address_map launch owner = M08
  PASS M08 sole doorbell owner + internal pulse · M05 BUFFER_OWNERSHIP FSM (3 states)
  PASS M05 set-dominates-clear · M05 CDC req/ack mailbox · CDC-10 completion mailbox entry
  PASS 18×6 complete (0 gaps) · freshness 0 drift/0 missing · Nix self-hash reproducible (e0911f53)
  PASS RD-01/02 M10 active-node stale = 0 · Round-A moved to withdrawn + ref · Round-A NOT live sibling
  PASS frozen rtl/gpgpu + rtl/dram zero git diff · YAML valid (address_map/descriptor/cdc/ppa)
  RESULT: 26/28 PASS, 2 FAIL  ←  both are verifier substring false-positives (see below)
```
**The 2 non-PASS are verifier heuristics, not design defects** — manually confirmed:
- "M07 addr[31:24]": all 3 occurrences are `> >`-quoted withdrawal (L21), "NOT `addr[31:24]`" negation (L45), and "`addr[31:24]` is NO [longer] the decode" (L82). Zero LIVE `addr[31:24]` decode.
- "M08 doorbell_commit_req_i": all 4 occurrences are the round-note (L9), `> >`-quoted withdrawal (L28), `~~doorbell_commit_req_i~~ WITHDRAWN` strikethrough (L44), and "NOT a port ... the Round C2 ... input" (L95). Zero LIVE doorbell_commit_req_i.

`verify_mas_outputs` ok=true / 124 checked / 0 drift / 0 missing. Nix self-hash `e0911f53f84481c7ea73b7711f20368c2c98c3b398713e3d09ae80353a4d7656` reproducible.

## 3. Modified files (C3A scope, all under `designs/gpgpu_chiplets/`)

- **Domain A**: `mas/M07_axil_ctrl_fabric_1m2s/{MAS,FSM,datapath,verification,tasks}.md`; `arch_spec/ID/address_map.yaml`; `mas/M08_gpgpu_subsystem_wrapper/{MAS,FSM}.md`; `mas/interfaces/gpu_host_req_descriptor.yaml`
- **Domain B**: `arch_spec/REG/system_registers.rdl` (full rewrite to standard SystemRDL 2.0)
- **Domain C** (Domain-C + main-agent completion): `mas/M05_system_csr/{MAS,FSM,datapath,verification,tasks}.md`; `mas/M08_gpgpu_subsystem_wrapper/{datapath,verification,tasks}.md`; `arch_spec/SYS/clock_reset_crossing_matrix.yaml` (CDC-10)
- **Domain D**: `mas/mas.json` (Round-A tombstone + round_c3a closure fields)
- **Integration**: `mas/mas.md` (Round C3A note); `mas/mas.json` (hash refresh)

## 4. Deferred to Round C3B (NOT in C3A scope)

The M10/HIPI/FSM-tail MEDIUM/LOW tail from the post-C2 review remains:
- **HIGH**: RA-02 (weak SVA `eventually[0:N]` + BMC/k-induction unsound), RC-04 (LINK_DOWN CDC clk_sb↔clk_hipi), RC-08 (CRC9 false clean-check claim).
- **MEDIUM**: RA-01/03/04/05/07/12, RB-07 (carried note), RC-01/02/03/06/11/12/16, RD-03.
- **LOW**: RA-06/08/09/10/11, RB-08/09 (RB-08 closed in C3A; RB-09 closed), RC-05/07/09/10/13/14/15, RD-04/05/06/07/08.

## 5. Constraints honored

NO RTL · NO `.claude/**` · NO idea/ · NO synthesis · NO bb-spec-review · NO residual ledger · NO handoff open/close · NO ready-for-rtl. Frozen `rtl/gpgpu/**` + `rtl/dram/**` zero git diff. All withdrawn contracts carry `>`-quoted / `~~strikethrough~~` / `_status: provenance` markers. The formal M10 fairness proof stays an honest OBLIGATION (OI-M10-ARB-BSV-01), not proven.

## 6. Stop point

**G3 user gate.** Round C3A closed the 3 post-C2 CRITICALs (RB-01 doorbell ownership, RB-02 IRQ `hw=r`, RD-01 mas.json Round-A residual) and the RM-01 RDL-elaboration HIGH; the control-plane now has a single BRESP owner, a real completion datapath with named writers, a req/ack CDC, and an RDL that elaborates clean under the canonical tool. The M10/HIPI/FSM-tail tail (RA/RC/RD MEDIUM/LOW) remains for **Round C3B**. **`ready-for-rtl` is NOT opened.** A fresh independent recursive strict spec-review after C3B is a separate round requiring user authorization.
