---
title: "M02 clock_reset_manager — MAS"
module_id: M02
module_name: clock_reset_manager
clock_domain: clk_sys (controller); produces 4 roots clk_sys/clk_gpgpu/clk_mem/clk_hipi
status: complete
revision: "mas-v8-g3-fix-round-c3h-2026-07-13-seq-counter-ge-nowrap-f12-plus-cbb-inventory-f14-c3i-f07-epoch-besteffort-f12-recover-retry-3bit"
parent_authority: "../../arch_spec/SYS/clock_generation_and_test_clock_contract.md"
---

# M02 clock_reset_manager — MAS

Instantiates the single project-defined clock-source blackbox macro `gpgpu_pll_wrapper` (one shared PLL/VCO + 4 independent dividers all producing 500 MHz). Owns 4 per-domain reset synchronizers + the release sequencer + clock-alive monitors. **HARD RULE**: M02 MUST NOT derive 500 MHz from 25 MHz via synthesizable logic.

> **REVISED 2026-07-11 (G3 closure round)**:
> (1) `locked_o` and `alive_o` are OUTPUTS of `gpgpu_pll_wrapper` consumed
> INSIDE M02 to drive the release sequencer + per-domain reset-sync + status
> telemetry. They are M02-INTERNAL instance wires, NOT M02 external input
> ports. The prior M02 port table's `locked_i (from u_pll)` row implied an
> external input port name that does not exist on M02's boundary — SUPERSEDED.
> (2) `phase_relationship_guaranteed: false` — the 4 roots share ONE PLL/VCO
> but are routed through independent CTS trees / MMMC corners and are treated
> as **asynchronous-by-default** in the final SDC (`set_clock_groups
> -asynchronous`). No deskew claimed at baseline.

