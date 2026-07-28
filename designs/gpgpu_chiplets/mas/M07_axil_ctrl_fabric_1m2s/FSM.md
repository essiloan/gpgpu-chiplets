---
title: "M07 axil_ctrl_fabric_1m2s — FSM"
module_id: M07
status: complete
revision: "mas-v3-g3-round-c3h-2026-07-13-watchdog-9bit-ge-nowrap-f06"
---

# M07 axil_ctrl_fabric_1m2s — FSM

> **Round C3A (2026-07-12, RB-01)**: the decode key is now `addr[15:12]`
> > The prior transition "IDLE | decoded m_* request to this slave" was driven by
> > `addr[31:24]`. That decode is WITHDRAWN (see M07 MAS §2 header blockquote).
> > Decode is now `addr[15:12]`; see §2 transition table for the unmapped path.

> **Round C3C (2026-07-12, H-02)**: decode is now FULL — `addr[31:16]==0x4000`
> prefix + `addr[15:12]` window (+ `pa[63:32]==0` guard, qualified at M06).
> > The Round C3A pure-`addr[15:12]` transitions were under-decoded; aliased
> > across 64 KiB strides and out-of-aperture — H-02 Round C3C. Every
> > slave-select transition below now requires `prefix_ok = (addr[31:16]==0x4000)`
> > ANDed in; prefix-mismatch joins the UNMAPPED_DECERR path.

## 1. State encoding (per-slave watchdog; 2-bit)

| State | Encoding | Meaning |
|---|---|---|
| IDLE | 2'b00 | slave idle, no outstanding |
| ACTIVE | 2'b01 | request issued to slave, awaiting response |
| TIMEOUT_FAULT | 2'b10 | watchdog expired, raising first-fault |

**Watchdog counter (F-06 Round C3H, per-slave):** each slave path carries a
per-slave watchdog counter `watchdog_count_q[8:0]` — **9-bit, declared width**,
counts up from 0 while in ACTIVE. The threshold is `WATCHDOG_TIMEOUT = 9'd256`.
Because 256 is a power of two, a natural `[7:0]` (8-bit, max 255) counter can
NEVER equal 256 → the timeout would be a dead escape. The counter is therefore
**9-bit** (`2^9 = 512 > 256`) and the compare is **`>= WATCHDOG_TIMEOUT (9'd256)`
(NOT `==`)**, with a saturating/no-wrap guarantee (the counter holds at 256 once
reached and never wraps past it). This matches the design's hardened
`count[N:0] >= THRESHOLD` convention applied to M10 (`>=1024`) and M13/M16
(`[5:0]`/`>=6'd32`).

