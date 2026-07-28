---
title: "GPGPU Chiplets — G3 Recursive Ruthless Spec Review"
type: spec-review-report
scope: G3_MAS (recursive, all inputs)
role: ruthless
design: gpgpu_chiplets
created: 2026-07-11T15:57:33Z
reviewer: main agent (machine checks + core technical) + 4 parallel deep-review agents (FSM / fabric / M11+RDL+assertions / DFT+security+PPA+GPU)
inputs_read: 193/193 (0 missing, 0 hash-mismatch)
pass_predicate_harness: "critical==0 AND high<=2"
pass_predicate_strict: "critical==0 AND high==0"
---

# G3 Recursive Ruthless Spec Review — gpgpu_chiplets

> Read-only. No PRD/ARCH/MAS/idea/RTL/handoff modified. No auto-fix/retry. No `ready-for-rtl`.
> Severity by IMPLEMENTATION impact. "Fixable in RTL" is NOT a downgrade — unresolved at G3 = the finding stands.

## STRICT VERDICT: **NOT READY** (CRITICAL=15, HIGH≈40, MEDIUM≈10, LOW≈4)

Both predicates FAIL. Harness predicate fails (critical 15 ≫ 0). Strict gate fails. The MAS layer asserts invariants it cannot implement from the written contracts — many carry two incompatible RTL interpretations. **Do NOT open `ready-for-rtl`.** A targeted fix round is required.

---

## 1. CRITICAL findings (15)

