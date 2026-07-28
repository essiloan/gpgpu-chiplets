# G3 Directed Fix Round C3C — Semantic Closure (post-C3B review)

- **Design:** gpgpu_chiplets
- **Stamp (UTC):** 20260712-093500Z
- **Scope:** close the post-C3B independent recursive review's 3 HIGH + 4 MEDIUM + 3 LOW ONLY. No RTL, no `.claude/**`, no `idea/**`, no synthesis, no bb-spec-review, no residual, no handoff. ready-for-rtl remains CLOSED (stop at G3 user gate).
- **Method:** main-agent deterministic computation + adjudication → 4 parallel bba-architect domains over disjoint file ownership → main-agent integration + verification + hash refresh.

---

## 0. Machine verification (all re-run by main agent)

| Check | Method | Result |
|---|---|---|
| CRC dual-impl | bitwise LFSR + GF(2) polynomial long division | **AGREE** on V1..V5 |
| CRC regenerated vectors | independent (not copied) | V1=0x000 V2=0x18C V3=0x1B1 V4=0x00D V5=0x07F |
| RDL elaborate | systemrdl-compiler 1.32.2 | **zero-error, 88 fields** |
| RDL we-audit | property walk | **14/14 target fields we!=False**; RESULT_BYTES we=False; total we!=False = 14 |
| addr alias enum | 10-case decode model | **10/10 pass** |
| drain worst-case | 24-slot same-cycle-timeout sim | last terminal **1055 ≤ 1056** (1-cyc margin) |
| freshness | verify_mas_outputs.py | **ok=True checked=126 drift=0 missing=0** |
| Nix self-hash | independent recompute | **MATCH** `0e96566790907dad…` |
| frozen RTL | git status rtl/gpgpu rtl/dram | **zero diff** |
| handoff | tail handoff_log | ready-for-rtl **CLOSED** |

---

## 1. HIGH closures

### H-01 — CRC9 golden vectors (candidate-CRITICAL) → CLOSED
- **Root cause found:** the numeric mask `0x119` expands to **x^9+x^8+x^4+x^3+1** (taps at bits 8,4,3,0), NOT the prose gloss "x^9+x^4+x^3+1" (which is numeric `0x019` and produces different vectors). The C2/C3B golden vectors (0x03B/0x1D3/0x107/0x167) matched neither and were never reproducible.
- **Resolution:** numeric mask `0x119` frozen authoritative. New deterministic **reference generator** `arch_spec/SYS/hipi_crc9_reference_generator.md` records: the MSB-first LFSR update equation (`msb=crc[8]; crc=(crc<<1)&0x1FF; if(msb^b) crc^=0x119;`), the equivalent GF(2) long-division form (remainder of msg·x^9 mod G, G=0x319), the exact 389-bit input ordering (header[4:0]||seq[15:0]||payload[367:0]), and the result placement in tail[8:0].
- **Two independent implementations** (bitwise LFSR + polynomial long division) built by the main agent **AGREE** and regenerate: **V1=0x000, V2=0x18C, V3=0x1B1, V4=0x00D, V5=0x07F**.
- All 7 CRC touch-points (TX/RX/YAML/FSM/verification/tasks/datapath) now cite the single generator doc; old vectors survive only in `>`-quoted withdrawn tombstones; `assert_m11_crc9_golden_vectors_match_generator` binds the table to the generator.
- **Residual OI:** none. The generator is the single source; RTL implements it directly.

### H-02 — control-plane address under-decode / aliasing → CLOSED
- Frozen full-decode contract implemented: **(1)** `pa[63:32]==0` guard at **M06 ingress** (else DECERR+first-fault, no silent 32-bit truncation; new `pa_hi_violation_o`); **(2)** M07 **defensive** `addr[31:16]==0x4000` prefix qualify; **(3)** window select by `addr[15:12]` (0x0→M05 id, 0x1→M08 launch, 0x2/3/4→M05, else/prefix-mismatch→M07-local DECERR); **(4)** within-window unimplemented offset → owning-slave DECERR; **(5)** AW latched + correlated with independent W.
- 10/10 alias cases enumerated as assertions + directed test `m07_h02_alias_enumeration`: 0x40000000→M05, 0x40001000→M08, 0x40002000/3000/4000→M05, 0x40005000→unmapped-DECERR, 0x00001000/0x40011000/0xDEAD1000→prefix-DECERR, 0x1_40001000→pa_hi-DECERR.
- Assertions: `assert_m07_full_prefix_qualified`, `assert_m07_upper_pa_zero_or_decerr`, `assert_m07_no_alias_single_owner`, `assert_m07_aw_latched_indep_w`, `assert_m06_pa_hi_zero_qualified`.
- Old "addr[15:12] only" / "addr[31:24]" wordings retained only as `>`-quoted provenance.

### H-03 — M09/M12 drain bound omitted serial B/R egress → CLOSED
- Re-frozen **1056 cycles** (M09 == M12): `1024 (single-slot lifetime, parallel) + 23 (RESPONSE_EGRESS_SERIALIZATION = OS_BUDGET-1, serial B/R terminal egress) + 4 (channel contention) + 4 (CDC) = 1055 → 1056`.
- 24-slot same-cycle-timeout model confirms the last synthetic terminal is observed ~1055 < 1056, so a legitimate full-scoreboard drain no longer spuriously trips EPOCH_FATAL. Requirement added: B/R drain in parallel across channels but each channel retires ≤1/cycle; return FIFO holds each master's max outstanding and stays ready-to-accept throughout DRAIN.
- Assertions renamed `_1032`→`_1056`; directed test `m09/m12_drain_24slot_same_cycle_timeout` added. 1032/1860/7428 tombstoned in FSM + mas.json.

