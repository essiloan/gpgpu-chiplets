---
title: "M07 axil_ctrl_fabric_1m2s — MAS"
module_id: M07
module_name: axil_ctrl_fabric_1m2s
clock_domain: clk_sys
status: complete
revision: "mas-v3-g3-round-c3h-2026-07-13-watchdog-9bit-ge-nowrap-f06-c3i-f03-epoch-input"
parent_authority: "../../arch_spec/SYS/dual_axi_fabric_contract.md"
---

# M07 axil_ctrl_fabric_1m2s — MAS

32-bit AXI4-Lite 1-master × 2-slave control fabric. Master = M06 ingress mux;
slaves = (0) **M08 `gpgpu_subsystem_wrapper`** (owns the `launch_shadow_window`
slave port, the DOORBELL write-decode, the 19-field atomic snapshot, the launch
side-effect, AND the DOORBELL transaction's AXI-Lite BRESP — RB-01 single owner),
(1) **M05 `system_csr`** (owns `id_capability` / `completion_fault` / `status` /
`ras_perf`). Independent of the 1024-bit data fabric.

> **Round C3A (2026-07-12, RB-01)** — superseded contract (preserved for audit):
> > The prior decode was `AXI4-Lite 1M×2S decode by addr[31:24]` with
> > `launch_shadow_window` owned by M05 (`system_csr`). That split the DOORBELL
> > write-accept / BRESP across M05 and M08, producing two potential BRESP
> > owners and a torn-descriptor risk. It is WITHDRAWN. `launch_shadow_window`
> > (slave 0) is now owned solely by M08; M05 no longer touches DOORBELL and
> > produces no doorbell pulse.

> **Round C3C (2026-07-12, H-02)** — decode-key supersession (preserved for audit):
> > The Round C3A decode used the pure 4-bit window key `addr[15:12]` with no
> > prefix qualification. That was under-decoded; aliased across 64 KiB strides
> > and out-of-aperture — H-02 Round C3C. Withdrawn:
> > > "M07 sees the full system PA from M06 and slices `addr[15:12]` (4 decode
> > > bits → 16 possible values). The 0x4000_0000 system-PA prefix ... is the
> > > aperture BASE seen upstream; M07's decode key is the 4 bits `addr[15:12]`
> > > (NOT `addr[31:24]`)."
> > The live decode is now the full-decode contract in §2.1: prefix-qualify on
> > `addr[31:16]==0x4000` THEN window-select on `addr[15:12]`; prefix-mismatch
> > OR unmapped window → M07-local DECERR + first-fault.

