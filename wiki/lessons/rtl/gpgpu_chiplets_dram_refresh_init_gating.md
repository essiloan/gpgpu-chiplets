---
title: "DRAM refresh timer and overdue signals must be gated during init/reset states"
kind: pitfall
stage: rtl
design: gpgpu_chiplets
flow_id: RTL-gpgpu_chiplets-1784195316
date: 2026-07-16
---
# DRAM refresh timer and overdue signals must be gated during init/reset states

## Context
gpgpu_chiplets RTL-C-0008 defect F-WP-DRAM-INIT-DEADLOCK (HIGH), found by WP-DRAM
verification run VERIF-gpgpu_chiplets-1784175968.
M14 (dram_stack_controller) and M15 (dram_stack_blackbox) ran the refresh
deadline timer unconditionally from reset. REFRESH_DEADLINE=3900 cycles was
less than the init completion threshold (~4094 cycles), so refresh_overdue
saturated during initialization before READY was asserted. This caused an
immediate BS_FAILED / EPOCH_DRAIN abort on every cold bring-up — DRAM never
served traffic.

## Root cause
The refresh scheduler did not check whether the controller was in ST_INIT or
ST_RESET before counting toward REFRESH_DEADLINE. Timer debt accumulated during
init with no mechanism to drain it.

## Rule
Refresh timers (and all deadline/debt counters tied to operational assertions)
MUST be held at zero or reset while the controller FSM is in any non-operational
state (ST_INIT, ST_RESET, ST_POWER_DOWN, etc.). Gate the counter enable:

  // Correct: gate refresh counting on operational state
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || state_q inside {ST_INIT, ST_RESET})
      refresh_timer_q <= '0;
    else
      refresh_timer_q <= refresh_timer_q + 1'b1;
  end

  assign refresh_overdue = (state_q != ST_INIT) && (state_q != ST_RESET)
                           && (refresh_timer_q >= REFRESH_DEADLINE);

## Generalization
Any "deadline exceeded" flag that triggers a fatal/abort path MUST be gated so
it cannot fire before the subsystem has completed its bring-up sequence. Verify
that THRESHOLD > worst-case init cycles with margin (>=2x). Formal property:
  P_DRAM_INIT_PROGRESS: during ST_INIT, refresh_overdue must remain 0.

## Review check
Audit every fatal-escape counter: confirm the counter is gated (not merely held
below threshold) during init/reset, and that THRESHOLD > max_init_cycles with
a documented margin.