A second, simpler FSM (UNMAPPED_DECERR, single-state combinational) handles the
M07-local DECERR path for prefix-mismatch (`addr[31:16]!=0x4000`) OR
qualified-prefix `addr[15:12]∈{0x5..0xF}`. It is combinational (no state
transition needed): it asserts neither `s0_valid` nor `s1_valid`, drives
BRESP/RRESP=DECERR (2'b11) directly to the master, and raises first-fault. It
has no `ACTIVE`/`TIMEOUT_FAULT` because no slave is contacted.

## 2. Transition table (per slave — decode = `prefix_ok=(addr[31:16]==0x4000)` + `addr[15:12]` window, H-02 Round C3C)

| Current | Event | Next | Action |
|---|---|---|---|
| IDLE | `prefix_ok & addr[15:12]==0x1` (slave 0 = M08) m_* request | ACTIVE | forward req to s0; start watchdog counter (s0 path) |
| IDLE | `prefix_ok & addr[15:12]∈{0x0,0x2,0x3,0x4}` (slave 1 = M05) m_* request | ACTIVE | forward req to s1; start watchdog counter (s1 path) |
| IDLE | `~prefix_ok` (prefix mismatch) OR `prefix_ok & addr[15:12]∈{0x5..0xF}` (unmapped) m_* request | IDLE | **no slave select; emit DECERR (2'b11) to master on B/R; raise first-fault** (UNMAPPED_DECERR combinational path) |
| ACTIVE | b_valid/r_valid from the selected slave | IDLE | forward response to master; clear watchdog |
| ACTIVE | watchdog_count_q >= WATCHDOG_TIMEOUT (9'd256) | TIMEOUT_FAULT | raise first-fault; emit DECERR to master |
| TIMEOUT_FAULT | m_* new request to this slave | IDLE | re-arm (sticky fault logged in M05) |

## 3. Invariants
- 1M×2S: master requests routed by full decode `prefix_ok=(addr[31:16]==0x4000)`
  then `addr[15:12]` (NOT `addr[31:24]`, NOT a bare `addr[15:12]`); slaves see at
  most 1 outstanding each.
- Watchdog bounded at 256 cycles (frozen RTL constant `WATCHDOG_TIMEOUT=9'd256`;
  counter `watchdog_count_q[8:0]` 9-bit, compare `>=`, saturating no-wrap — F-06 Round C3H).
- Timeout emits DECERR + first-fault; never silent.
- Prefix-mismatch (`addr[31:16]!=0x4000`) OR unmapped
  `addr[15:12]∈{0x5..0xF}` emits DECERR with NO slave-select and NO side effect
  (assert_m07_full_prefix_qualified / assert_m07_unmapped_returns_decerr).
- DOORBELL BRESP single-owner (RB-01): when `prefix_ok & addr[15:12]==0x1` is
  routed to s0 (M08), the BRESP returned to the master is M08's BRESP (OKAY /
  SLVERR per M08 MAS §2). M07 does NOT override or generate a BRESP for a routed
  request.

## 4. Assertions (H-02 Round C3C + RB-01 Round C3A)

| ID | Assertion | REQ |
|---|---|---|
| assert_m07_full_prefix_qualified | `addr[31:16]!=0x4000` → M07-local DECERR + first-fault, no slave-select (prefix qualify is mandatory before any window decode) | REQ-M07-F03 |
| assert_m07_decode_exhaustive_addr15_12 | Under a qualified prefix, for every one of the 16 values of `addr[15:12]`, exactly one of {s0-select, s1-select, M07-local DECERR} fires — no hole, no double-select | REQ-M07-F01 |
| assert_m07_unmapped_returns_decerr | prefix-mismatch OR qualified-prefix `addr[15:12]∈{0x5..0xF}` → both s0_valid and s1_valid stay 0 for that request AND BRESP/RRESP==2'b11 (DECERR) is returned to the master | REQ-M07-F02 |
| assert_m07_addr31_24_not_a_decode_input (supersession check) | No path in M07 reads `addr[31:24]` as a standalone decode key (the live prefix key is the full `addr[31:16]`; the withdrawn `addr[31:24]`-only decode is physically absent) | REQ-M07-F01 |
| assert_m07_watchdog_no_wrap | **F-06 Round C3H** — the per-slave `watchdog_count_q[8:0]` never wraps: once it reaches `WATCHDOG_TIMEOUT (9'd256)` it saturates/holds (does NOT roll over to 0 or continue past 256). Guarantees the timeout compare cannot be skipped by a wrap. (9-bit counter: `2^9=512>256`.) | REQ-M07-F02 |
| assert_m07_watchdog_fires_at_256 | **F-06 Round C3H** — in ACTIVE, when `watchdog_count_q >= WATCHDOG_TIMEOUT (9'd256)` with no slave response, the FSM transitions ACTIVE→TIMEOUT_FAULT, emits DECERR (2'b11) to the master, and raises first-fault (`0x67 CTRL_FABRIC_WATCHDOG`). Proves the timeout is REACHABLE (the dead-escape class bug — an 8-bit counter that can never equal 256 — is absent). | REQ-M07-F02 |