## 1. Port table (external boundary + internal instance wires)

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| ref_clk_i | in (external) | 1 | self 25 MHz | n/a | top pad | sole external reference |
| por_n_i | in (external) | 1 | async | n/a | top pad | async active-low POR |
| sw_reset_req_i[3:0] | in (external) | 4 | clk_sys | rst_sys_n | M03 CSR | per-domain sw reset request |
| fault_reset_req_i[3:0] | in (external) | 4 | clk_sys | rst_sys_n | M05 first-fault | per-domain fault reset request |
| domain_idle_i[3:0] | in (external) | 4 | per-domain | per-domain | M03/M08/M11/M14 | per-domain idle (drain monitor) |
| clk_sys_o | out | 1 | self (500 MHz) | n/a | gpgpu_pll_wrapper | functional root (internal net fanned out) |
| clk_gpgpu_o | out | 1 | self (500 MHz) | n/a | gpgpu_pll_wrapper | functional root |
| clk_mem_o | out | 1 | self (500 MHz) | n/a | gpgpu_pll_wrapper | functional root |
| clk_hipi_o | out | 1 | self (500 MHz) | n/a | gpgpu_pll_wrapper | functional root |
| rst_sys_n_o / rst_gpgpu_n_o / rst_mem_n_o / rst_hipi_n_o | out | 4×1 | per-domain | por_n | release sequencer | async assert / per-domain sync release (≥2 stages) |
| reset_status_o[3:0] | out | 4 | clk_sys | rst_sys_n | sequencer | per-domain reset status (for M03 telemetry) |
| m02_reset_cause_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator (reset_cause fill) | **C3F H-01** M02 owns the reset epoch/cause; drives `reset_cause[7:0]` for the first-fault record (the aggregator stamps the current M02 reset_cause at capture). Encodes {cold_POR, warm_sw_reset, fault_reset, drain_timeout, pll_never_lock, clock_loss} per §7 reset-cause enum. This is the sticky-snapshot source for FIRST_FAULT_RESET_CAUSE @0x4000_2044 (distinct from the LIVE status_window.RESET_CAUSE). |
| **M02 first_fault producer leg (C3F H-01 clock/PLL + C3G H-01.A reset-seq; → M05 aggregator; hold-until-ack, ref→sys synced on recovery, fatal also clockless-OR to irq via the two *_fatal_ref_o above)** | | | | | | |
| m02_first_fault_valid_o | out | 1 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01** M02 first-fault event VALID (clock/PLL faults). Synced ref→clk_sys on recovery; the FATAL escalation is ALSO the clockless irq OR (via `common_clock_loss_fatal_ref_o` / `pll_lock_timeout_fatal_ref_o`) so it is observable even with clk_sys stopped. Hold-until-ack toward the aggregator. |
| m02_first_fault_code_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01 / C3G H-01.A** M02-owned fault_code (M05 MAS §12): `0x64` CLOCK_LOSS (common-mode clock/heartbeat loss, §9), `0x65` PLL_NEVER_LOCK (cold-boot lock-by-deadline timeout, §10), **`0x6B` RESET_SEQ_ORDER_BLOCKED (release-sequencer fatal: `order_blocked` / `alive_unrecoverable` / `fault_during_drain`, §8 arcs — C3G H-01.A, per arch_spec/ID/error_code.yaml fault_code_numeric_map)**. |
| m02_first_fault_reqid_o[7:0] | out | 8 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01 / C3G H-01.A** requester_id = reserved non-transaction log code (never an AXI ID) per M05 MAS §13 / arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid: `0xF0` clock_loss for the clock/PLL faults (`0x64`/`0x65`); **`0xFA` reset_sequencer for the release-sequencer fatal (`0x6B`)**. |
| m02_first_fault_addr_o[63:0] | out | 64 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01 / C3G H-01.A** `0` — clock/PLL faults AND reset-sequencer faults have no faulting address (documented 0). |
| m02_first_fault_syndrome_o[31:0] | out | 32 | clk_sys | rst_sys_n | to M05 first_fault aggregator | **C3F H-01 / C3G H-01.A** syndrome content is per-code: for `0x64`/`0x65` = `{which_root[3:0], armed_flags, deadline_expired1, heartbeat_stalled1, ...}` (clock-FSM state snapshot); for `0x6B` = `{which_domain[3:0], fault_during_drain1, alive_unrecoverable1, order_blocked1, ...}` (which release-sequencer arc + which domain latched the local terminal per §8/FSM §5); `0` if none. |
| m02_first_fault_event_epoch_o[15:0] | out | 16 | clk_sys | rst_sys_n | to M01 first_fault aggregator (LEG_CLK, via u_ff_sync_clk) | **C3H F-03 / C3I F-07** per-producer event epoch: M02 stamps its own `current_epoch_o[15:0]` into envelope[167:152]. **C3I F-07: for the clk_sys-death faults `0x64` CLOCK_LOSS / `0x65` PLL_NEVER_LOCK the event_epoch is RECOVERY-TIME BEST-EFFORT, NOT fault-atomic** — at the fault instant clk_sys is stopped, so the clk_sys `current_epoch` register is frozen/unsamplable; the recorded event_epoch value materializes when the ref→clk_sys path is re-synced on recovery. The "ATOMICALLY at fault detection" claim is REMOVED for `0x64`/`0x65`. For `0x6B` RESET_SEQ_ORDER_BLOCKED (a release-sequencer fatal, NOT a clk_sys-death fault) the stamp is taken while clk_sys is live and IS fault-atomic. Only the recorded event_epoch VALUE is best-effort for `0x64`/`0x65` — fault DETECTION/observability is immediate via the clockless ref-domain IRQ OR (see `m02_first_fault_valid_o` / the `*_fatal_ref_o` outputs). The M01 aggregator compares the value against the live clk_sys current_epoch and drops a stale (cross-reset-boundary) event. NOT back-filled from live state at aggregation time. |
| m02_first_fault_ack_i | in | 1 | clk_sys | rst_sys_n | from M01 LEG_CLK sub-aggregator (u_ff_sync_clk) | **C3H F-05/F-01** hold-until-ack: M02 holds `m02_first_fault_valid_o` + the payload bundle + `m02_first_fault_event_epoch_o` stable until this ack is observed (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4). LEG_CLK crosses ref→clk_sys via the M01-instantiated `u_ff_sync_clk` (cbb_req_ack_sync #(DataWidth=168, SyncStages=2)); the FATAL escalation is additionally the clockless irq OR so it is observable with clk_sys stopped. |
| busy_o[3:0] | out | 4 | clk_sys | rst_sys_n | sequencer | per-domain busy (drain in progress) |
| capability_build_manifest_o | out | 32 | clk_sys | rst_sys_n | hardwired | CLKPLAN_F0_500 + build manifest; any other ID fails closed |
| **locked_i_from_pll** | **internal instance wire** | 1 | ref_clk_i | por_n | **driven by u_pll.locked_o OUTPUT** | PLL/VCO lock — consumed INSIDE M02 by release sequencer + alive monitor; NOT an external pad; NOT an M02 boundary input |
| **alive_i_from_pll** | **internal instance wire** | 1 | per-domain | per-domain | **driven by u_pll.alive_o OUTPUT** | per-root clock-alive — consumed INSIDE M02; NOT an external pad |
| alive_o[3:0] | out | 4 | per-domain | per-domain | clock_alive_monitor (driven by alive_i_from_pll + per-root toggle monitor) | per-root alive status to M03 telemetry |
| **current_epoch_o[15:0]** | **out** | **16** | **clk_sys** | **por_n** | **epoch counter (C-08/C-09 source side; G3 Round A 2026-07-12)** | **monotonic 16-bit epoch; increments ONLY on cold POR-aligned reset-domain init; wraps only on cold POR (not on warm/fault per-domain reset). M02 is the SINGLE system-epoch owner. Broadcast to ALL 14 epoch consumers M03/M04/M06/M07/M08/M09/M10/M11/M12/M13/M14/M16/M17/M18 (C3K G5; M05 is NOT the source). See §7.** |
| **common_clock_loss_fatal_ref_o** | **out** | **1** | **ref_clk_i** | **por_n (cold-POR-clear only)** | **ref-domain common-mode clock-loss watchdog (M-04 Round C3D); see §9** | **sticky FATAL: latches when the shared PLL / clk_sys common-mode dies (heartbeat stops OR `locked` drops while armed). Lives in the always-on `ref_clk_i` (25 MHz) domain — the ONLY net upstream of the PLL — so it survives a total PLL/clk_sys loss that kills the M03 clk_sys-domain C-04 watchdog. ORs clocklessly into the top-level irq at M01 (see M01) and syncs back into clk_sys on recovery for M05.** |
| **pll_lock_timeout_fatal_ref_o** | **out** | **1** | **ref_clk_i** | **por_n (cold-POR-clear only)** | **ref-domain PLL lock-by-deadline FSM (M-03 Round C3F); see §10** | **sticky FATAL: latches when the shared PLL fails to assert `locked` within `PLL_LOCK_MAX_REF_CYCLES=130` ref_clk_i cycles of POR (cold-boot never-lock). ARMS at POR independent of `locked` (unlike §9 which arms only AFTER lock). Lives in the always-on `ref_clk_i` domain. ORs into the SAME existing clockless/unmaskable irq OR term as `common_clock_loss_fatal_ref_o` (NO new pad). Runtime lock-drop after a good lock is §9's job, not this port.** |

> The two `*_i_from_pll` rows are **internal instance-wire stubs** (direction =
> internal, driven by the `gpgpu_pll_wrapper` instance). They are listed here
> so the port contract is explicit; they do NOT appear on M02's external
> boundary and are NOT top-level chip pads. The prior M02 MAS listed
> `locked_i (from u_pll)` as an M02 input port — that row label was a direction
> defect and is SUPERSEDED 2026-07-11.

## 2. PLL/VCO topology + ratio (§4.2 of the G3 closure contract)

- Single shared PLL/VCO inside `gpgpu_pll_wrapper`.
- 25 MHz `ref_clk_i` → VCO → 4 independent `/N` dividers → all producing 500 MHz.
- Ratio: 25 MHz × 20 = 500 MHz (VCO frequency and divider ratio are internal to the blackbox; the frozen contract is only the port interface above).
- **`phase_relationship_guaranteed: false`** — although the 4 roots share one VCO (nominally phase-related at the VCO), they are routed through independent CTS trees and MMMC corners, so they are **treated as asynchronous-by-default** in the final SDC (`set_clock_groups -asynchronous`). No deskew is claimed at the baseline.
- Sim model: behavioral blackbox (`ifndef SYNTHESIS) — 25 MHz × 20 = 500 MHz modeled directly with a fixed `locked_o` settle delay (e.g. 32 ref_clk_i edges). No jitter/phase-noise/CTS-skew modeled in functional sim.
- Synthesis boundary: blackbox + `set_dont_touch` on every instance; Liberty stub for the macro port interface; the real PLL IP liberty + GDS slot in when OI-CLK-002 closes.
- **HARD RULE (§2a.6 of the parent contract)**: M02 MUST NOT derive 500 MHz from 25 MHz via synthesizable logic.

## 3. Architect outputs structured clock metadata only — NO Genus/Innovus commands, NO final SDC

Per policy SDC_OWNERSHIP, the architect supplies:
- `mas.json::clock_pad_mapping` (structured per-pad metadata)
- `mas.json::clock_domains[]` (structured per-domain metadata)
- This MAS port contract + the parent `clock_generation_and_test_clock_contract.md`

The final SDC (`create_clock -period 2.0`, `set_clock_groups -asynchronous`, …) is emitted by `bb-create-sdc` in the synthesis stage. The architect NEVER writes Genus/Innovus commands or final SDC.

## 4. Protocol / reset-epoch behavior
- Reset relation: `asynchronous_assert_synchronous_release` per domain (SYS-073).
- Release order (fixed): `ref_clk valid → clk_sys alive + rst_sys_n release → profile/identity lock → clk_hipi_sb alive → clk_hipi alive + rst_hipi_n release → sideband training → clk_mem alive + rst_mem_n release → DRAM repair/BIST/init → clk_gpgpu alive + rst_gpgpu_n release → data-plane enable`.
- Reset epoch: global on por_n; per-domain monotonic.

## 5. Key parameters / dependencies

- `NumDomains = 4`, `MinAssertCycles = 4`, `DrainTimeoutCycles = 16` (from cbb_reset_domain_controller signature).
- Dependencies (CBB instances — F-14: real instance params): `gpgpu_pll_wrapper` ×1 (clock-source macro); `cbb_reset_domain_controller` ×1 `#(NumDomains=4, MinAssertCycles=4, DrainTimeoutCycles=16)` (sequencer; drain/hold counters are internal to this frozen CBB — out of M02 edit scope); `cbb_reset_sync` ×4 `#(Stages=2)` (per-domain async-assert/sync-release); `cbb_sync_2ff` ×4 `#(Width=1)` (alive monitors; one crossing also reused for `locked`→ref `locked_ref_sync`).

## 6. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M02-F01 | SYS-071 | 4 functional roots sourced internally from gpgpu_pll_wrapper (not pads) |
| REQ-M02-F02 | SYS-073 | Reset sequence: async assert / per-domain sync release / fixed order |
| REQ-M02-F03 | SYS-074 | No plan selector / strap / CSR / runtime DVFS / live clock mux |
| REQ-M02-F04 | SYS-075 | 4 roots treated as async (set_clock_groups -asynchronous downstream); phase_relationship_guaranteed=false |
| REQ-M02-F05 | SYS-071 | gpgpu_pll_wrapper port interface frozen (clock_generation_and_test_clock_contract.md §2a) |
| REQ-M02-F06 | SYS-071 | M02 MUST NOT derive 500 MHz from 25 MHz via synthesizable logic (hard rule) |
| REQ-M02-F07 | SYS-015 | C-08/C-09: M02 owns + broadcasts current_epoch[15:0] to ALL 14 epoch consumers (C3K G5: M03/M04/M06/M07/M08/M09/M10/M11/M12/M13/M14/M16/M17/M18; M09/M12 consume on BOTH their domain sides; G3 Round A 2026-07-12 baseline was 8 rows, completed C3K) |
| REQ-M02-F08 | SYS-015 | partial H-04: release-sequencer fault-during-drain / alive-recover / order-blocked arcs each FATAL/watchdog-bounded (no undefined behavior) |
| REQ-M02-F09 | SYS-014 | **M-04 Round C3D**: ref_clk_i-domain common-mode clock-loss watchdog — detects shared-PLL / clk_sys death (heartbeat-stall OR locked-drop while armed) in the always-on ref domain; latches `common_clock_loss_fatal_ref_o` (sticky, cold-POR-clear); clockless OR into top irq. Covers the blind spot the M03 clk_sys-domain C-04 watchdog cannot (it dies with clk_sys). |
| REQ-M02-F10 | SYS-014 | **M-03 Round C3F/C3G**: ref_clk_i-domain PLL lock-by-deadline FSM — detects **cold-boot never-lock** (shared PLL dead from boot, `locked` never asserts). Arms at POR INDEPENDENT of `locked` (closing the §9 gap where the common-mode watchdog arms only AFTER lock). **Round C3G (M-03): the PLL_LOCK_WAIT out-transitions are a mutually-exclusive COMPLETE priority ladder — P1 `locked_ref_sync==1` (ANY count) → PLL_LOCK_OK; else P2 `count>=PLL_LOCK_MAX_REF_CYCLES=130` → PLL_LOCK_TIMEOUT_FATAL; else P3 count++. `locked` is tested BEFORE the deadline compare, so lock at the exact deadline (`count==130`) WINS (→ OK, not FATAL). No undefined `(locked==1 ∧ count>=130)` case, no inferred latch (see FSM §8.1a).** Latches `pll_lock_timeout_fatal_ref_o` (sticky, cold-POR-clear) only when the deadline is reached with lock still absent; ORs into the SAME existing clockless irq term (no new pad). ref_clk_i itself dying is out of on-chip synchronous scope (external board/host monitoring). See §10. |
| REQ-M02-F11 | SYS-014 | **C3G H-01.A / M-03**: M02 reset-sequencer fatal arcs (`order_blocked` / `alive_unrecoverable` / `fault_during_drain`, §8) are wired into the M02 first-fault **payload bundle** (real hold-until-ack leg toward the M05 aggregator, not YAML/abstract-only): `m02_first_fault_code_o=0x6B` RESET_SEQ_ORDER_BLOCKED, `m02_first_fault_reqid_o=0xFA` reset_sequencer, `addr=0`, `syndrome={which_domain, fault_during_drain, alive_unrecoverable, order_blocked}` (arch_spec/ID/error_code.yaml fault_code_numeric_map + requester_id_map.yaml). `reset_cause[7:0]` filled from M02-owned `m02_reset_cause_o` (§7 enum); `event_epoch` = M02's own `current_epoch_o` stamped at fault time. Payload held stable until M05 ack (`assert_m02_first_fault_payload_hold_until_ack`). 0x64/0x65 (reqid 0xF0) clock/PLL legs unchanged. |

## 7. Epoch source + distribution topology (C-08/C-09 source side; G3 Round A 2026-07-12)

**Counter**: `current_epoch_q[15:0]`, in clk_sys domain, reset value `16'h0001` on cold POR (epoch 0 reserved as "uninitialized").

**Increment rule**:
- `current_epoch_q` increments by 1 **exactly once per cold-POR-aligned boot**, at the cycle the clk_sys domain first reaches `StateRun` after cold POR (i.e. when M02's own release sequencer releases clk_sys).
- It does **NOT** increment on per-domain warm sw_reset, fault_reset, or any sub-domain reset.
- It does **NOT** increment on M03 LOCKED_FAIL_STOP entry (epoch is preserved across fail-stop so a post-mortem can identify the dead epoch).
- Wrap policy: **wraps only on cold POR**. With a 16-bit counter and one increment per cold-POR boot, this is effectively non-wrapping in any realistic service life; if a wrap somehow occurred it would still be cold-POR-aligned (the next cold POR resets to 0x0001). A non-POR wrap is treated as a fatal first-fault.

**Output port**: `current_epoch_o[15:0]` driven directly from `current_epoch_q` (no further registration; consumer side is responsible for any per-domain 2ff sync because all consumers are in different roots than clk_sys except M03/M08).

**Distribution table** (M02 fan-out; M02 owns the single source `current_epoch_o`, each consumer reads its copy through the listed path. **C3K G5: completed to ALL 14 real epoch consumers** — every module that declares a `current_epoch*_i` input. M09/M12 each consume on BOTH their clock-domain sides; the non-clk_sys consumers receive the epoch via the existing domain-safe handoff each module already documents, NOT a new primitive):

| Consumer | Consumer domain | Epoch port on consumer | M02 distribution path | Sync at consumer? |
|---|---|---|---|---|
| M03 local_system_controller | clk_sys | `m02_current_epoch_i[15:0]` | direct (same clk_sys as M02) | No (same domain) |
| M04 security_policy_agent | clk_sys | `current_epoch_i[15:0]` | direct (same clk_sys as M02) | No (same domain; C3H F-03 event-epoch source) |
| M06 ctrl_ingress_mux | clk_sys | `current_epoch_i[15:0]` | direct (same clk_sys as M02) | No (same domain; C3H F-03 event-epoch source) |
| M07 axil_ctrl_fabric_1m2s | clk_sys | `current_epoch_i[15:0]` | direct (same clk_sys as M02) | No (same domain; C3I F-03 event-epoch source) |
| M08 gpgpu_subsystem_wrapper | clk_gpgpu | `current_epoch_i[15:0]` | M02 → top epoch bus → M08 (Domain 4 owns M08 side) | Yes — 2ff in clk_gpgpu |
| M09 gpgpu_mem_cdc_bridge | clk_gpgpu + clk_mem | `current_epoch_gpgpu_i[15:0]` (clk_gpgpu) + `current_epoch_mem_i[15:0]` (clk_mem) | M02 → top epoch bus → M09 per-side (Domain 1/4) | Yes — 2ff on each side (M09 stamps each side from its own synced copy; cross-domain forwarding is via M09's own CDC FIFO epoch carry) |
| M10 axi_mem_fabric_2m1s | clk_mem | `m0_epoch_i[15:0]`, `m1_epoch_i[15:0]` (per-master tags) + `current_epoch_i[15:0]` (fabric reset-epoch stamp) | M02 → top epoch bus → M10 | Yes — 2ff in clk_mem |
| M11 hipi_endpoint | clk_hipi | `current_epoch_hipi_i[15:0]` | M02 → top epoch bus → M11 via the existing domain-safe epoch-handoff/2ff path (Domain 3 owns M11 side; C3I F-01 SYSTEM epoch, distinct from M11-local `link_epoch_q`) | Yes — 2ff in clk_hipi |
| M12 hipi_mem_cdc_bridge | clk_hipi + clk_mem | `current_epoch_hipi_i[15:0]` (clk_hipi) + `current_epoch_mem_i[15:0]` (clk_mem) | M02 → top epoch bus → M12 per-side (Domain 1/3) | Yes — 2ff on each side (stamps before its CDC FIFO epoch carry) |
| M13 hipi_ctrl_cdc_bridge | clk_hipi ↔ clk_sys | `current_epoch_hipi_i[15:0]` (clk_hipi request side) + `current_epoch_sys_i[15:0]` (clk_sys response side) (C-05) | M02 → top epoch bus → M13 per-side | Yes — 2ff on the clk_hipi side; clk_sys side is same-domain (no extra sync) |
| M14 dram_stack_controller | clk_mem | `current_epoch_i[15:0]` | M02 → top epoch bus → M14 (Domain 1) | Yes — 2ff in clk_mem (C3H F-03 event-epoch source) |
| M16 jtag_tap_debug_gateway | TCK + clk_sys | `current_epoch_i[15:0]` on clk_sys side (C-06) | M02 → top epoch bus → M16 clk_sys side | Yes — 2ff in clk_sys |
| M17 dft_scan_mbist_controller | functional | `current_epoch_i[15:0]` | M02 → top epoch bus → M17 (functional domain) | Yes — 2ff in M17's functional domain (C3H F-03 event-epoch source) |
| M18 multidie_stack_test_wrapper | scan_clk | `current_epoch_i[15:0]` | M02 → top epoch bus → M18 (scan_clk domain) | Yes — 2ff in scan_clk (C3H F-03 event-epoch source) |

The 2ff sync at each non-clk_sys consumer is owned by the consumer's domain owner (Domain 1/3/4); M02 only drives the single source. For the CDC-bridge consumers (M09/M12) the epoch is additionally carried across their own CDC FIFO payloads (the epoch-carry sideband each already documents) — M02 introduces NO new multibit synchronizer. AXI sideband carries epoch[15:0] for M10 scoreboard tagging (see M10 MAS §2 + FSM §6 — packed per `axi4_1024_project.yaml`, Domain 1 owns the manifest).

## 8. Release-sequencer fault / reset arcs (partial H-04; G3 Round A 2026-07-12)

The release sequencer is a digital state machine on top of `cbb_reset_domain_controller`. Three previously-undefined arcs are now defined (see FSM.md §5 for the per-domain arc table):

1. **Fault-during-drain** (sequencer fault while `StateDrain` is waiting for `domain_idle_i[d]`): the per-domain sequencer transitions `StateDrain → StateAsserted` immediately with `fault_cause_o[fault_during_drain]=1`, raises first-fault to M05 with the current epoch tag, and proceeds to `StateRun` only if alive-monitor recovers; otherwise it holds in `StateAsserted` and M03 sees a stuck `busy_o[d]=1` which its C-04 watchdog (256 cycles) will escalate to `LOCKED_FAIL_STOP`. No undefined state.

2. **Alive-recover** (clock was dead, then comes back): the sequencer in `StateAsserted` waits for `alive_o[d]==1` continuously for `MinAssertCycles` before releasing. If `alive_o[d]` toggles again during the hold, the hold counter resets. After `AliveRecoverMaxRetries=3` failed recovery attempts (counter `recover_retry_count_q[d][2:0]` 3-bit, compare `>= 3'd3`, saturating no-wrap — F-12 Round C3H; **C3I F-12: widened [1:0]→[2:0] / 2'd3→3'd3 for threshold headroom, `2^3=8>3`**) the sequencer escalates to forced `fault_cause_o[alive_unrecoverable]=1` → M05 first-fault → M03 LOCKED_FAIL_STOP via C-04. Bounded; no infinite retry.

3. **Order-blocked escalation** (release order dependency stuck because an upstream domain never reaches StateRun): per-domain sequencer has a `ReleaseOrderTimeoutCycles=64` guard (counter `order_wait_count_q[d][6:0]` 7-bit, compare `>= 7'd64`, saturating no-wrap — F-12 Round C3H). If domain `d` cannot start its `StateAsserted → StateRun` release because the prior domain in the fixed order (sys→hipi→mem→gpgpu) has not signaled `ready_to_release[d]` within `ReleaseOrderTimeoutCycles`, the sequencer escalates `fault_cause_o[order_blocked]=1` → M05 first-fault → M03 LOCKED_FAIL_STOP. **RVC-07 (G3 Round C2 2026-07-12): in addition to the M05/M03 report, M02 itself asserts a LOCAL latched terminal — `order_blocked_fatal_o[d]=1` — observable directly, independent of whether the M03/M05 path acts.** This guarantees no silent POR hang if M03/M05 is jammed. The latch clears on cold-POR or when the upstream domain finally reaches StateRun (releasing the block). Bounded; no deadlock. See FSM.md §5 + `assert_m02_order_blocked_local_terminal_observable_14`.

**Port addition (RVC-07 mirror, G3 Round C2 2026-07-12)**: `order_blocked_fatal_o[(NumDomains-1):0]` — 4-bit per-domain latched order-blocked fault output to M05/top telemetry. `order_blocked_fatal_o[d]` latches high on `order_wait_count_q[d] >= ReleaseOrderTimeoutCycles (7'd64)` expiry for domain `d` (F-12 Round C3H: 7-bit counter, `>=` compare, saturating no-wrap); clears on cold-POR or upstream release.

All three arcs tag the first-fault record with the current `current_epoch_o` so post-mortem dumps know the epoch at fault onset.

**C3G H-01.A — reset-sequencer faults ARE a first-fault payload leg (not YAML-only):** the three release-sequencer fatal conditions (`order_blocked_fatal_o`, `alive_unrecoverable_fatal_o`, `fault_during_drain_fatal_o`) are wired into the M02 first-fault **payload bundle** (§1 leg rows), not merely reported abstractly "to M05". When any of the three latches, M02 drives a real hold-until-ack payload toward the M05 aggregator:
- `m02_first_fault_code_o = 0x6B` RESET_SEQ_ORDER_BLOCKED (arch_spec/ID/error_code.yaml fault_code_numeric_map).
- `m02_first_fault_reqid_o = 0xFA` reset_sequencer (arch_spec/ID/requester_id_map.yaml non_transaction_log_only_reqid; reserved non-transaction log code, never an AXI ID).
- `m02_first_fault_addr_o = 0` (no faulting address).
- `m02_first_fault_syndrome_o = {which_domain[3:0], fault_during_drain, alive_unrecoverable, order_blocked, ...}` — which arc + which domain.
- `reset_cause[7:0]` filled from `m02_reset_cause_o` (M02 is the owner; §7 enum drives `fault_reset` for a sequencer-fatal record).
- `event_epoch[15:0]` = M02's own `current_epoch_o` stamped at fault time (M02 is the `current_epoch_o` source, M02 MAS §7 epoch distribution).

The three per-domain LOCAL `*_fatal_o` latches (belt-and-suspenders local terminals, §5) REMAIN independent of M05 observability; the first-fault payload leg is the aggregated escalation into the M05 record. Payload is held stable until ack — `assert_m02_first_fault_payload_hold_until_ack`. The clock/PLL faults (`0x64`/`0x65`, reqid `0xF0`) are unchanged (§9/§10).

## 9. Ref-domain common-mode clock-loss watchdog (M-04 Round C3D 2026-07-12)

**Problem (review M-04)**: M02 has a SINGLE shared `gpgpu_pll_wrapper` (one VCO + 4 dividers) feeding all 4 roots including clk_sys. The C-04 heartbeat/drain watchdog owned by M03 lives in the **clk_sys domain**, so a shared-PLL failure (or any common-mode loss of clk_sys itself) stops the very clock the C-04 watchdog runs on — it cannot fire. This is a common-mode blind spot. The fix places an independent watchdog in the `ref_clk_i` domain, the only truly-always-on net (external 25 MHz reference, UPSTREAM of the PLL).

**Mechanism**:
1. **Heartbeat generation (clk_sys domain)**: a low-speed divider off clk_sys produces a heartbeat toggle `heartbeat_sys_q` with `HEARTBEAT_DIV=64` (i.e. one toggle every 64 clk_sys cycles). This is a normal clk_sys-domain divider output; it stops toggling the instant clk_sys dies.
2. **Crossing into ref domain (clk_sys → ref_clk_i, 2FF)**: `heartbeat_sys_q` is synchronized into the `ref_clk_i` domain via a 2FF synchronizer (`cbb_sync_2ff`), producing `heartbeat_ref_sync`. Edge-detect in the ref domain yields `heartbeat_toggle_seen_ref`. (This crossing is documented in the CDC matrix — clk_sys→ref_clk_i 2FF.)
3. **Arming (avoid boot false-fire)**: the ref-domain watchdog is **armed** only after BOTH (a) PLL `locked` (the `locked_i_from_pll` wire, 2ff-synced into ref domain as `locked_ref_sync`) is observed high, AND (b) at least one initial `heartbeat_toggle_seen_ref` has been seen. Before arming (during boot / pre-lock) it cannot fire.
4. **Detection (once armed)**: a ref-domain down-counter `hb_watchdog_count_q` (reset to 16 on each `heartbeat_toggle_seen_ref`) decrements every `ref_clk_i` cycle. If **16 consecutive ref_clk_i cycles** elapse with no heartbeat toggle (counter reaches 0), OR `locked_ref_sync` drops while armed, the watchdog latches the sticky fatal.
5. **Sticky latch**: `common_clock_loss_fatal_ref_q` sets on the detection condition and is **cold-POR-clear only** (`por_n_i==0`); no warm reset, sw_reset, or fault_reset clears it. Driven out on `common_clock_loss_fatal_ref_o`.
6. **Observability**:
   - **Clockless irq path**: `common_clock_loss_fatal_ref_o` ORs into the top-level `irq` pad COMBINATIONALLY at the M01 pad boundary (see M01 MAS §), bypassing IRQ_MASK, so it is externally observable even when clk_sys is fully stopped. This adds NO new top-level pad.
   - **clk_sys recovery path**: on recovery (clk_sys returns), the sticky bit is also 2ff-synced BACK into clk_sys as `common_clock_loss_fatal_sys` for M05 first-fault / status recording. The pad assertion does NOT depend on this sync (it is purely for post-recovery telemetry).

**Coverage division (explicit)**: M03 C-04 (clk_sys-domain heartbeat/drain watchdog) = **per-domain** clock loss (one of clk_gpgpu/clk_mem/clk_hipi dies while clk_sys survives). M02 ref-domain watchdog = **shared-PLL / clk_sys common-mode** loss (clk_sys itself, or the whole PLL, dies). The two are complementary and non-overlapping.

**Parameters**: `HEARTBEAT_DIV=64` (clk_sys heartbeat period), `HB_WATCHDOG_REF_CYCLES=16` (ref_clk_i cycles of no-toggle before fatal). CBB: `cbb_sync_2ff` ×2 (heartbeat crossing + locked crossing into ref; recovery crossing back into clk_sys). See datapath.md §, FSM.md §, verification.md §, DFT.md §.

## 10. Ref-domain PLL lock-by-deadline watchdog (M-03 Round C3F 2026-07-13)

**Problem (review M-03)**: The §9 common-mode watchdog ARMS only after BOTH `locked_ref_sync==1` AND ≥1 heartbeat toggle are observed (FSM §7 WD_DISARMED→WD_ARMED), with an assertion (`assert_m02_common_loss_no_false_fire_pre_arm_17`) that it CANNOT fire pre-arm. That correctly prevents boot false-fire, but it creates a hole: if the shared `gpgpu_pll_wrapper` PLL is **DEAD from cold boot** and never locks, `locked` stays 0, `clk_sys` never toggles, the §9 watchdog stays **DISARMED forever**, and it can never latch a fatal → a **silent no-boot with no in-chip fail-stop**. OI-M02-BOOTSTRAP (H-04) documented the bootstrap *escape* assuming lock eventually happens; it did not cover never-lock.

**Mechanism**:
1. **Lock-by-deadline FSM (ref_clk_i domain)**: a small FSM (FSM.md §8) clocked by the always-on 25 MHz `ref_clk_i` (upstream of the PLL). It ARMS at POR **unconditionally** — NOT gated by `locked` — which is the key difference from §9.
2. **Deadline counter**: `pll_lock_deadline_count_q[7:0]` (8-bit; `2^8=256 > 130`, so it reaches the deadline exactly with headroom, no wrap) increments every `ref_clk_i` cycle from POR; the deadline compare is `>= PLL_LOCK_MAX_REF_CYCLES=130` (`>=`, not `==`), saturating/no-wrap (F-12/F-11 convention). `locked_o` is 2FF-synced into the ref domain as `locked_ref_sync` (reusing the §9 `locked` crossing — no new PLL port, no new crossing).
3. **Deadline constant** `PLL_LOCK_MAX_REF_CYCLES = 130` ref_clk_i cycles — DERIVED (see FSM §8.1): `32` ref-edge behavioral settle (clock_generation_and_test_clock_contract.md §2a.4 + MAS §2) × 4 engineering guard + 2 (2FF sync/observation margin) = 130 (= 5.2 µs @ 25 MHz). `32` is a Phase-A behavioral placeholder, not a real PLL electrical spec; re-derive from the real IP lock time under OI-CLK-002.
4. **Detection (mutually-exclusive COMPLETE priority — Round C3G M-03)**: the PLL_LOCK_WAIT out-transitions form a complete priority ladder that tests `locked` BEFORE the deadline, so lock at the exact deadline wins (see FSM §8 + §8.1a):
   - **PRIORITY 1** — `locked_ref_sync==1` at **ANY** `count` (including `==130` and beyond) → PLL_LOCK_OK, no fatal (covers normal, late-lock, AND lock-at-exact-deadline — **lock-wins-at-exact-deadline**).
   - **PRIORITY 2** — else if `locked_ref_sync==0` AND `count >= PLL_LOCK_MAX_REF_CYCLES (130)` (`>=`, not `==`, and `2^8=256>130`) → PLL_LOCK_TIMEOUT_FATAL.
   - **PRIORITY 3** — else (`locked_ref_sync==0` AND `count < 130`) → stay PLL_LOCK_WAIT, `count++`.

   This closes the pre-C3G `(locked==1 ∧ count>=130)` undefined hole (no inferred latch). Bindable: `assert_m02_pll_lock_at_exact_deadline_wins` + `assert_m02_pll_lock_wait_full_case_complete`.
5. **Sticky latch**: `pll_lock_timeout_fatal_ref_q` sets and is **cold-POR-clear only** (`por_n_i==0`); no warm/sw/fault reset clears it. Driven out on `pll_lock_timeout_fatal_ref_o`.
6. **Observability (NO new pad)**: `pll_lock_timeout_fatal_ref_o` ORs into the **EXISTING** clockless/unmaskable top-level `irq` OR term at M01 — the SAME path already used by `common_clock_loss_fatal_ref_o` (M01 MAS.md:31,39). `irq = irq_masked_clk_sys | common_clock_loss_fatal_ref | pll_lock_timeout_fatal_ref`. This adds NO top-level pad (`aggregate_top_level_pin_count` = 2645 unchanged). The M01-side OR-term addition is main-agent-owned integration.

**Coverage division (explicit, now three-way)**:
- **M03 C-04** (clk_sys-domain heartbeat/drain watchdog) = **per-domain** clock loss (a non-sys root dies while clk_sys survives).
- **M02 §9 ref-domain common-mode watchdog** = **shared-PLL / clk_sys common-mode loss AFTER a good lock** (arms only post-lock).
- **M02 §10 ref-domain lock-by-deadline watchdog** = **cold-boot never-lock** (PLL dead from boot, arms at POR independent of lock). §10 hands off to §9 once lock is first observed; runtime lock-drop is §9's job (no duplication).

**Reference-input boundary (explicit)**: `ref_clk_i` itself dying (the external 25 MHz reference input failing) is NOT detectable by any on-chip synchronous logic — nothing clocks — and is the responsibility of **external board/host monitoring**. This boundary is registered as the acknowledged limit of on-chip coverage, not a design defect.

**Parameters**: `PLL_LOCK_MAX_REF_CYCLES=130` (ref_clk_i cycles from POR to lock deadline; DERIVED per FSM §8.1). Counter `pll_lock_deadline_count_q[7:0]`. Reuses the §9 `cbb_sync_2ff` `locked` crossing into the ref domain (no new CBB, no new PLL port). See datapath.md §, FSM.md §8, verification.md §, DFT.md §.
