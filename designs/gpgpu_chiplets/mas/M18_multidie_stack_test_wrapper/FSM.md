---
title: "M18 multidie_stack_test_wrapper — FSM"
module_id: M18
status: complete
revision: "mas-v4-g3-fix-round-c3b-2026-07-12-fpp-clear-fatal-source-pinned-rc14-frame-end-reserved-zero-rc15"
---

# M18 multidie_stack_test_wrapper — FSM

## 1. FSMs

| FSM | Owner | States (Round B) | Notes |
|---|---|---|---|
| dwr_chain FSM | DWR top | IDLE / SHIFT / CAPTURE / COMPARE | 6-die chain (unchanged) |
| scm FSM | SCM top | IDLE / SHIFT / UPDATE | serial control (unchanged) |
| fpp FSM | FPP top | IDLE / FRAME_RX / DATA_RX / FRAME_TX / **FRAMING_ERROR_FATAL** (Round B) | 16-bit FPP framing with explicit frame-pulse-pattern table + framing-error detection |
| tsv_bist_coord FSM | tsv_bist | IDLE / START / WAIT / STATUS | coordinate with M14/M15 (unchanged) |

## 2. dwr_chain transition table (unchanged)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | test_mode + scan_enable | SHIFT | shift DWR chain across 6 dies |
| SHIFT | scan_enable deassert + occ_capture | CAPTURE | capture all die boundary regs |
| CAPTURE | scan_enable reassert | SHIFT | shift out captured |
| SHIFT | chain unloaded | COMPARE | compare against expected |

## 3. tsv_bist_coord transition table (unchanged)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | operator command (via FPP/SCM) | START | assert tsv_bist_start_o |
| START | M14/M15 accepts | WAIT | await tsv_bist_done_i |
| WAIT | tsv_bist_done_i | STATUS | capture tsv_bist_status_i[7:0] |
| STATUS | status read via FPP | IDLE | re-arm |

## 4. fpp FSM transition table (Round B — adds frame-pattern decode + FRAMING_ERROR_FATAL)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | `fpp_frame_i` rising edge AND `fpp_data_i`==FRAME_SYNC_PATTERN (see §5) | FRAME_RX | latch frame_id from fpp_data_i[11:0]; reset frame-bit-counter |
| IDLE | `fpp_frame_i` rising edge AND `fpp_data_i` != FRAME_SYNC_PATTERN | FRAMING_ERROR_FATAL | raise first-fault to M05 cause=M18_FPP_BAD_SYNC; latch fpp_data_i as evidence; assert fpp_framing_fatal_o |
| FRAME_RX | `fpp_frame_i` falling edge with fpp_data_i==FRAME_END_PATTERN (see §5) AND frame_bit_count_q > 0 | IDLE | frame cleanly closed (one or more data beats were exchanged) |
| FRAME_RX | `fpp_frame_i` falling edge AND fpp_data_i==FRAME_END_PATTERN AND frame_bit_count_q==0 | IDLE | **legal zero-data frame** (Round C2 — RVC-09): SYNC→END with ZERO intervening DATA beats; NOT a runt; no fatal; first-fault NOT raised; counters cleared. See `assert_m18_legal_zero_data_frame_not_runt_17`. |
| FRAME_RX | `fpp_frame_i` deasserted AND fpp_data_i != FRAME_END_PATTERN (mid-frame sync lost) | FRAMING_ERROR_FATAL | raise first-fault cause=M18_FPP_SYNC_LOST; latch evidence; assert fpp_framing_fatal_o |
| FRAME_RX | `fpp_frame_i` held high AND frame_bit_count_q>=FRAME_MAX_BITS (≥ 32 beats mis-aligned; C3L G-C3L-7 hardened `>=`) | FRAMING_ERROR_FATAL | raise first-fault cause=M18_FPP_RUNT_OR_OVERRUN; latch evidence; assert fpp_framing_fatal_o |
| FRAME_RX | `fpp_frame_i` held high AND fpp_data_i==DATA_PATTERN_PREFIX (see §5) | DATA_RX | accept data beat; increment frame_bit_count_q |
| DATA_RX | subsequent data beats (fpp_frame_i held high) | DATA_RX | accept data; increment frame_bit_count_q |
| DATA_RX | `fpp_frame_i` falling edge AND fpp_data_i==FRAME_END_PATTERN | IDLE | frame complete |
| DATA_RX | `fpp_frame_i` falling edge AND fpp_data_i != FRAME_END_PATTERN | FRAMING_ERROR_FATAL | raise first-fault cause=M18_FPP_BAD_END; latch evidence; assert fpp_framing_fatal_o |
| FRAME_TX | (host TX path) operator-initiated frame transmit; on `fpp_frame_o` falling edge with FRAME_END_PATTERN emitted | IDLE | TX complete |
| FRAME_TX | `fpp_frame_o` held high past TX_MAX_BITS | FRAMING_ERROR_FATAL | raise first-fault cause=M18_FPP_TX_OVERRUN; assert fpp_framing_fatal_o |
| FRAMING_ERROR_FATAL | any event other than the two exits below | FRAMING_ERROR_FATAL | terminal — no further RX/TX; fpp_data_i/fpp_frame_i ignored; fpp_framing_fatal_o held; evidence latched |
| FRAMING_ERROR_FATAL | `por_ni==0` (cold-POR) | IDLE | **exit 1 of 2 (cold-POR)** — clears fatal flag, evidence latch, cause, and frame_bit_count_q. Supersedes the prior "the SOLE exit" wording (RVC-05): FRAMING_ERROR_FATAL has EXACTLY TWO exits; "SOLE" was a contradiction with the authorized-clear row below and is withdrawn. |
| FRAMING_ERROR_FATAL | `fpp_clear_fatal_i` (operator re-arm via authorized M05 path, only when lifecycle != LOCKED) | IDLE | **exit 2 of 2 (operator-authorized clear)** — audit-logged to M05; clears fatal flag, evidence latch, and cause. |