| ID | file:line | contract violated | impact | minimal fix |
|---|---|---|---|---|
| C-01 | `mas/interfaces/axi4_1024_project.yaml:33,68,216-218` | `source_tag[3:0]` (4-bit, max 0xF) defined to carry HIPI `0x10..0x17` (needs 5 bits) | Indeterminate sideband width → two RTL readings (low-nibble collision vs opaque remap). Ripples to ALL 5 channel packed widths (109/1161/18/109/1043). | Widen `source_tag` to 5b + recompute widths everywhere; OR redefine as 1b master-class tag + forbid routing off it (attribution by 8b AXI ID only). |
| C-02 | `mas/interfaces/wide_tsv.yaml:34-127` | No write-completion / B-response channel (only cmd_tag/rdata_tag for read correlation) | M14 cannot safely produce AXI B for writes; write-error path absent; user rule "缺失write completion→CRITICAL" | Add a write-completion response field+tag (blackbox→controller) or freeze an explicit write-completion policy; add write-error channel. |
| C-03 | `mas/M03_local_system_controller/FSM.md:22-34` vs `top_level_coordination_fsm.md:96-107` | M03 system_activity has no path to `LOCKED_FAIL_STOP`; top-level §6 mandates it on security violation/drain-timeout | RTL cannot encode fail-stop; security violation stays OPERATIONAL; SVA `locked_fail_stop_only_cold_por_exit` unbindable | Add `LOCKED_FAIL_STOP` state + transitions from OPERATIONAL/DEGRADED/RECOVERY on security-violation + drain-timeout; cold-POR-only exit. |
| C-04 | `mas/M03_local_system_controller/FSM.md:22-34` | No RECOVERY drain-watchdog (only `RECOVERY→RESET` on all-busy) | Stuck drain hangs boot forever; `recovery_drain_timeout` SVA unexercisable | Add watchdog in RECOVERY → LOCKED_FAIL_STOP on timeout. |
| C-05 | `mas/M13_hipi_ctrl_cdc_bridge/FSM.md:10-32` vs `top_level_coordination_fsm.md:109-111` | Top-level §7 names M13 a reset_epoch CDC bridge; M13 FSM has NO reset_epoch/drain/epoch FSM | `cdc02_reset_drain` SVA family unimplementable for M13; reset-with-outstanding served as fresh | Add `reset_epoch_handoff` FSM mirroring M09/M12 + epoch tag on req/ack payloads. |
| C-06 | `mas/M16_jtag_tap_debug_gateway/FSM.md:33-45` | Same as C-05 for M16 (named in top-level §7); gateway FSM IDLE/REQ/RESP/DENY has no epoch/drain | JTAG txn outstanding across reset served as fresh; cdc02 family fails for M16 | Add `reset_epoch_handoff` FSM to M16; gate RESP on epoch match; add FATAL. |
| C-07 | `mas/M11_hipi_endpoint/FSM.md:19-30` | hipi_link has no illegal/unexpected-input arcs (early data Flit in non-READY; profile_mismatch; sideband_lost; lane_loss) | Two readings: silent phantom write vs implementation-defined; contradicts top-level §3 fail-closed | Add explicit `→FATAL` arcs for data-Flit-in-non-READY, profile_mismatch, sideband_lost, lane_loss>tolerance. |
| C-08 | `mas/M10_axi_mem_fabric_2m1s/{MAS,FSM}.md` | M10 has NO `reset_epoch_i` port; claims "stale-epoch=fatal" + `assert_m10_stale_response_fatal_4` but cannot detect | Stale-epoch defense unenforceable at the fabric; delegated to masters that aren't all wired | Add `m0_epoch_i/m1_epoch_i`; tag scoreboard entries with epoch; fatal+drop on mismatch. |
| C-09 | `mas/M09/MAS.md:29`, `mas/M12/MAS.md:32` + M08/M11/M10 | `reset_epoch_o[1:0]` routed ONLY to M05; never fanned back to M08/M11/M10; M11 has no epoch scoreboard | Pre-reset B/R emerging after epoch bump delivered to master with no rejection path on HIPI side | Route epoch back to source masters as `cur_epoch_i`; masters stamp+check every B/R; add M11 epoch scoreboard. |
| C-10 | `mas/M10_axi_mem_fabric_2m1s/FSM.md:31-33` | M10 TIMEOUT raises first-fault but frees no scoreboard slot; late B/R after timeout undefined + master never told txn canceled | Stale-response leak OR slot leak; master scoreboard waits forever | On timeout: poison slot + synthesize DECERR/SLVERR B(RLAST) to master; define fatal-vs-recoverable. |
| C-11 | `mas/interfaces/hipi_external_paif_flit.yaml:69-75,99` + `tasks.md:36` | 16-bit sequence declared as state reg `seq_num[15:0]` but NEVER placed in the 400-bit Flit; 11-bit tail can't hold 16b seq + 9b CRC9 | RX cannot dedup; "512<half 65536" wraparound claim unverifiable; physically inconsistent | Add `sequence` field (width 16, bit position, CRC-covered Y/N) to Flit layout; re-derive total width (≥416). |
| C-12 | `mas/M11_hipi_endpoint/{MAS,FSM,datapath}.md` + `hipi_external_paif_flit.yaml:100-105` | Side-effect rule "duplicate→cached completion" requires RX dedup/completion cache; NONE specified anywhere | SYS-053 exactly-once unenforceable; replay of completed Flit re-executes DRAM/CSR/launch | Add RX-side `completion_cache` (depth ≥512, keyed by on-wire seq); hit=return cached+suppress, miss=execute+cache. |
| C-13 | `arch_spec/REG/system_registers.rdl:86,120` | `DOORBELL.commit` and `FIRST_FAULT_CLEAR.clear` have NO `reset=` (violates the file's own header contract line 7-12) | Generatable RTL/SW can't determine power-on value; doorbell + first-fault-clear are safety-critical at reset | Add `reset=0x0;` + inert/W1C-pulse comments. |
| C-14 | `arch_spec/REG/system_registers.rdl:119-122` | "W1C authorized clear" has NO encoded gate (no lifecycle/DEBUG_POLICY predicate); grep for FIRST_FAULT_CLEAR = 0 SYS hits | Any bus master can erase first-fault evidence → defeats containment (SYS/RAS) | Encode accept predicate (e.g. `accept_when SECURITY_LIFECYCLE!=LOCKED OR DEBUG_POLICY.grant`) in RDL + M04 firewall decode. |
| C-15 | `mas/M08_gpgpu_subsystem_wrapper/MAS.md` §1 + `tasks.md` §5; `mas.json` (0 GPU signal entries) | M08-to-GPU wiring uses wildcard `gpu_raw_*` for all 45 GPU ports; ZERO of 19 `io_host_req_bits_*` fields mapped to CSR offsets | bb-rtl-coder cannot emit `gpgpu_cmd_csr_adapter.sv` without guessing the 19-field descriptor layout + CSR-to-field map → silent functional defect | Add `csr_to_host_req_field_map` block (or `mas/interfaces/gpu_host_req_descriptor.yaml`): per field {CSR offset, width, strobe, doorbell field, atomicity group}. |

## 2. HIGH findings (≈40; grouped)

**2a. Arithmetic / width (3)** — H-01 `clock_reset_crossing_matrix.yaml` CDC-03 + `axi4_1024_project.yaml depth_policy`: M12 derivation `8×16+2=130 → pow2 128` is incoherent (ceil_pow2(130)=256); two depth interpretations. — H-02 `mas/M08,M09,M10,M14,M15 MAS.md`: wildcards `s_axi_*`/`m_axi_*`/`gpu_raw_*`/`dram_wide_tsv_*` retained (violates rule 2.2 signal-level). — H-03 `wide_tsv.yaml:101-104`: `ecc_status[7:0]` = 1b/slice cannot distinguish CE vs UCE (SECDED needs ≥2b/slice: no-err/CE/UCE).

**2b. M02 clock (1)** — H-04 `clock_generation_and_test_clock_contract.md` + `M02/FSM.md:22-32`: bootstrap path under-documented — PLL/sequencer must escape the very `rst_*_n` they generate via `por_n` async + run pre-lock; sequencer fault-during-drain, alive-recover, order-blocked escalation undefined.

**2c. FSM coverage gaps (13, from FSM agent F6–F18)** — every module entering a DRAIN/WAIT state lacks a drain-timeout exit (M06/M08/M09/M10/M12/M14); missing FATAL/terminal states (M03/M06/M14/M15/M17/M18); M08 watchdog FSM table missing entirely + no duplicate-doorbell handling (breaks R-EXACTLY-ONCE); M14 ecc+thermal FSMs listed with no transition table; M14 dram_init no BIST/REPAIR fail path; M10 WLAST-stall timeout starts at wrong point (AW-accept not slave-request); M02 release sequencer fault/reset arcs.

**2d. Fabric protocol (4, from fabric agent)** — orphan W (W without AW) has no owner/action (HIGH, not silent-drop per SYS-009); DECERR source ambiguous (M04 firewall-deny only; unmapped/decode-miss undefined); RR+FP starvation asserted not proven + two arbiters (`cbb_round_robin` + `cbb_fixed_priority`) both listed with no composition; **B-1**: `firewall_decision_i[1:0]` = 3 values in 2 bits, no enum table.

**2e. M11 replay + RDL + assertions (11, from M11/RDL agent)** — A.2 replay-buffer indexing/eviction/wraparound unspecified; A.4 retry-limit "3" ambiguous (3-retries vs 3-total) + DRAIN is a sink (no exit); A.5 TC-scheduler arbitration policy unspecified (independence unprovable); A.6 three SYS files still mark replay depth "TBD-blocking@G4" (contradicts FROZEN-512) — `d2d_transport_profile.md:95,110,115` + `hipi_standard_profile_matrix.yaml:88-89`; B.3 doorbell atomicity comment-only + "rejected or deferred" two-interpretation; B.4 IRQ pad-driver equation is a comment, not encoded in generatable source; C.2/C.3/C.4 M11 assertions (retry, TC-independence, replay) are parameter-checks not mechanism-proofs, unprovable until A.1/A.2/A.5 fixed.

**2f. Evidence boundary + GPU manifest (7, from DFT/GPU agent)** — `gpu_raw_ports.yaml` `status_perf_counters` direction WRONG (io_cycle_cnt[19:0] + io_icache_invalidate are INPUTS, mislabeled "out of GPU"); manifest self-contradiction (`status: authoritative_frozen` vs "OUT OF SCOPE" for signal-level); DFT 99% target stated without inline "architecture-target, not measured" qualifier (`dft_scan_atpg_mbist_plan.yaml:42` + `dft_plan_seed.md:36`); 16:1 compression ratio stated as fact (`:64-71`); BIRA→BISR phrased as real silicon flow without fuse/NVM (`dft_plan_seed.md:51`); "IEEE 1149.1-style"/"IEEE 1838-like" labels without inline non-compliance qualifier (everywhere); "75/75 traceability" phrasing (mapping≠closure, `verif_plan_seed.md:120`).

## 3. MEDIUM findings (≈10)

- M-01 `wide_tsv.yaml:119-127` thermal[7:0] for 5 dies × 2 thresholds (85/95°C) insufficient/vague ("sub-fields").
- M-02 `wide_tsv.yaml:54-62` TSV addr 48-bit encoding not machine-verified vs `dram_stack_geometry` bijection (30-bit DPA / 64 banks / 4 layers / 32 contexts); deferred to geometry doc.
- M-03..M-08 FSM MEDIUMs F19–F24 (M05 SLVERR/DECERR+W1C survival; M04 invalid-strap 2'b11; M17 scan abort/mbist FAIL split; M18 fpp table missing+framing-error; M15 illegal-cmd/refresh-collision; M16 illegal-IR+TRST arcs).
- M-09 `ppa_budget.yaml:75-77` M09 CDC-FIFO storage mis-filed under M10 block.
- M-10 `ppa_budget.yaml:85-86` 2280-bit TSV bundle has NO PPA note (register-slice area for 2280b clk_mem boundary unbooked).
- Fabric B-2: `reset_epoch_o[1:0]` 2-bit "monotonic" wraps after 4 resets (acceptable only if drain-total, which C-09 shows it isn't).

## 4. LOW findings (≈4)

- L-01 `M14/verification.md:21` `assert_m14_bisir_reload_on_init_7` typo (BISR). L-02 fabric B-3 AW-before-W ordering across 5 independent CDC FIFOs unaddressed. L-03/L-04 PPA unknown-block honesty + M11 replay bookkeeping (no fix).

---

## 5. Input-coverage manifest

| category | expected | read | missing | hash-mismatch |
|---|---|---|---|---|
| mas.json inputs[] (idea + arch_spec) | 69 | 69 | 0 | 0 |
| mas.json outputs[] (global + 18×6 + 7 manifests + self) | 124 | 124 | 0 | 0 |
| 63 required_architecture_artifacts | 63 | 63 | 0 | 0 |
| **dedup total** | **193** | **193** | **0** | **0** |

Read ownership: core HIPI/CDC/TSV/M02/M11/interface-manifests + machine checks = main agent; 18 FSM + fabric(M09/M10/M12) + M11-deep + RDL + 18 verification.md + DFT/security/PPA + GPU.sv (`rtl/gpgpu/top/GPU.sv` verified) = 4 review agents. Any unread/missing would have been CRITICAL per policy — none.

## 6. Machine checks (all GREEN — but schema-valid ≠ semantically valid)

- idea schema OK · mas schema OK · parsed_idea schema OK
- YAML 36/36 valid · mas.json + parsed_idea JSON valid · RDL braces 166/166 (6 addrmap / 80 reg)
- `verify_mas_outputs.py` ok=true, checked=123, drift=0, missing=0 (Nix self-hash applied)
- 18 module dirs × 6 files = 108; 90/90 mandatory `status: complete`; 0 empty
- SYS-001..075 = 75 distinct, 0 missing; REQ-M##-F## = 79 distinct, 0 duplicates
- CBB signatures: all cited modules/paths/params valid (cbb_async_fifo_gray `Width/Depth/SyncStages`; cbb_req_ack_sync path)
- Interface field-sum + FIFO width/depth + TSV (1224+1056=2280) + top-pin (2583) arithmetic consistent
- Wildcard/TBD/optional/placeholder/stale scan: clean (post prior-round fixes); HIPI no-ECC decision solidified this session
- frozen `rtl/gpgpu/**` + `rtl/dram/**` unmodified

**The machine layer passes; the semantic layer (15 CRITICAL + ~40 HIGH) does not.** Schema-validity did NOT catch the FSM/protocol/width/RDL defects above — confirming "不得用schema-valid替代语义评审".

## 7. Severity summary

| severity | count | gate effect |
|---|---|---|
| CRITICAL | 15 | strict gate FAILS (must be 0) |
| HIGH | ≈40 | strict gate FAILS (must be 0); harness predicate FAILS (must be ≤2) |
| MEDIUM | ≈10 | — |
| LOW | ≈4 | — |

## 8. Top blockers (must resolve before any `ready-for-rtl`)

1. **Indeterminate widths/contracts (C-01, C-11, C-15)** — source_tag, M11 seq-on-wire, M08-GPU field map: each forces a width/contract recompute or a mapping decision; two RTL interpretations each.
2. **Unenforceable invariants (C-08, C-09, C-10, C-12)** — stale-epoch / orphan-W / timeout-late-B / dedup: the module claiming ownership lacks the ports/state to enforce; SYS-053 exactly-once cannot be guaranteed.
3. **FSM completeness (C-03..C-07 + 13 HIGH)** — 17/18 modules have incomplete FSMs; pervasive missing drain-timeout + FATAL states; M13/M16 missing mandated reset_epoch FSMs; M03 missing fail-stop.
4. **Generatable-source defects (C-13, C-14 + B.3/B.4)** — RDL reset values + authorization gate + doorbell atomicity + IRQ driver not encoded in the "sole generatable source."
5. **TSV write-completion (C-02)** — M14 cannot safely produce AXI B.

**Status: NOT READY. Awaits a directed fix round (user's decision). No residual ledger written, no handoff opened.**
