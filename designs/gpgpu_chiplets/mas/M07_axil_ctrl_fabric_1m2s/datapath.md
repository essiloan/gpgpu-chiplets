---
title: "M07 axil_ctrl_fabric_1m2s — Datapath"
module_id: M07
status: complete
revision: "mas-v3-g3-round-c3h-2026-07-13-watchdog-9bit-ge-nowrap-f06"
---

# M07 axil_ctrl_fabric_1m2s — Datapath

> **Round C3A (2026-07-12, RB-01)**: addr decode is `addr[15:12]`.
> > The prior datapath note "addr decode + mux select" implicitly assumed the
> > withdrawn `addr[31:24]` decode. That reference is superseded; the decoder
> > now slices `addr[15:12]` (4 bits) per MAS §2.1 and emits a M07-local
> > DECERR for unmapped values.

> **Round C3C (2026-07-12, H-02)**: decode is now full — `addr[31:16]==0x4000`
> prefix + `addr[15:12]` window.
> > The Round C3A pure-`addr[15:12]` slice was under-decoded; aliased across
> > 64 KiB strides and out-of-aperture — H-02 Round C3C. Withdrawn:
> > > "Decoder inputs: `m_axil_awaddr[15:12]` and `m_axil_araddr[15:12]` only".
> > The decoder now consumes `awaddr[31:12]`/`araddr[31:12]` (prefix + window)
> > and ANDs the `addr[31:16]==0x4000` prefix qualification into every
> > slave-select; prefix-mismatch → unmapped_decerr.

## 1. Pipeline / latency: per-slave register-slice adds 1 cycle AW/W/B/AR/R; total round-trip ~3-4 cycles for routed requests. The M07-local DECERR path (prefix mismatch `addr[31:16]!=0x4000` OR unmapped `addr[15:12]∈0x5..0xF`) is combinational (0-cycle BRESP=2'b11, no slave forward).
## 2. Critical path: `addr[31:16]==0x4000` prefix-compare + `addr[15:12]` window decode + mux select + unmapped/prefix-mismatch-DECERR OR-gate (<0.4 ns).
## 3. Queue/buffer: cbb_axi_lite_register_slice × 2 (one per slave).
## 4. CDC FIFO params: none (clk_sys only).
## 5. CBB instances
- cbb_axi_lite_register_slice @ cbb/rtl/interconnect/cbb_axi_lite_register_slice.sv
  signature: `#(parameter int unsigned AddrWidth=32, DataWidth=32)` — AW/W/B/AR/R with decouple_i/idle_o/err_decoupled_o.
- cbb_skid_buffer (optional per-slave; for pipeline decoupling) —
  `#(Width = AXI-Lite packed AW/W or B/R beat width)`, one per slave path when
  instantiated (F-14: real instance param stated, not a bare name).
## 6. Data/control/test: control plane only.
## 6a. Per-slave watchdog counter (F-06 Round C3H)
- Register: `watchdog_count_q[8:0]` per slave (2 instances) — **9-bit, declared width**.
- Counts up from 0 every clk_sys cycle while the slave path is ACTIVE (request
  outstanding, no response yet); cleared to 0 on response (b_valid/r_valid) or on
  leaving ACTIVE.
- Timeout compare: `watchdog_count_q >= WATCHDOG_TIMEOUT (9'd256)` — a **`>=`**
  compare (NOT `==`), saturating/no-wrap (holds at 256, never rolls to 0).
- Width rationale: `WATCHDOG_TIMEOUT=256` is a power of two; an 8-bit `[7:0]`
  counter maxes at 255 and can NEVER equal 256, so a `==256` compare on 8 bits is
  a dead escape (the watchdog never fires). 9-bit `2^9=512>256` + `>=` closes it,
  matching the M10/M13/M16 `count[N:0] >= THRESHOLD` hardening.
- Critical path: 9-bit compare + OR into the DECERR/first-fault path; not timing-critical (<0.3 ns).
## 7. Decode datapath (H-02 Round C3C — full decode)
- **PA-high guard note**: `pa[63:32]` is qualified == 0 upstream at M06 ingress
  (DECERR + first-fault on violation). M07 receives only the low-32 PA and never
  silently truncates a high-PA transaction.
- Decoder inputs: `m_axil_awaddr[31:12]` and `m_axil_araddr[31:12]` — i.e. the
  16-bit prefix field `addr[31:16]` PLUS the 4-bit window field `addr[15:12]`
  (NOT `addr[15:12]` alone, NOT `addr[31:24]`).
- Prefix qualifier: `prefix_ok = (addr[31:16] == 16'h4000)`.
- Decoder outputs (each ANDs `prefix_ok`):
  - `s0_sel` = `prefix_ok & (addr[15:12]==0x1)`
  - `s1_sel` = `prefix_ok & (addr[15:12]∈{0x0,0x2,0x3,0x4})`
  - `unmapped_decerr` = `~prefix_ok | (prefix_ok & addr[15:12]∈{0x5..0xF})`
  The three are mutually exclusive; exactly one hot per request
  (assert_m07_no_alias_single_owner / assert_m07_full_prefix_qualified).
- Unmapped/prefix-mismatch path: when `unmapped_decerr==1`, neither `s0_valid`
  nor `s1_valid` is asserted, and BRESP/RRESP=2'b11 is driven from M07 directly
  with first-fault.
- AW-latch: the AW address is latched and the prefix+window decode runs on the
  latched AW; the independent W beat is correlated to that latched AW before
  forward (no same-cycle AW/W assumption).