> **Superseded wording (RVC-05, withdrawn, kept as a `>`-quoted record per contract):**
> > `| FRAMING_ERROR_FATAL | por_ni==0 (cold-POR) | IDLE | the SOLE exit — clears fatal flag, evidence latch, frame_bit_count_q |`
> This row called cold-POR "the SOLE exit" while a sibling row already authorized a second exit via `fpp_clear_fatal_i`. The two were contradictory. Both exits are now labeled "exit 1 of 2" and "exit 2 of 2" respectively; the contract of TWO exits is restated in the FRAMING_ERROR_FATAL semantics block below and in the §7 invariant (which retains its "except cold-POR or authorized operator clear" wording with NO "SOLE" anywhere).

**FRAMING_ERROR_FATAL semantics (Round B; two-exit contract clarified Round C2 — RVC-05):**
- **Entry action**: raise first-fault to M05 (cause ∈ {M18_FPP_BAD_SYNC, M18_FPP_SYNC_LOST, M18_FPP_RUNT_OR_OVERRUN, M18_FPP_BAD_END, M18_FPP_TX_OVERRUN}); latch `fpp_fail_cause_o[2:0]`; latch `fpp_fail_data_o[15:0]` evidence (the offending beat); assert `fpp_framing_fatal_o`; gate `fpp_frame_o`/`fpp_data_o` to idle.
- **Exit action — EXACTLY TWO EXITS (RVC-05 — supersedes any "SOLE exit" wording):**
  1. **Cold-POR** (`por_ni==0` → IDLE): clears fatal flag + evidence latch + cause + frame_bit_count_q.
  2. **Operator-authorized clear** (`fpp_clear_fatal_i` AND `lifecycle != LOCKED` → IDLE): audit-logged to M05; clears fatal flag + evidence latch + cause.
  No other event exits FRAMING_ERROR_FATAL. Warm/sw reset does NOT clear it.
