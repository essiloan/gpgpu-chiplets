---
title: "M01 gpgpu_chiplet_top — FSM"
module_id: M01
status: complete
revision: "mas-v3-g3-completion-round"
---

# M01 gpgpu_chiplet_top — FSM

M01 has NO FSM of its own — it is a structural top that wires M02..M18 together and forwards reset/clock-alive signals. The boot/reset coordination FSM is owned by M03 (local_system_controller) which drives the data-plane-firewall-enable handoff to M01 via a single CSR bit.

## 1. M01 helpers (stateless)

| Helper | Role | FSM? |
|---|---|---|
| top_clock_reset_wiring | Fan out 4 roots + 4 resets from M02 | NO |
| top_data_plane_firewall_enable | CSR-gated (M05 bit) AND-release: data_plane_enable = sys_boot_done AND dram_init_done AND hipi_link_ready | NO (combinational AND of sticky CSR bits) |
| top_reset_sequencer_handoff | Handshake to M02 release sequencer (drain-before-assert monitoring) | NO |
| top_irq_or (M-04 Round C3D + M-03 Round C3F) | Combinational OR into the `irq` pad: `irq = irq_masked_clk_sys \| M02.common_clock_loss_fatal_ref_o \| M02.pll_lock_timeout_fatal_ref_o`. The two ref-domain terms are UNMASKABLE (bypass IRQ_MASK) and clockless (no clk_sys flop in path): `common_clock_loss_fatal_ref_o` covers runtime common-mode PLL/clk_sys loss AFTER a good lock; `pll_lock_timeout_fatal_ref_o` (C3F/M-03) covers cold-boot never-lock (PLL dead from boot, clk_sys never toggles). Both sources are internal M02 ref-domain sticky nets, NOT top-level input pads (so no input-pad→output-pad combinational path — assert_m01_top_no_combinational_io_path_1 preserved). No new pad (`aggregate_top_level_pin_count`=2645 unchanged). | NO (combinational OR) |

## 2. State model (delegated)

- System boot / activity / link / lifecycle state machines are owned by M03 (system_activity), M11 (hipi_link), M04 (security_lifecycle). M01 instantiates those modules and connects their state outputs; it does not own a separate top-level state register.

## 3. Invariants

- `data_plane_enable` is only asserted after `M03.sys_boot_done && M14.dram_init_done && M11.link_ready` (per boot sequence).
- `por_n` async-asserts ALL functional resets via M02; M01 only routes `por_n` to M02.rst_n_i.
- No combinational path from any top-level input pad to any top-level output pad (SYS-055 lint-enforced). **Note (M-04 Round C3D)**: the clockless irq OR term is sourced from an INTERNAL M02 ref-domain sticky net (`common_clock_loss_fatal_ref_o`), not from a top-level INPUT pad, so it does not create an input-pad→output-pad combinational path and does not violate this invariant.
