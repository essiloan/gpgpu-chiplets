---
title: axi-lite-master-cdc-mailbox-admission-must-gate-on-mailbox-src-idle
type: lesson-note
status: draft
scope: Babel/cadence_harness
source_links:
  - "local:designs/gpgpu_chiplets/rtl_artifact.json"
source_quality: internal-derived
last_verified: 2026-07-21
flow_stages: [rtl]
topic_tags: [area/digital-ic-design, kind/pitfall, stage/rtl]
confidence: high
design: gpgpu_chiplets
kind: pitfall
stage: rtl
captured_at: "2026-07-21T19:13:27.806131+00:00"
---

## Symptom
An AXI-Lite single-outstanding master that delegates the request to an async clock-domain via a toggle-handshake mailbox (cbb_req_ack_sync pattern) drops the second transaction of a fast-back-to-back sequence and emits a spurious drain_abort / first-fault event.

## Root cause
The slave-port `s_axil_*_ready` combinational assign was gated only on the local FSM state (`mstate == MS_IDLE`), not on the request mailbox's source-side idle. The FSM re-arms within 1 cycle of receiving the response from the response mailbox, but the request mailbox's `toggle_ack` round-trip takes 2-3 cycles more. If a second AXI request arrives in that window, the FSM admits it, pulses `req_valid_hipi` again, and overwrites `data_latch` before the previous round-trip has completed — losing the first request's data and triggering a drain_abort timeout that the design interprets as a hang/fault.

## Fix
Gate every `s_axil_*_ready` on the request mailbox's `src_idle`:

```systemverilog
wire src_idle = (toggle_src == toggle_ack_src_sync[SYNC_STAGES-1]);
assign s_axil_aw_ready = (mstate == MS_IDLE) && !s_axil_ar_valid && u_req_mbox.src_idle;
assign s_axil_w_ready  = (mstate == MS_WRITE) && u_req_mbox.src_idle;
assign s_axil_ar_ready = (mstate == MS_IDLE) && !s_axil_aw_valid && u_req_mbox.src_idle;
```

## Why formal was load-bearing
A directed TB with a negedge-sampled AXI driver cannot reproduce the perfect-edge race the FPV engine finds (8-cycle CEX on `req_valid_hipi |=> (!req_valid_hipi) until rsp_received_hipi`). The structural gate is proven-correct via the AXI-bound property `P_gate_admission_req_mailbox_ready` (PROVEN, no bound, engine N): AXI admission implies `u_req_mbox.src_idle`, therefore `req_valid_hipi` cannot fire while `src_idle=0`, therefore the data-overwrite window is unreachable from the AXI slave port.

## Applies when
- An AXI-Lite (or AXI) single-outstanding master bridges to another clock domain through a handshake-based mailbox (toggle or req/ack).
- The slave-port ready depends only on a local FSM, not on the mailbox's source-side idle.
- A fast-back-to-back request pattern (write-then-read, or back-to-back writes with a fast B) is legal stimulus.

## Do not
- Do not gate `s_axil_*_ready` on the response mailbox's idle — the response mailbox is independently pipelined and gating on it serializes the AXI plane unnecessarily.
- Do not rely on a dynamic TB alone to validate the race; this class of bug is dynamic-TB-missed and formal-TB-caught.

## Evidence
- Defect specification: designs/gpgpu_chiplets/.handoff/rtl-needs-fix.md (DEFECT set found by FPV in the M5-closure micro-round)
- Fix site: designs/gpgpu_chiplets/rtl/ctrl/hipi_ctrl_cdc_bridge.sv:311-320
- FPV proof: designs/gpgpu_chiplets/rtl/ctrl/M13_repro_RTL-C-0021/formal/logs/job_logs/fpv-m13-current-RTL-C-0021.stdout.log (P_gate_admission_req_mailbox_ready PROVEN)
- Mutation suite: M5_overwrite_outstanding = PASS(TB-missed), unobservable at the AXI boundary after the gate
- Sealed candidate: RTL-C-0021 (digest d-7aeed6c667c25b6d7d5fa645)
