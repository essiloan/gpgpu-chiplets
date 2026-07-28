---
title: "GPGPU Chiplets — G3 Recursive Independent Spec-Review (post-C3D, ruthless/read-only)"
type: spec-review
scope: G3_post_c3d_recursive_independent
design: gpgpu_chiplets
role: ruthless
created: 2026-07-12T13:34:11Z
reviewed_state_self_hash: "ee6575b43497a97b… (on-disk == post-C3D; C3D artifact spec_fix_g3_round_c3d_pa_clock_drain_20260712-121420Z.md present)"
prior_fix_rounds_examined: [C1, C2, C3A, C3B, C3C, C3D]
inherited_conclusions: NONE (every C3D CLOSED/GREEN/107/1088/watchdog claim re-derived from scratch)
readonly: true
files_written: [this artifact only]
rtl_modified: false
claude_harness_modified: false
idea_modified: false
residual_ledger_written: false
handoff_touched: false
ready_for_rtl: NOT-OPENED
severity_summary: {critical: 0, high: 1, medium: 2, low: 2}
harness_gate: PASS      # critical==0 && high<=2  -> (0,1) PASS
strict_zero_high_gate: FAIL   # critical==0 && high==0 -> 1 HIGH => FAIL
verdict: NOT-READY-FOR-RTL
---

# G3 Recursive Independent Spec-Review — post-C3D

> Fresh independent re-audit. NO inheritance of prior C3D CLOSED / GREEN / "107 conserves the
> protocol" / "1088 safe" / "ref-domain watchdog closes M-04" conclusions. Read-only: the sole
> write is this artifact. Regardless of result, `ready-for-rtl` is NOT opened; stop at the G3
> user gate.

## 0. Scope, method, and what was actually run

On-disk state reviewed is **post-C3D** (mas.json self-hash recomputed live `ee6575b43497a97b…`
via the Nix blank-field convention → MATCH; C3D artifact
`spec_fix_g3_round_c3d_pa_clock_drain_20260712-121420Z.md` present; drain constant on disk = 1088;
M13 packed word = 107; ref-domain watchdog port present). There is **no C3E**; this review IS the
requested post-C3D pass.

Independent machine checks executed this round (not reusing any C3C/C3D script):
- `verify_mas_outputs.py` → `ok=True checked=126 drift=0 missing=0`.
- Nix self-hash recomputed from scratch (blank-self-field convention) → **MATCH** `ee6575b43497a97b…`.
- Frozen RTL: `git status --porcelain rtl/gpgpu rtl/dram` → **0 lines** (zero diff).
- YAML parse sweep over **37** manifests (`mas/interfaces/*` + `arch_spec/**/*.yaml` + `mas/*.yaml`)
  → **37/37 parse clean** (the two post-C3C Y-01 failures are fixed).
- Fresh CRC9 reviewer (dual impl: MSB-first LFSR + GF(2) long-division by `G=0x319`) over the full
  389-bit field → V1=0x000 V2=0x18C V3=0x1B1 V4=0x00D V5=0x07F, both impls agree AND match disk.
- Fresh cycle-accurate 1088-drain off-by-one model (counter-start × observe-register-stages × `>=`),
  **not** reusing the C3C/C3D script.
- Real `systemrdl-compiler 1.32.2` elaboration + per-field `we`/`hw` export (14/14 WE fields).
- M13 packed-word field-conservation audit (request AND response direction) against the CDC-04
  architecture contract and the instantiated `cbb_req_ack_sync` port list.
- Ref-domain watchdog sampling re-computation (25 MHz ref vs 500 MHz clk_sys, HEARTBEAT_DIV=64, 2FF,
  16-cycle timeout) + port/CDC-matrix/M01-OR existence trace.

Read/verified surface: **all 126 freshness-tracked outputs** machine-checked; **~45 files**
targeted-read across the finding surface (M01/M02/M05/M06/M07/M11/M13/M16 MAS+FSM+datapath+
verification+DFT+tasks, M09/M12 FSM, interfaces/axi4_lite_32 + hipi flit + profile matrix,
clock_reset_crossing_matrix, open_item_ledger, address_map, RDL, mas.json). I did **not** line-read
all ~195 spec files; findings below cite exact `file:line`.

## 1. Verdict

