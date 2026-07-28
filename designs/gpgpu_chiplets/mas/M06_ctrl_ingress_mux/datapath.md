---
title: "M06 ctrl_ingress_mux — Datapath"
module_id: M06
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-drain-timeout-fatal"
---

# M06 ctrl_ingress_mux — Datapath

## 1. Pipeline / latency: 1-cycle mux register + drain counter (`drain_count_q`, 7-bit; Round B).
## 2. Critical path: owner decode + AXI-Lite mux select + DRAIN_TIMEOUT compare (<0.4 ns); Round B adds a 7-bit decrement+compare on the drain counter — well inside the clk_sys budget.
## 3. Queue/buffer: none (pure mux + state + drain_count_q).
## 4. CDC FIFO params: none.
## 5. Data/control/test: control plane only.
## 6. Round B additions
- `drain_count_q[6:0]` — reload=DRAIN_TIMEOUT_CYCLES(64); decrement-on-stay in DRAIN_FOR_SWITCH.
- `fatal_drain_stuck_q` — sticky; cleared ONLY by cold-POR (por_ni==0). NOT cleared by warm/sw reset.
- `target_owner_q` — latched at DRAIN_FOR_SWITCH entry; selects HIPI/JTAG on successful drain.
- FATAL_DRAIN_STUCK drives `fabric_axil_s_*_o` to DECERR (decode error on any AW/AR) so the control fabric cannot be wedged silently — backpressure is reported as DECERR, not as a hung valid.
