---
title: "M04 security_policy_agent — Datapath"
module_id: M04
status: complete
revision: "mas-v3-g3-round-b-2026-07-12-invalid-strap-fail-secure"
---

# M04 security_policy_agent — Datapath

## 1. Pipeline stages / latency
- Lifecycle state register (1 cycle) + combinational firewall decision (<0.5 ns).
- `clear_authorized_o` is purely combinational from `lifecycle_o` + `csr_debug_policy_grant_i` (C-14).
- **Round B:** strap sanitize (2'b11 → 2'b10) is combinational at the cold-POR sample edge; `lifecycle_q` settles to its sanitized value within 1 cycle of EARLY_MGMT entry.

## 2. Critical path
- Firewall decision combinational from csr_aperture_policy_i + m10/m14 transaction metadata.
- `clear_authorized_o` combinational — adds negligible slack (single AND + compare).
- **Round B:** the 2'b11 compare + 2'b10 mux is a 2-bit equality + 2-bit mux, absorbed into the strap-sample timing arc; no impact on clk_sys critical path.

## 3. Queue/buffer ownership: none
## 4. CDC FIFO params: none (clk_sys only)
## 5. Data/control/test summary: control + security policy only; no data plane traffic through M04.
## 6. Round B datapath additions (REQ-M04-F07)
- Strap sanitize function: `sanitized_strap = (lifecycle_strap_i == 2'b11) ? 2'b10 : lifecycle_strap_i`. Applied at the cold-POR sample edge into `lifecycle_q`.
- `invalid_strap_flag_q` — sticky telemetry; set when raw sampled strap == 2'b11; cleared ONLY by cold-POR (por_ni==0); NOT cleared by warm/sw reset.
- `lifecycle_q` width stays 2-bit but is constrained to NEVER hold 2'b11 (formal property).
- First-fault pulse to M05 on the sample edge if raw strap == 2'b11 (cause=M04_INVALID_STRAP, evidence = raw 2-bit strap).

## 7. First-fault leg envelope register (C3H F-01/F-03/F-05)
- `m04_first_fault_env_q` — the first-fault hold register carrying the full 168-bit envelope `{event_epoch[15:0], launch_sequence[31:0]=0, fault_code[7:0], requester_id[7:0], address[63:0], syndrome[31:0], reset_cause[7:0]=0}`. Loaded ATOMICALLY on the fault-detection cycle (single write-enable gating all fields); NOT back-filled from live state afterward.
- `event_epoch` field is loaded from `current_epoch_i[15:0]` sampled on the SAME fault-detection cycle (F-03 real epoch source). Driven out on `m04_first_fault_event_epoch_o[15:0]`.
- Hold-until-ack: `m04_first_fault_valid_o` + the envelope register are held stable until `m04_first_fault_ack_i` (bounded-ack ≤4 clk_sys). LEG_SEC is same-domain (clk_sys) — no CDC on this leg.