- **CRITICAL: 0 · HIGH: 1 · MEDIUM: 2 · LOW: 2.**
- **Harness gate (critical==0 && high≤2): PASS** (0 critical, 1 high).
- **Strict zero-HIGH gate (critical==0 && high==0): FAIL** (1 high).
- **`ready-for-rtl` NOT opened.** One HIGH finding (H-A: M13 control-plane read-data return path
  is architecturally absent) must close before a strict pass.
- Independently **confirmed-closed from the post-C3C round**: H-02 64-bit PA propagation (M11/M13/M16
  ctrl masters + M06 ingress now genuinely 64-bit; M06 is the sole narrowing boundary) — **address**
  direction is fixed; M-04 common-mode clock-loss (real `ref_clk_i`-domain watchdog upstream of the
  PLL, clockless unmaskable irq OR at M01, formally scoped ref-only) — **genuinely closed**; H-03
  drain (1088 = 1055 + 33 margin, counter/compare semantics pinned) — **independently safe**; Y-01
  YAML (37/37 parse); H-01 CRC (dual-impl reproduces); M-01 RDL (14/14 WE connectable).

## 2. HIGH finding

### H-A — M13 control-plane READ path has no return-data transport (RDATA[31:0] cannot get back to the requesting master); C3D widened the forward word but left the response a 1-bit ack
- **Severity: HIGH** (live architecture-contract ↔ module-realization contradiction; breaks every
  control-plane read — HIPI link-state poll, CSR readback, JTAG debug read; C3D's H-02 work touched
  exactly this bridge and did not address the response direction).
- **Conflicting implementations:**
  - **Architecture contract requires response transport:** `clock_reset_crossing_matrix.yaml:413`
    CDC-04 `primitive: single_outstanding_async_request_response_bridge…`; `:415`
    `preserves: [lifecycle_policy, quiescent_ingress_handover, response_correlation, sticky_event_no_loss]`.
    The control plane **does reads**: `M06…/MAS.md:31` "no outstanding AR, all B/R consumed";
    `M11…/MAS.md:32` ctrl master "32-bit WDATA/**RDATA**"; `M16…/MAS.md:35` "WDATA/**RDATA** stay
    32-bit"; `mas/interfaces/axi4_lite_32.yaml:47-48` `R_response {RDATA:32, RRESP:2}` (=34 bits).
  - **The M13 realization carries payload one way only:** `M13…/datapath.md:24-25` the sole CDC
    primitive `cbb_req_ack_sync #(DataWidth=107)` with ports
    `…req_src_i/data_src_i/…ack_src_o | …req_dst_o/data_dst_o/ack_dst_i` — a **bundled-data 4-phase
    handshake with a 107-bit FORWARD payload (`data_src_i`→`data_dst_o`) and a 1-bit ACK return
    (`ack_dst_i`→`ack_src_o`). There is no return-data port.** `M13…/tasks.md:21-24` instantiates
    exactly one such primitive (forward `data_src_i(s_axil_data_pack)` → `data_dst_o(m_axil_data_pack)`).
  - **The MAS explicitly under-sizes the return:** `M13…/MAS.md:37` "…for command direction;
    **status return 8-bit (bresp/rresp)**." 8 bits cannot hold RDATA[31:0]; and the instantiated
    primitive returns only 1 bit, so even the 8-bit status is not actually transported by the named CBB.
- **Impact:** a control-plane READ (AR issued by M11 HIPI ctrl master or M16 JTAG, decoded by M06→M07→
  M05/M08) produces RDATA[31:0] at the clk_sys side, but M13 has no mechanism to return it across
  CDC-04 to the clk_hipi (or JTAG) master. The CDC-04 `response_correlation` guarantee is unrealizable
  as built. An RTL generator cannot emit a consistent bridge: the manifest/matrix demand R-response
  transport, the instantiated primitive provides a 1-bit ack. Reads either hang (no R beat ever
  returns) or return garbage/zero. For a control plane whose job includes link-state polling and CSR
  readback, this is a functional break, not a cosmetic one.