---

## 2. MEDIUM closures

- **M-01 RDL generatability** — 14 strobe-latched/sticky/fsm `completion_fault` fields (COMPLETION_VALID/SEQUENCE/CODE, INST_CNT_0/1, CYCLE_CNT, BUFFER_OWNERSHIP, FIRST_FAULT_VALID/SEQ/CODE/REQID/ADDR_LO/ADDR_HI/SYNDROME) gained a standard-SystemRDL `we` property (generatable write-enable/next-value). The other 74 fields correctly keep we=False (16 identity constants, 55 live-combinational, COMPLETION_ACK sw-strobe, RESULT_BYTES host-managed). RDL still elaborates zero-error; main-agent audit confirms exactly 14 fields with we!=False.
- **M-02 M06 duplicate port** — the duplicate `owner_o[1:0]` (2-bit) row removed; sole `owner_o[2:0]` (3-bit) port with inline legacy-encoding + fatal-mirror note.
- **M-03 mailbox** — launch_accept reclassified **clk_sys same-domain** M08→M05 event (no 2FF); only the completion event uses the clk_gpgpu→clk_sys req/ack mailbox. Second-event contract frozen (≤1 un-ACKed event per class, payload hold-until-ack, no busy-overwrite, enforced by BUFFER_OWNERSHIP single-launch-in-flight) + assertions `assert_m05_mailbox_no_second_req_before_ack`, `assert_m05_mailbox_payload_hold_until_ack`, `assert_m08_single_launch_in_flight`.
- **M-04 M02 clock-dead** — M02 no longer claims a truly-dead clock domain self-latches its local terminal; the truly-dead sub-case is explicitly backstopped by the M03 C-04 heartbeat watchdog in the always-on monitor domain (`assert_m03_c04_heartbeat_timeout_to_locked_fail_stop`; C-04 clock source confirmed always-on = clk_sys). order_blocked/fault_during_drain remain locally-latched (clock-alive-by-construction).

---

## 3. LOW closures

- **L-01** — RESULT_BYTES annotated as host-managed pre-set metadata (buffer size), NOT device-produced, in both `system_registers.rdl` and `host_runtime_abi.md` (device never writes it; host reads back its own value).
- **L-02** — new `arch_spec/SYS/control_plane_timeout_constants.md` frozen index of every control-plane watchdog/timeout with owning module (M06=64, M07=256, M10=1024/256, M08 watchdog set, M02=64/3, M11=8192 clk_hipi, M09/M12=1056, M15 tRFC=32 placeholder).
- **L-03** — HIPI verification/datapath "residue" reworded to "CRC value" (surviving only in the "residue-after-append" negation clauses that state no such property is claimed).

---

## 4. Files touched

**Domain A (HIPI CRC):** created `arch_spec/SYS/hipi_crc9_reference_generator.md`; edited `mas/M11_hipi_endpoint/{FSM,tasks,verification,datapath}.md`, `mas/interfaces/hipi_external_paif_flit.yaml`.
**Domain B (control decode):** `mas/M07_axil_ctrl_fabric_1m2s/{MAS,datapath,FSM,verification,tasks}.md`, `mas/M06_ctrl_ingress_mux/{MAS,verification}.md`, `arch_spec/ID/address_map.yaml`.
**Domain C (drain):** `mas/M09_gpgpu_mem_cdc_bridge/{FSM,MAS,datapath,verification,DFT,tasks}.md`, `mas/M12_hipi_mem_cdc_bridge/{FSM,MAS,datapath,verification,DFT,tasks}.md`.
**Domain D (RDL/mailbox/M02/ABI):** `arch_spec/REG/system_registers.rdl`, `mas/M05_system_csr/{MAS,FSM}.md`, `mas/M08_gpgpu_subsystem_wrapper/MAS.md`, `mas/M02_clock_reset_manager/FSM.md`, `mas/M03_local_system_controller/{FSM,verification}.md`, created `arch_spec/SYS/control_plane_timeout_constants.md`, `arch_spec/SYS/host_runtime_abi.md`.
**Main agent:** `mas/mas.json` (drain 1056 + 2 new arch_spec outputs + C3C closure metadata + Nix self-hash `0e96566790907dad…`), `mas/mas.md` (Round C3C note).

---

## 5. Constraints honored

No RTL · no `.claude/**` · no `idea/**` · no synthesis · no bb-spec-review · no residual ledger · no handoff open/close · frozen `rtl/gpgpu/**` + `rtl/dram/**` zero git diff · Python via BB_CAD_PYTHON · mas.json Nix self-hash convention · withdrawn contracts isolated in `>`-quoted/tombstone containers (never silently deleted).

---

## 6. Verdict & next step

All 3 HIGH + 4 MEDIUM + 3 LOW from the post-C3B independent review are closed with machine evidence. Machine layer GREEN. **ready-for-rtl remains CLOSED.**

Per the spec-review iteration policy, the natural next step is a **fresh independent recursive strict spec-review** (a separate round requiring explicit user authorization) — I am NOT auto-starting it. Only after that review passes strict (CRITICAL==0 && HIGH==0) and you separately authorize the handoff should `ready-for-rtl` open. Stopped at G3 user gate.
