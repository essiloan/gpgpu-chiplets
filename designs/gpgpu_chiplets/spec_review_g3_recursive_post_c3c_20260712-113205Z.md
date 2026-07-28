---
title: "GPGPU Chiplets — G3 Recursive Independent Spec-Review (post-C3C, ruthless/read-only)"
type: spec-review
scope: G3_post_c3c_recursive_independent
design: gpgpu_chiplets
role: ruthless
created: 2026-07-12T11:32:05Z
reviewed_state_self_hash: "0e96566790907dad2230…  (on-disk == post-C3C; no C3D exists)"
prior_fix_rounds_examined: [C1, C2, C3A, C3B, C3C]
inherited_conclusions: NONE (every CLOSED/GREEN/1056-safe/two-impl-agree claim re-derived from scratch)
readonly: true
files_written: [this artifact only]
rtl_modified: false
claude_harness_modified: false
idea_modified: false
residual_ledger_written: false
handoff_touched: false
ready_for_rtl: NOT-OPENED
severity_summary: {critical: 0, high: 2, medium: 2, low: 3}
harness_gate: PASS      # critical==0 && high<=2  -> (0,2) PASS
strict_zero_high_gate: FAIL   # critical==0 && high==0 -> 2 HIGH => FAIL
verdict: NOT-READY-FOR-RTL
---

# G3 Recursive Independent Spec-Review — post-C3C

> Fresh independent re-audit. NO inheritance of prior CLOSED/GREEN/"two implementations agree"/
> "1056 safe"/"10/10" conclusions. Read-only: the sole write is this artifact. Regardless of
> result, `ready-for-rtl` is NOT opened; stop at the G3 user gate.

## 0. Scope, method, and what was actually run

On-disk state reviewed is **post-C3C** (Nix self-hash `0e96566790907dad…`, C3C artifact
`spec_fix_g3_round_c3c_semantic_closure_20260712-093500Z.md` present, drain constant on disk = 1056,
CRC golden set on disk = 0x000/0x18C/0x1B1/0x00D/0x07F). There is **no C3D**; this review IS the
requested post-C3C pass.

Independent machine checks executed (not reusing any C3C/C3B script):
- `verify_mas_outputs.py` → `ok=True checked=126 drift=0 missing=0`.
- Nix self-hash recomputed from scratch (blank-self-field convention) → **MATCH** `0e96566790907dad…`.
- Frozen RTL: `git status --porcelain rtl/gpgpu rtl/dram` → **0 lines** (zero diff).
- Handoff log tail → last action `close` (`ready-for-rtl` NOT open).
- Fresh CRC9 reviewer (`/tmp/rev_crc.py`): bitwise MSB-first LFSR **and** GF(2) long-division by
  `G=0x319`, both over the full 389-bit field, generated independently.
- Fresh cycle-accurate drain model (`/tmp/rev_drain.py`), 24-slot, no reuse of C3C script.
- Real `systemrdl-compiler 1.32.2` elaboration (`/tmp/rev_rdl.py`) + per-field `we`/`hw` export.
- YAML/JSON parse sweep over all 8 interface manifests + all `arch_spec/**/*.yaml` + `mas.json`.
- OI-ledger RTL-affecting scan; active-vs-tombstone stale-value scan; REQ-id tally per module.