- **Minimal fix (reviewer does NOT apply):** provision the response direction explicitly — either
  (a) add a **second** `cbb_req_ack_sync` (or a small async req/ack response mailbox) in the
  clk_sys→clk_hipi direction sized to `R_response = RDATA[31:0]+RRESP[2:0]` (≥35b) and
  `B_response = BRESP[2:0]`, with response-correlation to the single outstanding request; or
  (b) replace the single bundled-data instance with a request/response FIFO pair that carries the
  full R/B payload back. Then update `M13/MAS.md:37`, `datapath.md`, `tasks.md`, the CDC-04
  latency/width rows, and add an `assert_m13_read_response_returns_rdata` + `response_correlation`
  assertion (today M13's 10 assertions cover single-OS/epoch/sticky-event but **none** cover
  read-data return — `M13…/verification.md:14-23`).
- **Corroborating:** `M13…/MAS.md:22` master port is "AXI4-Lite master (64-bit AWADDR/ARADDR, 32-bit
  data)" — an AXI4-Lite master by definition has an R channel; the bridge must transport it. The
  DataWidth sizing note (`axi4_lite_32.yaml:53-56`) sizes the CDC "at the WIDER of request-vs-response"
  = 107 (AW_request) and lists `R_response(34)` "for completeness" — acknowledging R exists while
  sizing only the forward mailbox for it.

## 3. MEDIUM findings

### M-A — M13 107-bit packed word drops WSTRB[3:0] (replaced by WR[0]+rsv[6:0]); M05 sub-word-write protection loses byte-lane information
- **Severity: MEDIUM** (real AXI field-conservation gap; but control-plane CSR writes are
  predominantly full-word, so the practical corruption surface is narrow — still, the manifest
  documents the drop as intentional, which makes M05's rule unenforceable rather than merely unlikely
  to trigger).
- **Conflicting implementations:**
  - `mas/interfaces/axi4_lite_32.yaml:30-32` AW_request `fields: {AWADDR:64, AWPROT:3, WDATA:32,
    WR:1, rsv:7}`, and `:32` comment "the CDC packs a 1-bit WR flag + 7-bit rsv, **NOT the 4-bit
    WSTRB**"; `:33-40` provenance confirms the prior `{…WSTRB:4}=103` was **superseded** and the
    packed word "does NOT carry the 4-bit WSTRB." `M13…/datapath.md:26` same decomposition.
  - **But M05 relies on WSTRB:** `M05…/MAS.md:126` "**Write strobe respected**; sub-word writes to
    status CSRs are read-only (DECERR)." Without WSTRB transported across M13, M05 cannot distinguish
    a sub-word write from a full-word write on HIPI/JTAG-originated control accesses; it must assume
    all four lanes valid.
- **Impact:** any partial-word CSR write arriving via M11/M16 is silently promoted to full-word at
  M13 (WSTRB information destroyed at the pack boundary). M05's `sub-word → DECERR` protection is
  dead for these masters. Also `rsv[6:0]` has **no machine-frozen sub-field decomposition** anywhere
  (grep: only "rsv[6:0]" as an opaque filler) — 7 reserved bits with no contract.
