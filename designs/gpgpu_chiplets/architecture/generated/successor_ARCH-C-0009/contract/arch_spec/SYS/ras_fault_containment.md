---
title: "RAS Fault Containment (taxonomy + boundaries + counters + recovery)"
type: architecture-contract
status: authoritative
created: 2026-07-11
updated: 2026-07-11
revision: "arch-v2-g2-strict-rebuild"
parent_authority: "system_architecture.md"
normative_sources:
  - "designs/gpgpu_chiplets/idea/04-lifecycle-security-ras-and-dft.md §RAS and fault containment"
  - "designs/gpgpu_chiplets/idea/07-requirements-artifacts-gates-and-risks.md SYS-010, SYS-015, SYS-016, SYS-038"
owning_sys_ids: [SYS-010, SYS-015, SYS-016, SYS-038]
owner_role: system_architect
verification_method:
  - "fault injection per category"
  - "drain/cancel/poison on reset"
  - "thermal/fault model simulation"
  - "first-fault record retention test"
  - "recovery timeout escalation test"
implementation_status: authoritative
evidence_status: architecture-target
---

# RAS Fault Containment

## 1. Error taxonomy

| Category | Examples | Response |
|---|---|---|
| Correctable data | SRAM/DRAM-model correction, D2D CRC retry success | counter + optional interrupt threshold |
| Uncorrectable data | DRAM-model fatal, D2D retry exhausted, illegal packet decode | poison/error response, first-fault, requester interrupt or link degrade |
| Protocol | illegal burst, ID reuse, ordering violation, unexpected response | bridge halt/drain, error response, fatal if unrecoverable |
| Security | unauthorized aperture, debug unlock fail, illegal lifecycle transition | alert escalation, audit, data-plane lockout, scoped reset |
| Thermal/power | hotspot, VR droop, PDN noise, emergency shutdown | throttle, clock gate, workload drain, emergency shutdown sideband |
| Availability | lane fail, training timeout, controller hang, watchdog | retrain, lane repair/degrade, reset domain, fail-stop |
| Clock loss (M-04 Round C3D) | per-domain root stall (clk_sys alive) → M03 C-04 clk_sys heartbeat/drain watchdog; shared-PLL / clk_sys common-mode loss → M02 ref_clk_i-domain watchdog | per-domain: fail-stop via M03 C-04; common-mode: M02 latches sticky `common_clock_loss_fatal_ref_o`, clockless unmaskable OR into top `irq` (observable with clk_sys stopped), 2FF back to clk_sys for M05 on recovery |

## 2. Fault containment boundaries

Each boundary defines `detect → report → contain → recover`:

- **Compute tile boundary** (inside frozen GPGPU): kill workgroup/task, poison outstanding, drain local queues. (Wrapper-level only; core internals untouched.)
- **GPGPU subsystem boundary** (M08): reset/drain GPGPU wrapper domain; preserve local controller/AXI fabric/DRAM state where possible.
- **D2D link boundary** (M11/M12/M13): retrain/degrade without corrupting memory state.
- **Memory boundary** (M14/M15): ECC/scrub/poison/repair capability contract; status only for implemented capabilities.
- **Logic-die fabric/controller boundary** (M10/M07): enter global safe mode; block new requests; host-visible fatal event.
- **Security boundary** (M04): alert escalation, key wipe (only with real secret storage), debug lock, RMA policy.

## 3. Required counters and logs (SYS-017)

- Per-requester read/write bytes.
- Per-TC queue occupancy; PAIF backpressure cycles; impl-credit underflow/overflow.
- D2D CRC/ECC correction; ARQ retry; replay buffer high-water mark.
- Lane repair mask; lane BER/error count; training fail reason.
- Memory row hit/miss; bank conflict; refresh stall; QoS throttle.
- ECC corrected/uncorrected; poison generated/consumed.
- Static firewall deny; reserved-hole access; window-boundary violation count.
- Thermal throttle cycles; emergency shutdown events.
- Debug unlock attempts; lifecycle transitions; manifest/version/hash/auth-result status.