Read/verified surface: **all 126 freshness-tracked outputs** machine-checked; **~40 files**
targeted-read across the finding surface (M02/M03/M05/M06/M07/M11/M13/M16 MAS+FSM, M09/M12 FSM,
interfaces/*.yaml, address_map, open_item_ledger, ppa_budget, RDL). I did **not** line-read all
195 spec files; findings below cite exact `file:line`.

## 1. Verdict

- **CRITICAL: 0 · HIGH: 2 · MEDIUM: 2 · LOW: 3.**
- **Harness gate (critical==0 && high≤2): PASS** (0 critical, 2 high).
- **Strict zero-HIGH gate (critical==0 && high==0): FAIL** (2 high).
- **`ready-for-rtl` NOT opened.** Two HIGH findings (H-02 control-plane address-width propagation,
  M-04 common-mode clock-loss observability) must close before a strict pass.
- Independently **confirmed-closed**: H-01 CRC9 (both impls reproduce the on-disk vectors), M-01 RDL
  `we`-field generatability (14/14 have connectable next-value + source), scoreboard=28b, drain
  constant synced to 1056 in FSM+mas.json, active-vs-tombstone clean, freshness/self-hash
  reproducible, frozen RTL zero-diff.

## 2. HIGH findings

### H-02 — control-plane 64-bit PA guard NOT propagated to the 32-bit ingress ports/CDC it depends on
- **Severity: HIGH** (live machine-readable-manifest ↔ module-contract contradiction; blocks
  unambiguous RTL port width; C3C claimed this area closed).
- **Conflicting implementations:**
  - `mas/interfaces/axi4_lite_32.yaml:17` `addr_width_bits: 64`; `:31` `AWADDR: 64`; `:53/:67`
    `awaddr/araddr width_bits: 64`. `arch_spec/ID/address_map.yaml:9` `system_physical_address_width_bits: 64`.
    `mas/M06_ctrl_ingress_mux/MAS.md:36,43` C3C guard `pa[63:32]==0 else DECERR`, `SYS_PA_WIDTH=64`.
  - **But every actual control-path port is declared 32-bit:** `M11_hipi_endpoint/MAS.md:32`
    "AXI-Lite master (32-bit)"; `M13_hipi_ctrl_cdc_bridge/MAS.md:21` "AXI-Lite slave (32-bit addr)";
    `M13…/MAS.md:37` CDC packed word `DataWidth=73 (addr[31:0]+prot[2:0]+data[31:0]+wr+rsv)` — carries
    **only `addr[31:0]`**; `M16_jtag_tap_debug_gateway/MAS.md:24` "AXI-Lite master (32-bit)";
    `M07_axil_ctrl_fabric_1m2s/MAS.md:45` "master bundle (32-bit addr, 32-bit data)";
    `M05_system_csr/MAS.md:21` `s_aw_addr_i[31:0]`.
  - `M06` has **no** 64-bit ingress port anywhere (`grep awaddr[63]|araddr[63]|addr[63:0]` in
    `M06/MAS.md`+`datapath.md` = 0 hits).
- **Impact:** The C3C `pa[63:32]==0` firewall is architecturally motivated (reject control accesses
  outside low-4 GiB) but **structurally unsupported**: the masters that feed M06 (M11 ctrl, M13, M16)
  are 32-bit, and M13's CDC packed word can only transport `addr[31:0]`. An RTL generator cannot emit
  a consistent width — if it honors the manifest (64-bit AWADDR) the M13 73-bit CDC word truncates
  `pa[63:32]`; if it honors the module tables (32-bit) the M06 `pa[63:32]` reference is unbindable
  (constant-zero dead logic). Either way the "no silent truncation" closure is not actually realized.
- **Minimal fix (reviewer does NOT apply):** pick ONE and propagate consistently — either (a) make
  the control path genuinely 64-bit: AWADDR/ARADDR=64 on M11 ctrl master, M13 (widen the 73-bit CDC
  word to carry `addr[63:32]`), M16, M07 master port; or (b) keep the ingress 32-bit, demote the M06
  guard to a documented 32-bit-only aperture check, and record the "64-bit system PA reachable at
  control ingress" question as an OI. Today's mix of (a)-manifest + (b)-modules is the defect.
- **Corroborating:** see L-01 — M13's own `DataWidth=73` arithmetic is built around a 32-bit addr
  (a 64-bit addr would need ≥107 bits), evidence the CDC bridge was designed 32-bit.

### M-04 — common-mode PLL / clk_sys clock-loss is unobservable on-chip; C3C closure overclaims and no OI captures it
- **Severity: HIGH** (a whole failure class has no fail-stop path and is presented as closed;
  directive item 6 explicitly required flagging clk_sys self-monitoring failure).
- **Conflicting implementations:**
  - `M02_clock_reset_manager/MAS.md:13,58`: a **single** `gpgpu_pll_wrapper` (one shared PLL/VCO +
    4 dividers) produces **all four** roots incl. `clk_sys`. `datapath.md:29` `ref_clk_i →
    gpgpu_pll_wrapper → 4 roots`.
  - `M03_local_system_controller/FSM.md:85-92,98` (C3C M-04): the C-04 heartbeat/drain watchdog and
    the M02 alive monitors run on **`clk_sys`**, asserted "ALWAYS-ON monitor domain … keeps counting
    even when a monitored domain's clock is TRULY dead," and `:100` "This is the SOLE closure for the
    truly-clock-dead sub-case."
- **The gap:** `clk_sys` is always-on only **relative to the per-domain roots** (clk_gpgpu/hipi/mem).
  It is itself a divider output of the **same shared VCO/PLL**. A common-mode PLL/VCO failure (loss of
  lock, VCO stop, supply/bias fault) kills `clk_sys` **and** the C-04 watchdog **and** the alive
  monitors together. No monitor runs on the only truly-always-on net (`ref_clk_i`, 25 MHz):
  `M02/MAS.md:43` puts `locked_i_from_pll` in the `ref_clk_i` domain but it feeds the **boot** release
  sequencer, not a runtime heartbeat. C3C's §4.1 backstop only covers a **per-domain** clock dying
  while clk_sys survives; it neither covers nor discloses clk_sys's own shared-PLL death.
- **Impact:** total clock loss → silent hang: LOCKED_FAIL_STOP cannot be entered (no clock to
  transition on), no first-fault emitted. For a part whose whole RAS story is first-fault +
  fail-stop, an unacknowledged total-clock-loss blind spot is a real safety-observability hole, and
  it is currently labeled "closed / sole closure."
- **Minimal fix:** add a `ref_clk_i`-domain liveness check on `clk_sys` (independent watchdog in the
  25 MHz domain), **or** explicitly scope C3C §4.1's "truly-clock-dead" to *per-domain* death and
  record an OI assigning total-PLL/clk_sys-loss detection to an external/system watchdog. The overclaim
  ("SOLE closure for the truly-clock-dead sub-case") must be narrowed either way.

## 3. MEDIUM findings

### H-03 — M09/M12 drain bound = 1056 has only a 1-cycle worst-case margin, not pinned by counter-start / compare-edge semantics
- **Severity: MEDIUM** (natural implementation is safe; a plausible alternate implementation
  spuriously FATALs a legitimate max-load drain — directive item 4 explicitly required checking the
  off-by-one and that the 1-cycle margin not rest on prose alone).
- **On disk (correct value confirmed):** `M09…/FSM.md:84,96` and `M12…/FSM.md` both
  `*_DRAIN_TIMEOUT_CYCLES = 1056`, derivation `1024 + 23 + 4 + 4 = 1055 → 1056`; `mas.json`
  `g3_round_c3c…DrainTimeoutCycles=1056` (1032/1860/7428 correctly tombstoned).
- **Independent model (`/tmp/rev_drain.py`):** worst case (24 same-direction terminals, each armed at
  the single-slot-lifetime edge, one channel retiring ≤1/cyc): last terminal emitted at
  `1024+23=1047`, observed drain-empty at `1047+4(contention)+4(CDC)=1055`; counter running from 0
  reaches 1055 at that cycle → **completes with margin = 1** vs the 1056 threshold. Probes show the
  margin **vanishes** (spurious EPOCH_FATAL) if the counter starts at 1, **or** if one extra register
  stage sits on the drain-empty observation, **or** if the compare is `>=1056` evaluated before the
  final terminal's state update.
- **Impact:** the re-derivation is arithmetically sound but the spec does not pin (a) counter
  initial value = 0, (b) drain-empty observed combinationally **before** the `==1056` compare in the
  same cycle, (c) `==` vs `>=`. FSM §4/§2.2 assert the margin in prose ("rounded up to a clean frozen
  constant") without these constraints — exactly the "1-cycle margin merely textually asserted" the
  directive warned against.
- **Minimal fix:** state in M09/M12 FSM that `epoch_drain_count_q` starts at 0, the drain-empty
  predicate is evaluated in the same cycle **before** the terminal compare, and the compare is `==`
  at 1056 (or, for unambiguous slack, bump to 1057). No value change needed if semantics are pinned.

### Y-01 — two machine-readable YAML manifests fail to parse; the freshness gate is hash-only and blind to it
- **Severity: MEDIUM** (authoritative *machine-readable* mirrors don't load; the authoritative prose
  in M11 MAS/FSM is intact, so no design-semantic loss — but the machine-contract guarantee and the
  green freshness light are compromised).
- **Evidence (independent `yaml.safe_load`):**
  - `mas/interfaces/hipi_external_paif_flit.yaml:301` → `expected <block end>, but found '?'`:
    `total_ack_lag_guard: 16` (6-space indent) is mis-indented relative to the
    `ack_lag_guard_decomposition_rc01…` block-sequence inserted at `:281-300` (list items at 7-space).
    The RC-01 decomposition edit broke the mapping structure.
  - `arch_spec/SYS/hipi_standard_profile_matrix.yaml:103` → `mapping values are not allowed here`:
    `scheduler_priority: round-robin (below TC_RAS; RC-16 FROZEN 2026-07-12: NOT strict-highest…)` —
    the unquoted scalar contains `2026-07-12:` (colon-space), which YAML parses as a nested mapping.
    The RC-16 annotation was added without quoting.
- **Both files are referenced in `mas.json` outputs** (`:2003`, `:1375`) as tracked artifacts, yet
  `verify_mas_outputs` returns `ok=True` — because it **only sha256-compares**, never parses. So a
  malformed machine-readable contract passes the gate. This is the directive's "machine-green cannot
  cover semantic failure" made concrete.
- **Impact:** any downstream tool that loads these YAMLs (interface/profile consumers, future
  schema-validation) fails; the "machine-readable" guarantee is hollow for these two files. RTL/verif
  authored from M11 MAS prose is unaffected.
- **Minimal fix:** quote the RC-16 scalar in `hipi_standard_profile_matrix.yaml:103`; re-indent
  `total_ack_lag_guard` (and re-check the surrounding block) in `hipi_external_paif_flit.yaml:301`.
  Separately, consider adding a parse step to the freshness gate (process note, not a spec edit).

## 4. LOW findings

- **L-01 — `M13_hipi_ctrl_cdc_bridge/MAS.md:37`:** `DataWidth = 73 (addr[31:0]+prot[2:0]+data[31:0]+
  wr[0]+rsv[6:0])` sums to **75** (32+3+32+1+7), not 73. Off-by-2 bookkeeping error in the packed CDC
  word. (Also corroborates H-02: the packed word is sized for a 32-bit addr; a 64-bit addr would need
  ≥107 bits.) Fix: correct the constant or the `rsv` width.
- **L-02 — stale artifact:** `spec_fix_g3_round_c3b_m10_hipi_tail_…md:53` still lists the CRC golden
  set as `V2=0x03B,V3=0x1D3,V4=0x107,V5=0x167` (the values C3C **withdrew**). The C3B report is a
  historical record and is superseded by C3C on disk (live spec correctly uses 0x18C/0x1B1/0x00D/0x07F),
  so this is not a live-contact violation — but a reader mining artifacts could be misled. Informational.
- **L-03 — informational:** `arch_spec/ID/address_map.yaml:9-10` `system_physical_address_width_bits:64`
  vs `gpgpu_device_physical_address_width_bits:32` is intentional and internally fine; noted only
  because H-02's guard rationale (reject `pa[63:32]!=0` at control ingress) rests on the 64-bit system
  PA being reachable at ingress — which the 32-bit ingress ports contradict (see H-02).

## 5. Independently confirmed-CLOSED (no inheritance)

- **H-01 CRC9 — CLOSED (reproduced).** Two from-scratch impls (MSB-first LFSR; GF(2) long division by
  `G=0x319`) over the full 389-bit field agree with each other **and** with the on-disk vectors:
  V1=0x000, V2=0x18C, V3=0x1B1, V4=0x00D, V5=0x07F (`/tmp/rev_crc.py`). Poly mask `0x119`, taps
  8/4/3/0, full generator `0x319`, field order `header[4:0]+seq[15:0]+payload[367:0]` MSB-first,
  init=0/RefIn=F/RefOut=F/XorOut=0, tail[8:0] placement — all as
  `arch_spec/SYS/hipi_crc9_reference_generator.md:20-53`. Active citations across M11
  FSM/tasks/verification + flit yaml carry only the new set; withdrawn 0x03B/0x1D3/0x107/0x167 appear
  **only** in the `>`-quoted tombstone (`:104-115`). Caveat noted: the authority is a non-executable
  Markdown generator; it is self-consistent and independently reproduced here, but there is no
  in-repo executable golden — acceptable for spec sign-off, worth an RTL-stage bring-up vector.
- **M-01 RDL `we` fields — CLOSED (generatable, not merely elaborable).** `systemrdl-compiler 1.32.2`
  elaborates zero-error; all **14** `we=True` fields have `hw=w` (BUFFER_OWNERSHIP `hw=rw`), so the
  generator emits both a write-enable and an implicit hw next-value data input; `M05_system_csr/MAS.md`
  supplies the connectable sources — completion mailbox (`m08_completion_seq/done_id/code/inst_cnt_0/1/
  cycle_cnt_i`) for COMPLETION_*/INST_CNT_*/CYCLE_CNT/BUFFER_OWNERSHIP, and the first-fault aggregator
  (`m08_first_fault_valid_i` + M05 sticky-capture, `MAS.md:33`) for FIRST_FAULT_*. Not a bare `we`.
- **Machine layer:** freshness `ok=True/126/0/0`; Nix self-hash reproducible `0e96566…`; frozen RTL
  zero diff; `ready-for-rtl` closed; `mas.json` valid; scoreboard=28b (no live 25/26); OI ledger has
  **no** bare-TBD RTL-affecting item; active-vs-tombstone scan found **no** leaked stale
  values (old CRC / 1032 / 1860 / 7428 only in withdrawal/provenance context); per-module REQ ids
  present (M02=8, M06=4, M07=3, M10=14, M11=10, M14=8, …); `clock_reset_crossing_matrix.yaml` parses.

## 6. Gate computation

| Gate | Predicate | Counts | Result |
|---|---|---|---|
| Harness | `critical==0 && high<=2` | 0 crit, 2 high | **PASS** |
| Strict zero-HIGH | `critical==0 && high==0` | 0 crit, 2 high | **FAIL** |

Neither gate authorizes RTL on its own in this flow; per standing policy `ready-for-rtl` requires the
**strict** gate **plus** explicit user authorization. Strict FAILs (2 HIGH), so RTL is not authorized
regardless.

## 7. Constraints honored

Read-only. Only this artifact written. No RTL / `.claude/**` / `idea/` modification; no synthesis; no
residual ledger; no handoff opened or closed; **`ready-for-rtl` NOT opened**. Frozen `rtl/gpgpu/**` +
`rtl/dram/**` verified zero git diff. All analysis scripts confined to `/tmp`. No prior conclusion
inherited — every closure above was re-derived (CRC reproduced, RDL re-elaborated, drain re-modeled,
self-hash recomputed, YAML re-parsed).

## 8. Stop point

**G3 user gate.** Post-C3C strict result: **CRITICAL 0 / HIGH 2 / MEDIUM 2 / LOW 3** — harness gate
PASS, strict zero-HIGH gate **FAIL**. The two HIGH findings (H-02 control-plane address-width
propagation, M-04 common-mode clock-loss observability + overclaim) block a strict pass. Recommended
next step is a **directed fix round C3D** scoped to H-02 + M-04 (with H-03/Y-01/L-01 folded in), then
a further independent strict re-review. Awaiting your decision — no round is auto-started, and
`ready-for-rtl` stays closed.
