---
title: "Control-plane watchdog / timeout constants — frozen index"
revision: "arch-v2-g3-round-c3c-2026-07-12"
status: complete
scope: "Documentation index ONLY. Each module MAS remains the authority for its own constant."
---

# Control-plane timeout constants (frozen index)

This is a single frozen index of every control-plane watchdog / timeout in the
`gpgpu_chiplets` design, with its owning module and value. It is a
**documentation index** for cross-checking; each module's MAS/FSM remains the
**sole authority** for its own constant. If a value here disagrees with the owning
module MAS, the module MAS wins and this table MUST be corrected.

| Owning module | Constant | Value | Clock domain | Source of truth |
|---|---|---|---|---|
| M02 clock_reset_manager | `ReleaseOrderTimeoutCycles` | 64 | clk_sys (release sequencer) | M02 FSM §5 (order_blocked arc) |
| M02 clock_reset_manager | `AliveRecoverMaxRetries` | 3 (retries) | per-domain (alive_recover arc) | M02 FSM §5 (alive_recover arc) |
| M02 clock_reset_manager | `DrainTimeoutCycles` | 16 (per-domain drain) | per-domain | M02 FSM §2/§5 |
| M02 clock_reset_manager | `HB_WATCHDOG_REF_CYCLES` (M-04 common-mode clock-loss watchdog) + `HEARTBEAT_DIV` | 16 (ref_clk cycles, no-heartbeat) / 64 (clk_sys heartbeat divisor) | ref_clk (25 MHz always-on, upstream of PLL) | M02 FSM §7 / MAS §9 |
| M03 local_system_controller | `RecoveryDrainTimeoutCycles` (C-04 drain/heartbeat watchdog — PER-DOMAIN loss scope, clk_sys alive) | 256 | clk_sys (monitor; dies with clk_sys) | M03 FSM §4 / §4.1 / MAS §3 |
| M06 (control/drain) | `DRAIN_TIMEOUT_CYCLES` | 64 | control | M06 MAS |
| M07 axil_ctrl_fabric | watchdog | 256 | clk_sys | M07 MAS |
| M08 gpgpu_subsystem_wrapper | launch `WATCHDOG_CYCLES` | 1_000_000 (2 ms @ 500 MHz) | clk_gpgpu | M08 MAS §6/§9 |
| M08 gpgpu_subsystem_wrapper | `ARMED_TIMEOUT` | 64 | clk_gpgpu | M08 MAS §5/§9 |
| M08 gpgpu_subsystem_wrapper | `DONE_HOLD_CYCLES` | 1024 | clk_gpgpu | M08 MAS §5/§9 |
| M10 (data-plane fabric) | service-timeout | 1024 | data-plane | M10 MAS |
| M10 (data-plane fabric) | WLAST-stall timeout | 256 | data-plane | M10 MAS |
| M11 (HIPI link) | `LINK_DOWN_RECOVERY_TIMEOUT` | 8192 | clk_hipi | M11 MAS |
| M09 (gpgpu_mem_cdc_bridge) | drain | 1088 (Round C3D; = 1055 + 33 margin) | CDC | M09 MAS |
| M12 (mem/data CDC) | drain | 1088 (Round C3D; = 1055 + 33 margin) | CDC | M12 MAS |
| M15 (DRAM timing) | `tRFC` | 32 (Phase-A placeholder) | clk_mem | M15 MAS |

Notes:
- **M03 C-04 watchdog runs in the clk_sys monitor domain** and is the backstop for a
  truly-clock-dead **per-domain** sub-case (a non-sys root dies while clk_sys survives;
  M02 §5 alive_recover) — see M03 FSM §4.1 +
  `assert_m03_c04_heartbeat_timeout_to_locked_fail_stop`. **SCOPE NARROWED (Round C3D
  M-04): C-04 does NOT cover the shared-PLL / clk_sys common-mode loss (its counter stops
  when clk_sys dies); that case is covered by the M02 ref_clk-domain watchdog
  (`HB_WATCHDOG_REF_CYCLES`, M02 FSM §7 / MAS §9), which drives
  `common_clock_loss_fatal_ref_o` and ORs clocklessly into the top irq pad.**
- M08's launch watchdog (`WATCHDOG_CYCLES = 1_000_000`) is the largest control-plane
  timeout (frozen 2026-07-11, 2 ms @ 500 MHz, SYS-013).
- M09/M12 drain = 1088 is the Round C3D H-03 frozen value (= 1055 modeled worst case + 33 implementation margin; supersedes the withdrawn 1032/1056/1860/7428); confirm against those module MAS.
- M15 `tRFC = 32` is a Phase-A placeholder and is expected to be re-derived from the
  real DRAM timing model in a later phase.