## 4. Reset/recovery (SYS-015)

- Every reset domain defines outstanding transaction handling: drain, poison, replay, or cancel.
- Stop new allocation → drain → timeout cancel/poison → reset_epoch increment.
- Late responses after reset = stale/fatal.
- Reset cause preserved across recovery.
- Recovery timeout → FATAL → higher-layer reset.

## 5. Thermal/power (SYS-016)

- temp_warn → throttle; temp_crit → stop allocation + drain/poison; management/JTAG readable.
- Emergency shutdown sideband: architecture-level signal.
- Bounded hardware response path.
- Host-visible management status.

## 6. First-fault record

Sticky until authorized clear. Fields: valid, launch_sequence, fault_code, requester_id, address, syndrome, reset_cause.

### 6.1 first_fault_event datapath (C3F H-01, 2026-07-13)

The six payload fields (all but `valid`) total **152 bits**
`{launch_sequence[31:0], fault_code[7:0], requester_id[7:0], address[63:0], syndrome[31:0], reset_cause[7:0]}`;
the cross-domain transport envelope adds `reset_epoch[15:0]` (**168 bits**). Each
field has a NAMED producer leg — there are no un-sourceable `we`/next-value inputs
(the H-01 defect). The machine contract is
[`mas/interfaces/first_fault_event.yaml`](../../mas/interfaces/first_fault_event.yaml):

- **Producer legs** (C3G H-01.A: the COMPLETE producer set — every module that can
  set FIRST_FAULT_VALID — grouped into 7 same-domain aggregator legs; each leg
  hold-until-ack, no multi-bit free-running 2FF across CDC):
  - LEG_SEC (clk_sys): M04 security.
  - LEG_CTRL (clk_sys): M06 ctrl-ingress drain/pa_hi, M07 fabric watchdog, M16 JTAG illegal-IR/epoch.
  - LEG_GPGPU (clk_gpgpu via req/ack): M08 gpgpu protocol/watchdog.
  - LEG_MEM (clk_mem via CDC-05): M14 DRAM/ECC/thermal, M10 fabric fatal, M09/M12 mem-side epoch fatal.
  - LEG_HIPI (clk_hipi via M13 ctrl req/ack path): M11 link/CRC/ARQ/training, M13 epoch fatal, M09/M12 hipi/gpgpu-side epoch fatal.
  - LEG_CLK (ref_clk_i/clk_sys): M02 clock/PLL/reset-sequencer (fatal also clockless-OR to irq).
  - LEG_DFT (scan/functional via req/ack): M17 MBIST fail, M18 FPP framing.
- **Aggregator**: part of M05 (clk_sys, no new module — `m05_first_fault_aggregator`
  helper, module_tree.md M05) — a frozen-priority select
  `security > uncorrectable_data > protocol > availability > thermal_power > correctable_data`
  (leg tie-break `LEG_SEC > LEG_MEM > LEG_GPGPU > LEG_HIPI > LEG_CTRL > LEG_CLK > LEG_DFT`)
  presenting ONE 152-bit payload to the M05 sticky-record mailbox
  (`first_fault_evt_req_i/ack_o/payload_i[151:0]`). The cross-domain transport is a
  168-bit envelope `{event_epoch[15:0], payload[151:0]}`; the aggregator compares each
  leg's event_epoch to the live clk_sys current_epoch and drops a stale
  (cross-reset-boundary) event before CSR write.
- **Owner**: M05 is the sole sticky-record owner — first-wins, set-dominates-clear,
  bounded-ack (no overwrite until authorized C-14 clear). CSR home:
  `system_registers.rdl` completion_fault_window, incl. FIRST_FAULT_RESET_CAUSE
  @0x4000_2044 (sticky snapshot, distinct from the LIVE status_window.RESET_CAUSE).
- **fault_code / requester_id numeric maps**: `arch_spec/ID/error_code.yaml`
  (`fault_code_numeric_map`, `requester_id_fault_map`) mirrored from M05 MAS §12/§13.
- reset_cause fill owned by M02; launch_sequence fill owned by M08 (0 for non-launch faults).