- **Guard**: FRAMING_ERROR_FATAL is reachable from any of {IDLE, FRAME_RX, DATA_RX, FRAME_TX} on the listed framing violations. It is NOT reachable from DWR/SCM/tsv_bist_coord FSMs (they are independent).
- **Timeout**: NONE needed on the FATAL state itself (terminal by design). The runt/overrun detection uses `FRAME_MAX_BITS=32` (16-bit data × 2x margin) as the bound for "mid-frame sync lost" — this is the bound on the framing-violation DETECTION, not a FATAL timeout.
- **Recovery**: cold-POR (full) OR operator-authorized clear via `fpp_clear_fatal_i` (gated by lifecycle != LOCKED; audit-logged). Warm/sw reset does NOT clear it.
- **Terminal behavior**: all RX/TX suspended; `fpp_frame_o`/`fpp_data_o` driven to idle (frame deasserted, data=0); evidence held for M05 readback; `fpp_framing_fatal_o`=1.

## 5. FPP frame-pulse-pattern (FPP) table (Round B — the previously-missing 16-bit framing dictionary)

The 16-bit `fpp_data_i[15:0]` is interpreted together with `fpp_frame_i` as a framing pattern. The top 4 bits (`fpp_data_i[15:12]`) are the **pattern prefix**; the low 12 bits carry frame_id / data / end-tag depending on prefix.