## 1. Port table

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_sys | rst_sys_n | M02 | |
| current_epoch_i[15:0] | in | 16 | clk_sys | rst_sys_n | M02 epoch bus | **C3I F-03** clk_sys system current_epoch; the source M07 stamps into m07_first_fault_event_epoch_o at fault detection. |
| m_*_i/_o | in/out | AXI-Lite master bundle (32-bit addr, 32-bit data) | clk_sys | rst_sys_n | M06 | 1M |
| s0_*_o/_i | out/in | AXI-Lite slave bundle | clk_sys | rst_sys_n | M08 gpgpu_subsystem_wrapper | slave 0 = `launch_shadow_window` aperture (`addr[31:16]==0x4000` AND `addr[15:12]==0x1`). RB-01 single owner of DOORBELL BRESP. |
| s1_*_o/_i | out/in | AXI-Lite slave bundle | clk_sys | rst_sys_n | M05 system_csr | slave 1 = id_capability / completion_fault / status / ras_perf (`addr[31:16]==0x4000` AND `addr[15:12]∈{0x0,0x2,0x3,0x4}`) |
| watchdog_timeout_o[1:0] | out | 2 | clk_sys | rst_sys_n | to M05 first-fault | per-slave timeout |
| m07_first_fault_valid_o | out | 1 | clk_sys | rst_sys_n | to M05 first_fault aggregator (LEG_CTRL, same-domain) | **C3G H-01.A** M07 first-fault event VALID. Asserted with the payload bundle below; hold-until-ack toward the M05 aggregator via LEG_CTRL (clk_sys, no CDC; leg members M06/M07/M16 — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs)). Supersedes the bare `watchdog_timeout_o[1:0]` as the *first-fault source* — that 2-bit flag remains as the local per-slave timeout indication. |
| m07_first_fault_code_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** M07-owned fault_code (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x67` CTRL_FABRIC_WATCHDOG (a `watchdog_timeout_o` event — a per-slave AXI-Lite response timeout; distinct from M08's launch watchdog `0x62`). |
| m07_first_fault_reqid_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** requester_id (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid): a fabric watchdog is a non-transaction availability fault → `0xF7` ctrl_drain (reserved log block). If the timed-out transaction carries a real AXI ID, that ID (`0x00`–`0x17`) may be reported instead. |
| m07_first_fault_addr_o[63:0] | out | 64 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** the offending transaction address of the timed-out AXI-Lite access (zero-extended low-32 PA); `0` if no address context. |
| m07_first_fault_syndrome_o[31:0] | out | 32 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3G H-01.A** syndrome carries the offending slave id: `{slave_id, watchdog_timeout_o[1:0], ...}` (slave 0 = M08 launch_shadow_window, slave 1 = M05 system_csr). |
| m07_first_fault_event_epoch_o[15:0] | out | 16 | clk_sys | rst_sys_n | to M01 first_fault aggregator (LEG_CTRL, same-domain) | **C3H F-03** per-producer event epoch: M07 stamps the clk_sys `current_epoch_i[15:0]` into envelope[167:152] ATOMICALLY at fault detection (per-slave watchdog timeout). The M01 aggregator compares it against the live clk_sys current_epoch and drops a stale event. NOT back-filled at aggregation time. |
| m07_first_fault_ack_i | in | 1 | clk_sys | rst_sys_n | from M01 LEG_CTRL sub-aggregator | **C3H F-05/F-01** hold-until-ack: M07 holds `m07_first_fault_valid_o` + the four payload fields + `m07_first_fault_event_epoch_o` stable until this ack is observed (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). LEG_CTRL is same-domain (clk_sys), so this is a plain register handshake, no CDC. |

## 2. Protocol / reset-epoch behavior

### 2.1 Address decode (H-02, Round C3C 2026-07-12) — full decode: `addr[31:16]==0x4000` prefix + `addr[15:12]` window

The system PA is **64-bit**. Decode is a two-stage full-decode; no under-decode,
no silent truncation, no aliasing:

1. **PA-high guard (upstream at M06, defensive echo at M07).** Before any 32-bit
   AXI-Lite truncation, `pa[63:32]` MUST be == 0. M06 (ctrl_ingress_mux) is the
   ingress qualifier and returns DECERR + first-fault on `pa[63:32]!=0` before
   forwarding the low-32 PA. M07 receives only the low-32 PA; it does not
   silently accept a truncated high-PA transaction.
2. **Prefix qualify (M07 defensive re-check).** M07 checks
   `addr[31:16] == 16'h4000` (the aperture prefix, constant `APERTURE_PREFIX`).
   If `addr[31:16] != 0x4000` → **M07-local DECERR (2'b11)** + first-fault, NO
   slave-select, NO side effect.
3. **Window select.** Only when the prefix qualifies, M07 selects the window by
   `addr[15:12]`:

| `addr[31:16]` | `addr[15:12]` | Routed to | Slave-select | Window | Owner |
|---|---|---|---|---|---|
| `0x4000` | `0x0` | slave 1 (M05) | s1 | id_capability | M05 system_csr |
| `0x4000` | `0x1` | slave 0 (M08) | s0 | launch_shadow_window (incl. DOORBELL) | **M08 gpgpu_subsystem_wrapper (RB-01 sole BRESP owner)** |
| `0x4000` | `0x2` | slave 1 (M05) | s1 | completion_fault | M05 system_csr |
| `0x4000` | `0x3` | slave 1 (M05) | s1 | status | M05 system_csr |
| `0x4000` | `0x4` | slave 1 (M05) | s1 | ras_perf | M05 system_csr |
| `0x4000` | `0x5 .. 0xF` | **nowhere — M07-local DECERR** | none | unmapped | M07 returns DECERR (2'b11) |
| `!= 0x4000` | any | **nowhere — M07-local DECERR (prefix mismatch)** | none | out-of-aperture | M07 returns DECERR (2'b11) |

**Unmapped/prefix-mismatch rule**: for any `addr[31:16] != 0x4000` (out-of-aperture)
OR any qualified-prefix `addr[15:12]` value not in `{0x0..0x4}` (`0x5..0xF`
unmapped), M07 selects NO slave, asserts NO slave `valid`, and returns
**DECERR (2'b11)** locally on the B/R channel to the master with no side effect,
raising first-fault. This is a M07 fabric-level response (NOT a slave-generated
SLVERR): M08's own SLVERRs for reject/invalid-field/duplicate-sequence are
orthogonal and are produced only after M07 routes a valid qualified `0x1` to
slave 0.

**Within-window sub-decode (H-02).** Within a routed 4 KiB window, any
unimplemented offset is returned as DECERR by the OWNING slave (M05 or M08), not
silently aliased. M07 does not alias offsets inside a window.

**AW-latch / independent-W correlation (H-02).** AW and W arrive independently on
AXI-Lite (not guaranteed same-cycle). The AW address MUST be latched and
correlated with the independent W beat before the write is decoded/committed; the
decode/latch must NOT assume same-cycle AW/W arrival. The prefix+window decode is
performed on the latched AW address, and the correlated W data is only forwarded
to the selected slave after the AW-decode qualifies.

**H-02 alias-resolution enumeration (frozen C3C 10-case; EXTENDED Round C3D — add as
assertion coverage, see verification.md):** The table is enumerated for AW and AR
INDEPENDENTLY (each row applies identically to a write via AW and a read via AR; the
router decodes the latched AW address and the AR address through the same prefix+window
logic). The PA shown is the 64-bit system PA presented at the M06 ingress boundary; M06
narrows to `addr[31:0]` for M07 only after `pa[63:32]==0` AND `pa[31:16]==0x4000` both pass.

| Input PA (64-bit at M06 ingress) | Master | Result |
|---|---|---|
| `0x0000_0000_4000_0000` | HIPI/JTAG | → M05 (s1, id_capability) |
| `0x0000_0000_4000_1000` | HIPI/JTAG | → M08 (s0, launch_shadow) |
| `0x0000_0000_4000_2000` | HIPI/JTAG | → M05 (s1, completion_fault) |
| `0x0000_0000_4000_3000` | HIPI/JTAG | → M05 (s1, status) |
| `0x0000_0000_4000_4000` | HIPI/JTAG | → M05 (s1, ras_perf) |
| `0x0000_0000_4000_5000` | HIPI/JTAG | → DECERR (unmapped window `0x5`; holes `0x6..0xF` identical) |
| `0x0000_0000_0000_1000` | HIPI/JTAG | → DECERR (prefix mismatch `0x0000`) |
| `0x0000_0000_4001_1000` | HIPI/JTAG | → DECERR (prefix mismatch `0x4001`) |
| `0x0000_0000_DEAD_1000` | HIPI/JTAG | → DECERR (prefix mismatch `0xDEAD`) |
| `0x0000_0001_4000_1000` | HIPI only | → DECERR at M06 (`pa[63:32]=0x1 != 0`, PA-high guard); NEVER reaches M07 |
| `0xFFFF_FFFF_4000_1000` | HIPI only | → DECERR at M06 (`pa[63:32]=0xFFFF_FFFF != 0`); NEVER reaches M07 |
| `0x0000_0000_4000_1000` (via JTAG zero-ext `{32'h0, 0x4000_1000}`) | JTAG | → M08 (s0); pa[63:32]==0 GUARANTEED by M16 zero-extension, so JTAG can never hit the PA-high DECERR row |

**Structured no-alias proof (Round C3D, holds for AW and AR independently):**
- **pa[63:32] dimension**: only `pa[63:32]==0` forwards; any non-zero upper half is DECERR'd at M06 (sole narrowing boundary) and never reaches M07 → no low-32 aliasing of distinct 64-bit PAs.
- **0x4000 prefix dimension**: only `pa[31:16]==0x4000` forwards; every other prefix (incl. adjacent `0x4001`, `0x3FFF`) → DECERR → no cross-prefix alias.
- **16 window nibbles `addr[15:12]`**: `0x0..0x4` map to unique owners (M05×4, M08×1); `0x5..0xF` (11 holes) all → DECERR → mutually exclusive, single owner, unique response.
- **within-window offset holes `addr[11:0]`**: unimplemented offsets DECERR'd by the OWNING slave, never re-aliased by M07.
- **AW/W skew**: decode is on the latched AW address correlated with the independent W beat (no same-cycle assumption); AR decodes on its own address. AW-path and AR-path decodes are independent and each single-owner.
- Conclusion: across all five dimensions, for both AW and AR, there is no alias, no silent truncation, a single owner, and a unique response.

### 2.2 Watchdog + DECERR + first-fault
- Watchdog: each slave has a bounded response timeout (RTL constant, frozen this
  round per OI ledger re-audit: 256 cycles). **F-06 Round C3H: the per-slave
  watchdog counter is `watchdog_count_q[8:0]` — 9-bit, declared width — and the
  timeout fires on `watchdog_count_q >= WATCHDOG_TIMEOUT (9'd256)` (a `>=`
  compare, NOT `==`), with a saturating/no-wrap guarantee.** A natural `[7:0]`
  (8-bit, max 255) counter can NEVER equal 256 (256 is a power of two) → the
  `==256` compare on an 8-bit counter is a dead escape and the watchdog would
  never fire. The 9-bit `>=` counter (`2^9=512>256`) closes that (same
  `count[N:0] >= THRESHOLD` hardening applied to M10/M13/M16).
- Denied / timeout / unmapped transactions return DECERR + raise first-fault.
- Decouple register-slice (cbb_axi_lite_register_slice) per slave for AW/W/B/AR/R.

### 2.3 DOORBELL ownership note (RB-01)

M07 is a pure router. The DOORBELL CSR (inside `launch_shadow_window`, decoded
`0x1`) is delivered to slave 0 = M08. M08 — not M05, not M07 — is the SOLE owner
of the DOORBELL transaction's BRESP (OKAY on full-predicate pass with exactly
one launch side-effect; SLVERR on busy / invalid-field / duplicate-sequence with
no descriptor mutation). M07 only contributes DECERR for unmapped addresses.
M05 has NO path to DOORBELL and emits NO doorbell pulse (the
`doorbell_commit_req` signal between M05 and M08 from Round C2 is WITHDRAWN;
see M08 MAS §1a / §2 and M08 FSM §2).

## 3. Key parameters / dependencies
- `AddrWidth = 32`, `DataWidth = 32`.
- `APERTURE_PREFIX = 16'h4000` — the mandatory `addr[31:16]` prefix qualifier
  (H-02 Round C3C). Prefix mismatch → M07-local DECERR + first-fault.
- Decode is a full decode: prefix-qualify `addr[31:16]==APERTURE_PREFIX` THEN
  window-select `addr[15:12]` (H-02 Round C3C). The pure-`addr[15:12]`-only
  decode (Round C3A) is WITHDRAWN as under-decoded/aliased (see §2 header
  blockquote); `addr[31:24]` (Round C2 and earlier) is likewise NO LONGER a
  decode input.
- PA-high guard: `pa[63:32]` must be 0 (qualified at M06 ingress, the SOLE 64→32
  narrowing boundary; M07 sits BELOW that boundary and receives only the low-32 PA,
  so it never sees pa[63:32] and does not silently truncate). The M07 `pa[63:32]==0`
  check is a DEFENSIVE re-check only.
- **Round C3D H-02**: M07 stays 32-bit (`AddrWidth=32`). It sits below the M06
  narrowing boundary; widening M07 is explicitly NOT done.
- Watchdog RTL constant `WATCHDOG_TIMEOUT = 9'd256` cycles (frozen this round);
  per-slave counter `watchdog_count_q[8:0]` (9-bit), timeout compare `>= 9'd256`,
  saturating no-wrap (F-06 Round C3H).
- Dependencies: M02, M06 (master + ingress PA-high/prefix qualifier), M05 + M08
  (slaves).

## 4. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M07-F01 | SYS-022 | independent control fabric 1M×2S 32-bit |
| REQ-M07-F02 | SYS-022 | watchdog timeout + DECERR + first-fault on denied access (**F-06 Round C3H**: per-slave `watchdog_count_q[8:0]` 9-bit, fires on `>= WATCHDOG_TIMEOUT (9'd256)`, saturating no-wrap; `assert_m07_watchdog_no_wrap` + `assert_m07_watchdog_fires_at_256`) |
| REQ-M07-F03 | SYS-008 | **H-02 Round C3C** — full decode: `addr[31:16]==0x4000` prefix-qualify + `addr[15:12]` window-select + `pa[63:32]==0` guard (at M06 ingress, defensive at M07); prefix-mismatch / unmapped-window / non-zero-PA-high → M07-local DECERR + first-fault, no alias, no silent truncation |
| REQ-M07-F04 | SYS-014 | **C3G H-01.A** M07 first-fault producer leg: `m07_first_fault_valid_o` + `{m07_first_fault_code_o, m07_first_fault_reqid_o, m07_first_fault_addr_o, m07_first_fault_syndrome_o}` payload bundle, hold-until-ack toward the M05 first_fault aggregator via **LEG_CTRL** (clk_sys same-domain, no CDC; leg members M06/M07/M16 — arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs)). M07 owns `0x67` CTRL_FABRIC_WATCHDOG (§3, from `watchdog_timeout_o`; distinct from M08 `0x62`). Machine contract: `mas/interfaces/first_fault_event.yaml`. See §5. |

## 5. First-fault producer leg (C3G H-01.A)

M07 presents a first-fault EVENT (valid + payload bundle) to the M05 fault
aggregator via the **LEG_CTRL** sub-aggregator (clk_sys same-domain; leg members
M06/M07/M16 per arch_spec/ID/error_code.yaml capture_legs (impl: mas/interfaces/first_fault_event.yaml aggregator_legs) — no CDC). It supersedes the *first-fault source*
role of the bare `watchdog_timeout_o[1:0]` flag, which remains as the local
per-slave timeout indication; M07 now sources the record fields it owns through
this bundle. The aggregator merges LEG_CTRL with the other producer legs into the
single 152-bit `first_fault_evt_payload_i[151:0]` consumed by M05 (fault_code
encoding = arch_spec/ID/error_code.yaml fault_code_numeric_map; requester_id = §4).

| Field | M07 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M07-owned (arch_spec/ID/error_code.yaml fault_code_numeric_map): `0x67` CTRL_FABRIC_WATCHDOG (a `watchdog_timeout_o` event — a per-slave AXI-Lite response timeout at the 256-cycle watchdog; §2.2). DISTINCT from M08's launch watchdog `0x62`. | never 0 on a real M07 fault |
| `requester_id[7:0]` | Non-transaction availability fault → `0xF7` ctrl_drain (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid). If the timed-out transaction carries a real AXI ID, that ID (`0x00`–`0x17`) may be reported instead. | — |
| `address[63:0]` | The offending timed-out transaction address (zero-extended low-32 PA). | `0` if no address context |
| `syndrome[31:0]` | Offending slave id + flags: `{slave_id, watchdog_timeout_o[1:0], ...}` (slave 0 = M08 launch_shadow_window, slave 1 = M05 system_csr). | `0` if none |
| `launch_sequence[31:0]` | M07 does not own launch sequence; the aggregator fills it (0 for a ctrl-plane fault). | M07 contributes 0 |
| `reset_cause[7:0]` | M07 does not own reset-cause; the aggregator fills it from the M02 reset leg. | M07 contributes 0 |

**Hold-until-ack toward the aggregator**: M07 holds `m07_first_fault_valid_o` high
AND holds the payload bundle stable from assert until the LEG_CTRL sub-aggregator
acknowledges (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). At most one un-ACKed
first-fault event; a second distinct watchdog timeout is held off until the current
one is consumed. LEG_CTRL is same-domain (clk_sys), so the bundle is a plain
hold-until-ack register handoff — no CDC, no multi-bit 2FF.

**Bindable assertion (C3G H-01.A)**: `assert_m07_first_fault_payload_hold_until_ack`
— while `m07_first_fault_valid_o` is high, the four payload fields are held stable
until the LEG_CTRL aggregator ack (see verification.md).