- **Minimal fix:** either carry `WSTRB[3:0]` in the packed word (drop `rsv` to 3 bits: 64+3+32+1+4+3
  = 107 keeps the same width, or re-derive), OR document at M05 + M13 that control-plane writes are
  **contractually full-word only** (WSTRB tied to 4'hF) and add an ingress assertion that any
  `WSTRB != 4'hF` on the control path is DECERR'd. Today's "drop WSTRB, keep opaque rsv[6:0]" is the
  under-specified middle.

### M-B — `verify_mas_outputs` freshness gate remains hash-only; it validated 126 outputs GREEN while it cannot see field-type/width regressions (the class this review found by hand)
- **Severity: MEDIUM** (process/observability gap, not a design-semantic error — carried forward
  from post-C3C Y-01's second half; the malformed-YAML instances are fixed, but the *gate blindness*
  that let them pass GREEN is unchanged).
- **Evidence:** `verify_mas_outputs.py` returns `ok=True checked=126 drift=0 missing=0` purely by
  sha256-comparing each tracked output to its recorded hash. It never parses YAML, never elaborates
  RDL, never checks packed-width arithmetic or field conservation. The H-A read-path gap and the
  M-A WSTRB drop both sit inside freshness-tracked files (`axi4_lite_32.yaml`,
  `M13…/{MAS,datapath}.md`) and are **fully GREEN** on the freshness gate.
- **Impact:** "machine-green" continues to give false assurance for exactly the semantic class that
  matters at G3 (protocol conservation, width arithmetic). This is the directive's "机器绿色不得覆盖
  语义缺陷" made concrete for a second consecutive round.
- **Minimal fix (process, not a spec edit):** add a parse+schema+packed-width step to the freshness
  gate (YAML safe_load all manifests; assert each `per_channel_packed_width.*.field_sum` equals the
  sum of its `fields`; assert declared DataWidth == the sized channel). Reviewer does not modify
  `.claude/**`; recorded as a finding only.

## 4. LOW findings

- **L-A — CDC-04 `area_delta_vs_prior: none` is now stale.** `clock_reset_crossing_matrix.yaml:429`
  still records `area_delta_vs_prior: none` for CDC-04, but C3D widened the M13 packed word from the
  withdrawn 73 to **107** (+34 bits of bundled-data hold registers on the source side, ×… per the
  1-entry mailbox). The area delta is small but non-zero and is mis-recorded as "none." Fix: update
  the CDC-04 `area_delta_vs_prior` to reflect the 73→107 widening (and, if H-A is fixed, the added
  response mailbox). Informational for PPA bookkeeping.
- **L-B — M13 `reset_epoch_o[1:0]` legacy 2-bit port coexists with 16-bit `current_epoch_*_i`.**
  `M13…/MAS.md:26` keeps a 2-bit `reset_epoch_o` "superseded by 16-bit current_epoch_*_i for handoff —
  kept for back-compat telemetry." Not a defect (explicitly telemetry-only, the handoff uses the
  16-bit sidecar), but a reader could wire the stale 2-bit port into epoch logic. Recommend an
  explicit "telemetry-only, MUST NOT drive handoff" assertion or a comment in tasks.md. Informational.

## 5. Independently confirmed-CLOSED this round (no inheritance)

- **H-02 64-bit PA propagation (address direction) — CLOSED.** M11 ctrl master (`MAS.md:32`), M16
  (`MAS.md:24,35` zero-extend `{32'h0,addr[31:0]}`), M13 (`MAS.md:21-22`, `datapath.md:26`) all now
  carry genuine 64-bit AWADDR/ARADDR; M06 ingress ports `hipi_axil_m_*`/`jtag_axil_m_*` are 64-bit
  (`M06…/MAS.md:6-7`), egress `fabric_axil_s_*` is 32-bit (`:8`), and M06 is the SOLE narrowing
  boundary with `pa[63:32]==0` + aperture qualification before narrowing (`:35-43`,
  `assert_m06_pa_hi_zero_qualified`). Topology confirmed **parallel** (M11→M13→M06 and M16→M06), NOT
  a serial M13→M16→M06. The post-C3C H-02 (address) defect is genuinely fixed. *(The response
  direction is a separate, still-open gap — see H-A.)*
- **M-04 common-mode clock-loss — CLOSED (real fix).** `M02…/MAS.md:47` real port
  `common_clock_loss_fatal_ref_o` (out, 1, **ref_clk_i** domain, cold-POR-clear); FSM WD_DISARMED/
  WD_ARMED/WD_FATAL (`FSM.md:100-123`) runs on `ref_clk_i` (25 MHz, upstream of the PLL) — the only
  truly-always-on net; fires on 16 ref-cycle heartbeat stall OR locked-drop-while-armed; clockless
  UNMASKABLE OR into the top `irq` pad at M01 (`M01…/FSM.md:19`, `datapath.md:28`,
  `assert_m01_irq_common_clock_loss_clockless_7`, no new pad, does not create a pad→pad combinational
  path); 2FF back to clk_sys for M05 on recovery; documented in the CDC matrix
  (`clock_reset_crossing_matrix.yaml:607-617`), scan-accessible (`M02…/DFT.md:14,20`), formally
  scoped ref-only (`assert_m02_common_loss_ref_domain_only_21`). **Sampling re-checked:** heartbeat
  holds 64 clk_sys (128 ns ≈ 3.2 ref cycles); 2FF catches a toggle in ~1.5 ref cycles; watchdog
  fires at 16 ref cycles (640 ns) → ~4× margin, no false fire, no alias. ref_clk self-failure is
  correctly scoped as an external/pad contract (`OI-CLK-001`, `open_item_ledger.yaml:66-74`) and
  `ras_fault_containment.md:36`, not falsely claimed on-chip-detectable. My post-C3C M-04 HIGH is
  genuinely closed.