| Pattern name | Prefix [15:12] | Full 16-bit value (with low-12 convention) | fpp_frame_i | Meaning |
|---|---|---|---|---|
| FRAME_SYNC_PATTERN | 4'b0001 | 16'b0001_XXXXXXXXXXX (low 12 = frame_id, operator-selected; the FSM checks prefix==0001 only) | rising edge | start-of-frame; frame_id in [11:0] |
| DATA_PATTERN_PREFIX | 4'b0010 | 16'b0010_DDDDDDDDDDDD (low 12 = data payload) | held high | mid-frame data beat |
| FRAME_END_PATTERN | 4'b0100 | 16'b0100_000000000000 (low 12 == 0 — exact match required; **RC-15: any non-zero low-12 with this prefix → M18_FPP_BAD_END → FRAMING_ERROR_FATAL — the low-12 bits are reserved-must-be-zero, NOT a don't-care**) | falling edge | clean end-of-frame |
| (reserved) | 4'b1000 | 16'b1000_XXXXXXXXXXX | any | reserved for future control op; treated as framing violation in baseline |
| (undefined) | 4'b0000, 4'b0011, 4'b0101, 4'b0110, 4'b0111, 4'b1001..4'b1111 | any | any | **undefined prefix → framing violation** → FRAMING_ERROR_FATAL |

Detection rules (each is a separate `fpp_fail_cause_o` value):
- **M18_FPP_BAD_SYNC** — `fpp_frame_i` rising edge with prefix != 0001.
- **M18_FPP_SYNC_LOST** — `fpp_frame_i` deasserted mid-frame with `fpp_data_i` != FRAME_END_PATTERN (prefix != 0100 OR low-12 != 0).
- **M18_FPP_RUNT_OR_OVERRUN** — applies ONLY when BOTH of the following hold: (a) `frame_bit_count_q < FRAME_MAX_BITS` AND (b) there was at least one mid-frame violation (sync lost / bad prefix / early deassert with non-END data). The overrun sub-case is `fpp_frame_i` held high past FRAME_MAX_BITS=32 beats without FRAME_END_PATTERN; the runt sub-case is fewer than 2 beats before an early deassert with non-END data (detected as SYNC_LOST on the early deassert). **Round C2 (RVC-09) carve-out: a clean SYNC (prefix 0001) → immediate END (exact 16'b0100_000000000000) on the falling edge with `frame_bit_count_q == 0` is a LEGAL zero-data frame and is explicitly NOT a runt — it returns to IDLE with no fatal and no first-fault.** This legal-zero-data case is the dedicated `assert_m18_legal_zero_data_frame_not_runt_17` arc and is the only count==0 outcome that does not raise a violation.
- **M18_FPP_BAD_END** — `fpp_frame_i` falling edge from DATA_RX with `fpp_data_i` != FRAME_END_PATTERN. **Round C3B (RC-15): this explicitly INCLUDES the case where the prefix is 0100 (FRAME_END) but the low-12 bits are non-zero — i.e. `fpp_data_i[15:12]==4'b0100 && fpp_data_i[11:0]!=12'b0` is a BAD_END, NOT a clean close. The low-12 of FRAME_END_PATTERN are reserved-must-be-zero; any non-zero value is a fatal framing violation.** (See `assert_m18_frame_end_reserved_zero_18`.)
- **M18_FPP_TX_OVERRUN** — TX path exceeds TX_MAX_BITS=32 beats without end pattern.

## 6. Per-arc REQ / assertion / directed-test mapping (Round B)

| Arc | REQ | Assertion ID | Directed test |
|---|---|---|---|
| IDLE + FRAME_SYNC_PATTERN → FRAME_RX | REQ-M18-F04 | assert_m18_fpp_sync_decodes_6 | m18_fpp_sync_decodes |
| IDLE + bad sync → FRAMING_ERROR_FATAL | REQ-M18-F04 | assert_m18_fpp_bad_sync_fatal_7 | m18_fpp_bad_sync_fatal |
| FRAME_RX/DATA_RX + SYNC_LOST → FRAMING_ERROR_FATAL | REQ-M18-F04 | assert_m18_fpp_sync_lost_fatal_8 | m18_fpp_sync_lost_fatal |
| FRAME_RX overrun (>32 beats) → FRAMING_ERROR_FATAL | REQ-M18-F04 | assert_m18_fpp_overrun_fatal_9 | m18_fpp_overrun_fatal |
| DATA_RX + BAD_END → FRAMING_ERROR_FATAL | REQ-M18-F04 | assert_m18_fpp_bad_end_fatal_10 | m18_fpp_bad_end_fatal |
| FRAME_TX overrun → FRAMING_ERROR_FATAL | REQ-M18-F04 | assert_m18_fpp_tx_overrun_fatal_11 | m18_fpp_tx_overrun_fatal |
| FRAMING_ERROR_FATAL terminal (warm reset holds) | REQ-M18-F04 | assert_m18_fpp_fatal_warm_reset_holds_12 | m18_fpp_fatal_warm_reset_holds |
| FRAMING_ERROR_FATAL cold-POR clear | REQ-M18-F04 | assert_m18_fpp_fatal_cold_por_clears_13 | m18_fpp_fatal_cold_por_clears |
| FRAMING_ERROR_FATAL authorized clear (lifecycle != LOCKED) | REQ-M18-F04 | assert_m18_fpp_fatal_authorized_clear_14 | m18_fpp_fatal_authorized_clear |
| Undefined prefix → framing violation | REQ-M18-F04 | assert_m18_fpp_undefined_prefix_rejected_15 | m18_fpp_undefined_prefix_rejected |
| FRAMING_ERROR_FATAL suspends RX/TX (idle outputs) | REQ-M18-F04 | assert_m18_fpp_fatal_suspends_io_16 | m18_fpp_fatal_suspends_io |
| Legal zero-data frame (SYNC→END, count==0) is NOT a runt (RVC-09) | REQ-M18-F04 | assert_m18_legal_zero_data_frame_not_runt_17 | m18_legal_zero_data_frame |
| FRAME_END_PATTERN low-12 reserved-must-be-zero (RC-15) | REQ-M18-F04 | assert_m18_frame_end_reserved_zero_18 | m18_frame_end_reserved_zero |

## 7. Invariants (Round B)
- Chain order fixed: logic → base/interface → data0..3 (no reordering).
- DWR wraps boundary registers; functional logic not disturbed.
- **FPP framing is strict**: only FRAME_SYNC_PATTERN (prefix 0001) opens a frame; only FRAME_END_PATTERN (exact 16'b0100_000000000000) closes one; DATA_PATTERN_PREFIX (0010) is the only mid-frame beat; any other prefix at any point is a framing violation.
- **FRAMING_ERROR_FATAL is a terminal sink** except cold-POR or authorized operator clear (lifecycle != LOCKED, audit-logged).
- **FRAMING_ERROR_FATAL is reachable from any fpp-FSM state on a framing violation**; it does NOT affect DWR/SCM/tsv_bist_coord FSMs (they continue to operate independently).
- **First-fault evidence**: only the FIRST violation in a session latches `fpp_fail_cause_o`/`fpp_fail_data_o`; subsequent violations do NOT overwrite.
- **FRAME_MAX_BITS = 32** bounds the runt/overrun detection window (2× the worst-case 16-bit data × 1 frame of 16 beats).