- **H-03 drain=1088 — independently SAFE.** Fresh off-by-one model (counter-start {0,1} ×
  observe-register {0,1,2} stages, `>=` compare): worst-case counter at legitimate completion = 1058
  < 1088 (margin ≥30 every probe). Derivation on disk `1024 + 23 + 4 + 4 = 1055 modeled + 33
  implementation margin = 1088` with counter/compare semantics **pinned** (counter-from-0,
  drain_empty-evaluated-before-compare, `>=`) at `M09…/FSM.md:59-73,89,101,108` and mirrored M12.
  mas.json carries active `DrainTimeoutCycles:1088` (`:376`) with 1860/1032/1056 correctly tombstoned
  in `_withdrawn_*` keys. My post-C3C H-03 (unpinned 1-cycle margin) is closed.
- **Y-01 YAML — CLOSED.** 37/37 manifests parse clean (the C3C `hipi_external_paif_flit.yaml:301`
  mis-indent and `hipi_standard_profile_matrix.yaml:103` unquoted-colon are both fixed). *(Gate
  blindness that let them pass persists — see M-B.)*
- **H-01 CRC9 — CLOSED (reproduced).** Dual impl (MSB-first LFSR; GF(2) long division by G=0x319)
  over the 389-bit field agree and match on-disk V1=0x000/V2=0x18C/V3=0x1B1/V4=0x00D/V5=0x07F; active
  citations carry only the new set; withdrawn 0x03B/0x1D3/0x107/0x167 only in tombstones.
- **M-01 RDL — CLOSED.** `systemrdl-compiler 1.32.2` elaborates zero-error; all 14 `we=True` fields
  have `hw=w` (BUFFER_OWNERSHIP `hw=rw`) → connectable write-enable + implicit next-value input.
- **Machine layer:** freshness `ok=True/126/0/0`; Nix self-hash reproducible `ee6575b43497a97b…`;
  frozen RTL zero diff; no active leaked stale drain values (1860/7428/1032/1056 only in
  withdrawal/provenance context); no active 73/103/75 DataWidth outside tombstones.

## 6. Gate computation

| Gate | Predicate | Counts | Result |
|---|---|---|---|
| Harness | `critical==0 && high<=2` | 0 crit, 1 high | **PASS** |
| Strict zero-HIGH | `critical==0 && high==0` | 0 crit, 1 high | **FAIL** |

Per standing policy `ready-for-rtl` requires the **strict** gate **plus** explicit user
authorization. Strict FAILs (1 HIGH), so RTL is not authorized regardless.

## 7. Constraints honored

Read-only. Only this artifact written. No RTL / `.claude/**` / `idea/` modification; no synthesis;
no residual ledger; no handoff opened or closed; **`ready-for-rtl` NOT opened**. Frozen `rtl/gpgpu/**`
+ `rtl/dram/**` verified zero git diff. All analysis scripts confined to `/tmp`. No prior conclusion
inherited — every C3D closure above was re-derived (CRC reproduced, RDL re-elaborated, drain
re-modeled, self-hash recomputed, YAML re-parsed, watchdog sampling re-computed, M13 field
conservation audited against the instantiated primitive).

## 8. Stop point

**G3 user gate.** Post-C3D strict result: **CRITICAL 0 / HIGH 1 / MEDIUM 2 / LOW 2** — harness gate
PASS, strict zero-HIGH gate **FAIL**. The single HIGH finding (H-A: M13 control-plane read-data
return path is architecturally absent — C3D widened the forward packed word to 107 for the H-02
address fix but the CDC-04 bridge still returns only a 1-bit ack, so RDATA[31:0] cannot get back to
the HIPI/JTAG masters that issue control-plane reads) blocks a strict pass. Recommended next step is
a **directed fix round C3E** scoped to H-A (with M-A WSTRB/rsv conservation and M-B freshness-gate
parse-step folded in), then a further independent strict re-review. Awaiting your decision — no round
is auto-started, and `ready-for-rtl` stays closed.
