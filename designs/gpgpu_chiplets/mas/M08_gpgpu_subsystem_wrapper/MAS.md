---
title: "M08 gpgpu_subsystem_wrapper — MAS"
module_id: M08
module_name: gpgpu_subsystem_wrapper
clock_domain: clk_gpgpu
status: complete
revision: "mas-v4-g3-round-c3f-2026-07-13-h01-first-fault-payload-leg-c3i-f10-launch-seq-snapshot"
parent_authority: "../../arch_spec/SYS/gpgpu_subsystem_wrapper_contract.md, ../../arch_spec/SYS/ventus_reuse_contract.md, ../../mas/interfaces/gpu_raw_ports.yaml, ../../mas/interfaces/gpu_host_req_descriptor.yaml"
note: "Round C3A (2026-07-12, RB-01/RB-04/RB-06): M08 is now the SOLE owner of the launch_shadow_window slave port, the DOORBELL write-decode, the 19-field atomic snapshot, the launch side-effect, AND the DOORBELL transaction's AXI-Lite BRESP. The Round C2 `doorbell_commit_req_i` input port (M05->M08 strobe) is WITHDRAWN — M05 no longer touches DOORBELL. The doorbell pulse is now M08-INTERNAL (`doorbell_commit_pulse`, M08's own write-decode of DOORBELL.commit). Round C2 §1-§10 semantics are otherwise carried forward with the sole BRESP-owner clarified."
---

# M08 gpgpu_subsystem_wrapper — MAS

Wraps the frozen Ventus 2-SM GPGPU core (`rtl/gpgpu/**`, 287 modules, READ-ONLY BLACKBOX) with:
- `gpgpu_cmd_csr_adapter` — AXI4-Lite↔GPU.io_host_req/rsp, atomic descriptor snapshot + doorbell launch + duplicate-doorbell FSM.
- `gpgpu_tl_to_axi_mem_adapter` — GPU.io_out_a/d_0↔AXI4 1024-bit single-beat.
- `source_id_remap_scoreboard` — 16-entry (raw source[15:0] → AXI ID 0x00..0x0F).
- `gpgpu_status_perf_adapter` — surfaces inst_cnt/cycle_cnt/icache_inv/watchdog.
- launch-watchdog FSM (C-13/F-item) and epoch stamp (C-09 share).

**C-15 (PRIMARY)**: every port the wrapper wires is one of the 46 named ports of
`rtl/gpgpu/top/GPU.sv` (see `mas/interfaces/gpu_raw_ports.yaml` for signal-level
manifest, `mas/interfaces/gpu_host_req_descriptor.yaml` for descriptor field map).
There are NO `gpu_raw_*` wildcards. bb-rtl-coder emits every port connection by
exact name from those manifests.

> **Round C3A (2026-07-12, RB-01)** — superseded contract (preserved for audit):
> > Round C2 carried an explicit M05→M08 input pulse `doorbell_commit_req_i`
> > ("1-cycle pulse from M05 write-decode — atomic launch-snapshot trigger").
> > That pulse and its input port are WITHDRAWN. M05 no longer touches
> > DOORBELL: it neither accepts the DOORBELL write, nor generates a doorbell
> > pulse, nor returns the DOORBELL BRESP. The doorbell trigger is now an
> > M08-INTERNAL write-decode strobe named `doorbell_commit_pulse` (NOT a port
> > between M05 and M08). M08 is the SOLE owner of the DOORBELL BRESP.

## 1. Port table — wrapper boundary (key) + GPU blackbox (exact)

### 1a. Wrapper boundary (M08 ↔ M02/M07/M09/M05)

| Signal | Dir | Width | Clock | Reset | Depends-on | Notes |
|---|---|---|---|---|---|---|
| clk_i, rst_ni | in | 1+1 | clk_gpgpu | rst_gpgpu_n | M02 | |
| current_epoch_i[15:0] | in | 16 | clk_gpgpu | rst_gpgpu_n | M02 (clk_gpgpu-synced current_epoch) | **C3H F-03 / C3K G4** clk_gpgpu current_epoch source (M02 owns the single `current_epoch_o`; the clk_gpgpu-side value arrives via M08's existing 2ff epoch path — NOT M05). M08 stamps this into `first_fault_event_epoch_o` ATOMICALLY at fault detection so the M01 aggregator can drop a stale (cross-reset-boundary) event. Distinct from the per-request `epoch_o[15:0]` transaction-stamp counter (§7). |
| s_axil_*_i/_o | in/out | AXI-Lite slave (32-bit; **Round C3D H-02: sits BELOW the M06 64→32 narrowing boundary — fed by M07←M06, receives only qualified low-32 `addr[31:0]`, never sees pa[63:32]; NOT widened**) | clk_gpgpu | rst_gpgpu_n | M07 slave 0 (decode `addr[15:12]==0x1`) | launch_shadow_window slave port — M08 OWNS this port, the DOORBELL write-decode (`doorbell_commit_pulse`, M08-internal), descriptor_complete validation, the 19-field atomic snapshot, the launch side-effect, AND the DOORBELL transaction's BRESP (RB-01 sole owner). |
| ~~`doorbell_commit_req_i`~~ | — | — | — | — | — | **WITHDRAWN (RB-01 Round C3A)**. Was a 1-bit M05→M08 strobe in Round C2; removed. The doorbell pulse is now M08-INTERNAL (`doorbell_commit_pulse`), derived from M08's own write-decode of `DOORBELL.commit` on its `s_axil` slave port. M05 is no longer in this path. |
| m_axi_*_o/_i | out/in | AXI4 master (1024-bit, ID 0x00..0x0F, ≤16 OS) | clk_gpgpu | rst_gpgpu_n | M09 | to gpgpu_mem_cdc_bridge |
| perf_counters_o[63:0] | out | 64 | clk_gpgpu | rst_gpgpu_n | to M05 | inst_cnt_0/1 + cycle_cnt + icache_inv packed |
| watchdog_timeout_o | out | 1 | clk_gpgpu | rst_gpgpu_n | to M05 | watchdog FSM (see §6) raises first-fault |
| completion_pending_o | out | 1 | clk_gpgpu | rst_gpgpu_n | to M05 | **B.4** a host_rsp completion awaits ack |
| first_fault_valid_o | out | 1 | clk_gpgpu | rst_gpgpu_n | to M05 fault aggregator | **C3F H-01** M08 first-fault event VALID; asserted with the payload bundle below. Hold-until-ack toward the aggregator (holds valid + payload stable until the aggregator/M05 mailbox acks). No longer a bare valid bit — see the `first_fault_*_o` payload bundle. |
| first_fault_code_o[7:0] | out | 8 | clk_gpgpu | rst_gpgpu_n | to M05 fault aggregator | **C3F H-01** M08-derived fault_code (encoding mirrors M05 MAS §12; M08 owns 0x22 PACKET_DECODE_ILLEGAL / out-of-profile opcode, 0x30 AXI_BURST_ILLEGAL, 0x31 AXI_ID_REUSE_BEFORE_TERMINAL, 0x33 AXI_UNEXPECTED_RESPONSE (epoch mismatch), 0x62 WATCHDOG_TIMEOUT). The frozen GPU produces no code; M08 derives it (same style as `m08_completion_code_i` at M05 MAS §1:50). |
| first_fault_reqid_o[7:0] | out | 8 | clk_gpgpu | rst_gpgpu_n | to M05 fault aggregator | **C3F H-01** requester_id (M05 MAS §13): transaction faults → the real downstream AXI ID (0x00–0x0F from the 16-entry `source_id_remap_scoreboard`); watchdog/non-transaction → reserved log code `0xF3` (watchdog). |
| first_fault_addr_o[63:0] | out | 64 | clk_gpgpu | rst_gpgpu_n | to M05 fault aggregator | **C3F H-01** faulting physical address if the fault is a transaction (AXI B/R address or the offending request PA); `0` for non-address faults (watchdog, epoch-only). |
| first_fault_syndrome_o[31:0] | out | 32 | clk_gpgpu | rst_gpgpu_n | to M05 fault aggregator | **C3F H-01** M08-specific syndrome: {stamped_epoch[15:0] for epoch mismatch, or TL-UL opcode[2:0] + AXI resp[1:0] for protocol faults}; `0` when M08 cannot source a syndrome (documented 0). |
| first_fault_event_epoch_o[15:0] | out | 16 | clk_gpgpu | rst_gpgpu_n | to M05 fault aggregator (LEG_GPGPU) | **C3H F-03** per-producer event epoch: M08 stamps `current_epoch_i[15:0]` (its clk_gpgpu domain current_epoch) into envelope[167:152] ATOMICALLY at fault detection; the aggregator compares it against the live clk_sys current_epoch and drops a stale event. NOT back-filled at aggregation time. Distinct from the per-request `epoch_o` transaction stamp (§7). |
| first_fault_ack_i | in | 1 | clk_gpgpu | rst_gpgpu_n | from M05 LEG_GPGPU sub-aggregator | **C3H F-05/F-01** hold-until-ack: M08 holds `first_fault_valid_o` + the payload bundle + `first_fault_event_epoch_o` stable until this ack (bounded-ack, FIRST_FAULT_ACK_MAX_CYCLES=4 in clk_sys). Crosses clk_gpgpu→clk_sys via the LEG_GPGPU req/ack hold-until-ack mailbox (no multi-bit 2FF of the raw fields). |
| ras_alert_pending_o | out | 1 | clk_gpgpu | rst_gpgpu_n | to M05 | RAS alert summary from inst_cnt/cycle overflow etc. |
| epoch_o[15:0] | out | 16 | clk_gpgpu | rst_gpgpu_n | to M10 | **C-09 share** per-request epoch stamp |
| epoch_fault_o | out | 1 | clk_gpgpu | rst_gpgpu_n | to M05 | epoch mismatch on B/R → fatal first-fault |
| m08_launch_sequence_snapshot_o[31:0] | out | 32 | clk_sys | rst_sys_n | to M01 first_fault aggregator | **C3I F-10** clk_sys-stable snapshot of M08's active `LAUNCH_SEQUENCE` (the dupdb FSM's in-flight launch; §7). Value `0` when no launch is in flight. The M01 aggregator taps this to fill first-fault envelope `[151:120]=launch_sequence[31:0]` LIVE at aggregation (`fault_atomic:false`). Same clk_sys-stable value M08 already surfaces to M05 via the same-domain `m08_launch_accept_seq_i` mailbox (§10) — NO raw multibit CDC (the launch decode lives on M07's clk_sys AXI-Lite slave path). |

### 1b. GPU blackbox ports (the 46 named ports of rtl/gpgpu/top/GPU.sv)

Per `gpu_raw_ports.yaml` (signal-level authoritative manifest) and
`gpu_host_req_descriptor.yaml` (descriptor field map), the wrapper wires:

| Group | Count | Ports (exact names) |
|---|---|---|
| clock_reset | 2 | clock, reset |
| host_req_handshake | 2 | io_host_req_ready, io_host_req_valid |
| host_req_descriptor | 19 | io_host_req_bits_host_wg_id, _host_num_wf, _host_wf_size, _host_start_pc, _host_kernel_asid, _host_kernel_size_3d_0, _host_kernel_size_3d_1, _host_kernel_size_3d_2, _host_csr_knl, _host_vgpr_size_total, _host_sgpr_size_total, _host_lds_size_total, _host_vgpr_size_per_wf, _host_sgpr_size_per_wf, _host_pds_size_per_wf, _host_pds_baseaddr, _host_gds_baseaddr, _host_gds_size_total, _host_asid |
| host_rsp | 3 | io_host_rsp_ready, io_host_rsp_valid, io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id |
| memory_tile_request (TL-UL A) | 9 | io_out_a_0_ready, io_out_a_0_valid, io_out_a_0_bits_opcode, io_out_a_0_bits_size, io_out_a_0_bits_source, io_out_a_0_bits_address, io_out_a_0_bits_mask, io_out_a_0_bits_data, io_out_a_0_bits_param |
| memory_tile_response (TL-UL D) | 7 | io_out_d_0_ready, io_out_d_0_valid, io_out_d_0_bits_opcode, io_out_d_0_bits_size, io_out_d_0_bits_source, io_out_d_0_bits_data, io_out_d_0_bits_param |
| counters | 2 | io_inst_cnt_0, io_inst_cnt_1 (OUTPUTS of GPU) |
| misc_in | 2 | io_cycle_cnt[19:0], io_icache_invalidate (INPUTS to GPU) |
| **TOTAL** | **46** | matches GPU.sv lines 83-128 |

Direction corrections (vs the prior v1 manifest, see `gpu_raw_ports.yaml direction_corrections_vs_v1`): `io_cycle_cnt` and `io_icache_invalidate` are INPUTS to the GPU; `io_inst_cnt_0/1` are OUTPUTS.

## 2. `gpgpu_cmd_csr_adapter` contract (C-15 PRIMARY + B.3 doorbell atomicity; RB-01 sole owner / RB-04 reserved-bits / RB-06 descriptor_complete — all Round C3A 2026-07-12)

The adapter is the ONLY path that drives the 19 `io_host_req_bits_*` descriptor pins and the `io_host_req_valid` handshake. Its behavior is fully constrained. **As of Round C3A (RB-01), M08 is additionally the SOLE owner of the DOORBELL transaction's AXI-Lite BRESP** (OKAY on full-predicate pass with exactly one launch side-effect; SLVERR on busy / invalid-field / duplicate-sequence with no descriptor mutation; never two BRESPs; never a torn descriptor).

1. **Slaves the launch_shadow_window AXI-Lite port** routed from M07 slave 0
   (decode `addr[15:12]==0x1`, see M07 MAS §2.1 and
   `arch_spec/ID/address_map.yaml decode_value_to_owner["0x1"]`). M08 — not
   M05, not M07 — accepts ALL writes/reads to this window, including the
   DOORBELL write. M05 does NOT accept the DOORBELL write, does NOT generate
   any doorbell pulse, and does NOT return the DOORBELL BRESP.

2. **Reads the 19 CSR fields** per the descriptor map in `gpu_host_req_descriptor.yaml`:
   each of the 19 `io_host_req_bits_*` pins is driven combinationally from a frozen
   snapshot of the corresponding CSR (offset listed in the descriptor yaml).
   Each pin is driven from the LOW `width_bits` of its CSR; the upper bits
   `[31:width_bits]` are RESERVED=0 (RB-04 — see §2.1 below for the full
   reserved-bit contract).

3. **DOORBELL write-decode is M08-internal** (`doorbell_commit_pulse`,
   RB-01 Round C3A). When M08's `s_axil` slave port accepts a write to the
   DOORBELL CSR with `commit==1`, M08's own write-decode raises
   `doorbell_commit_pulse` for one cycle. This pulse is an M08-INTERNAL signal
   (NOT a port between M05 and M08; the Round C2 `doorbell_commit_req_i` input
   port is WITHDRAWN). The pulse gates the atomic snapshot and the BRESP
   generation below. M05 is not in this path.

4. **Assembles the descriptor atomically** — a snapshot is taken on the rising
   edge of `doorbell_commit_pulse`. The snapshot captures all 19 CSR fields in
   the SAME cycle (the 349-bit launch-shadow register described in
   `gpu_host_req_descriptor.yaml m08_snapshot_width_bits`). No partial / torn
   descriptor is ever presented to the GPU. The snapshot load uses a single
   cycle-wide write-enable gating all 19 fields together; there is no
   per-field enable that could tear the descriptor
   (assert_m08_snapshot_atomic_not_torn).

5. **Drives `io_host_req_valid` + the 19 field pins** — after snapshot, the adapter
   asserts `io_host_req_valid=1` and presents the 19 fields, holding them stable
   until `io_host_req_ready=1`. While waiting, CSR writes to `launch_shadow_window`
   are REJECTED with SLVERR (2'b10) (shadow-frozen).

6. **Collects `io_host_rsp`** — the 3 host_rsp ports are consumed (see descriptor yaml
   `host_rsp[]`): `io_host_rsp_valid` + `io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id`
   retire one warp; the adapter correlates `wf_done_wg_id` to `host_wg_id` and surfaces
   completion via M05 `completion_fault_window.COMPLETION_*`. The adapter drives
   `io_host_rsp_ready` per its FSM state.

7. **Exposes io_out_a/d + inst_cnt to M01/M05** — through `gpgpu_tl_to_axi_mem_adapter`
   and `gpgpu_status_perf_adapter` (see §3, §4).

### 2.1 Reserved-bit contract (RB-04 — Round C3A 2026-07-12, restated at the M08 consumer)

> Each `io_host_req_bits_*` pin is driven from the LOW `width_bits` of its CSR;
> upper bits `[31:width_bits]` are **reserved=0** (write-ignored by the adapter,
> read-as-0 by the adapter). The adapter masks reserved bits to zero on the
> atomic snapshot and NEVER propagates them to the GPU pin. **A doorbell commit
> with any non-zero reserved bit set on any of the 19 CSRs →
> `descriptor_complete=false` → BRESP=SLVERR, NO snapshot, NO launch
> side-effect.** This is the consumer-side obligation at M08; the producer-side
> (host software / RDL write-pulse semantics) is documented in
> `gpu_host_req_descriptor.yaml launch_contract.m08_consumer_reserved_bit_contract`
> and `REG/system_registers.rdl`.

### 2.2 descriptor_complete predicate (RB-06 — Round C3A 2026-07-12; M08 evaluates)

M08 evaluates `descriptor_complete` on every `doorbell_commit_pulse`. ALL of the
following must hold; any single failure → `descriptor_complete=false` →
BRESP=SLVERR, NO snapshot, NO launch side-effect (and NO active-descriptor
mutation — assert_m08_reject_no_descriptor_mutation):

```
descriptor_complete =
    (num_wf          ∈ [1, 12])                                        // NUM_WF is a count; legal 1..12; NUM_WF==0 → false
AND (wf_size         ∈ [1, 32])                                        // WF_SIZE legal range
AND (wf_size         is power-of-two: ∈ {1,2,4,8,16,32})               // RB-06 power-of-two check on WF_SIZE
AND (kernel_size_3d_0 ∈ [1, 2047])                                     // each grid dim ≠ 0
AND (kernel_size_3d_1 ∈ [1, 2047])
AND (kernel_size_3d_2 ∈ [1, 2047])
AND (start_pc % 4 == 0)                                                // instruction-aligned
AND (start_pc ∈ DRAM aperture OR kernel-text region)                   // RB-06 alignment + range
AND (pds_baseaddr % 4 == 0)                                            // word-aligned
AND (gds_baseaddr % 4 == 0) OR (gds_baseaddr == 0)                     // 0 → no GDS allowed
AND (vgpr_size_per_wf * num_wf ≤ vgpr_size_total)                      // RB-06 capacity
AND (sgpr_size_per_wf * num_wf ≤ sgpr_size_total)                      // RB-06 capacity
AND (pds_baseaddr + pds_size_per_wf * num_wf ≤ DRAM_TOP)               // RB-06 no-overflow
AND (gds_baseaddr + gds_size_total ≤ DRAM_TOP OR gds_baseaddr == 0)    // RB-06 no-overflow (or no-GDS)
AND (m04_aperture_policy accepts {host_kernel_asid, host_asid})        // RB-06 ASID registered → not DENY
AND (reserved bits [31:width_bits] of ALL 19 CSRs == 0)                // RB-04 consumer-side check
AND (all 19 CSRs have been written since reset / since last launch)     // RB-06 19-field completeness via written-bitmap
```

The written-bitmap is a 19-bit register, one bit per CSR field, set on each
accepted write to the corresponding `launch_shadow_window` CSR offset, cleared
on reset and on a successful launch (DONE→IDLE rollback). A doorbell commit
with any written-bitmap bit==0 → `descriptor_complete=false` → SLVERR (the
host forgot to program one of the 19 fields). The bitmap is the RB-06
19-field-completeness enforcement.

`DRAM_TOP` is `0x3FFFFFFF` (the end of the 1 GiB `dram_aperture_1gib` region in
`address_map.yaml`); `DRAM aperture` is `0x0..DRAM_TOP`. The kernel-text region
boundary comes from `SYS/model_memory_region_map.yaml`.

### 2.3 accept_launch predicate (C-15 / B.3 / RB-01 — encoded here AND in `gpu_host_req_descriptor.yaml launch_contract`)

```
accept_launch =
    doorbell_commit_pulse                        // M08-INTERNAL write-decode of DOORBELL.commit (RB-01 Round C3A; NOT an M05->M08 strobe)
    AND descriptor_complete                      // see §2.2 above (RB-06 full predicate)
    AND (m03_activity_state == OPERATIONAL)
    AND (NOT any_active_launch)                  // single in-flight
    AND launch_sequence_valid                    // monotonically increasing + not completed
```

### 2.4 DOORBELL BRESP policy (RB-01 sole owner — Round C3A 2026-07-12)

M08 returns EXACTLY ONE BRESP per DOORBELL transaction. No other agent (M05,
M07) produces a BRESP for a routed DOORBELL.

| Outcome | BRESP | Side-effect | Descriptor mutation |
|---|---|---|---|
| `accept_launch` true | **OKAY (2'b00)** | EXACTLY ONE `io_host_req_valid` assertion; 19-field snapshot driven to GPU | active-descriptor = snapshot; shadow-frozen until LAUNCHED |
| `descriptor_complete==false` (any RB-06 / RB-04 failure) | **SLVERR (2'b10)** | NONE (no `io_host_req_valid`) | NONE (no snapshot, no active-descriptor change — assert_m08_reject_no_descriptor_mutation) |
| `any_active_launch==1` (busy / launch-in-progress) | **SLVERR (2'b10)** | NONE | NONE |
| duplicate `LAUNCH_SEQUENCE` of an in-flight (LAUNCHED) launch | **OKAY (2'b00)** (NOP-ack idempotent) | NONE (no new side-effect) | NONE |
| duplicate `LAUNCH_SEQUENCE` of a DONE-cached launch | **OKAY (2'b00)** + cached result | NONE | NONE |
| invalid `LAUNCH_SEQUENCE` (non-monotonic / stale) | **SLVERR (2'b10)** | NONE | NONE |
| `m03_activity_state != OPERATIONAL` | **SLVERR (2'b10)** | NONE | NONE |

Never two BRESPs for one DOORBELL transaction. Never a torn descriptor
(assert_m08_snapshot_atomic_not_torn). Reject paths never mutate the
active descriptor (assert_m08_reject_no_descriptor_mutation). BRESP emission
is M08-only (assert_m08_doorbell_single_bresp_owner).

If `accept_launch` is false on a `doorbell_commit_pulse`, the doorbell returns
BRESP=SLVERR (per §2.4 table above) and DOES NOT assert `io_host_req_valid`.

## 3. `gpgpu_tl_to_axi_mem_adapter` (unchanged from prior — single-beat AXI4)

- ARLEN=AWLEN=0, WLAST=1 per SYS-230 (FROZEN).
- `source[15:0]` preserved through the 16-entry scoreboard into AXI ID 0x00..0x0F (SYS-046).
- TL-UL opcode mapping: Get→AXI AR; Put*→AXI AW+W; AccessAck/AccessAckData on D (see `gpu_host_req_descriptor.yaml tl_a_channel/tl_d_channel`).
- Out-of-profile opcodes (Arithmetic/Logical/Hint/Acquire*) → SLVERR + first-fault.

## 4. `gpgpu_status_perf_adapter`

- Surfaces `io_inst_cnt_0/1` (SM instruction counters, OUTPUTS) → M05 `INST_CNT_0/1`.
- Drives `io_cycle_cnt[19:0]` (INPUT to GPU) from a free-running counter on `clk_gpgpu`
  (the wrapper OWNS this counter; the GPU consumes it for its internal `$fwrite` debug + scheduling).
- Drives `io_icache_invalidate` (INPUT to GPU) from a CSR pulse (M05 `status_window` reserved bit,
  or JTAG indirect via M16→M06→M07→slave0).
- `perf_counters_o[63:0]` packs {inst_cnt_0[31:0], inst_cnt_1[31:0]} (cycle_cnt + icache_inv are
  M08-internal, not surfaced as 64-bit perf since they are input/outputs not counters).

## 5. Duplicate-doorbell FSM (F-item; closes B.3 atomicity + SYS-053 exactly-once; RB-01 sole BRESP owner)

A `doorbell_commit_pulse` (M08-INTERNAL write-decode of `DOORBELL.commit`;
RB-01 Round C3A — NOT the withdrawn M05→M08 strobe) with a `LAUNCH_SEQUENCE`
already in flight or already completed MUST NOT cause a second
`io_host_req_valid` assertion or any second GPU side effect. This FSM also
drives the DOORBELL transaction's BRESP (§2.4) — M08 is the sole BRESP owner.

| State | Encoding | Entry action | Exit / timeout | Assertion ID |
|---|---|---|---|---|
| IDLE | 2'b00 | wait for `doorbell_commit_pulse` with valid+novel sequence | — | assert_m08_dupdb_idle_stable_8 |
| ARMED | 2'b01 | snapshot 19 CSR fields; descriptor_complete check (§2.2, RB-06); assert `io_host_req_valid=1` with the 19 pins | if `descriptor_complete==0` → SLVERR + `first_fault` + return to IDLE (NO descriptor mutation — assert_m08_reject_no_descriptor_mutation); if `io_host_req_ready` within `ARMED_TIMEOUT` cycles → LAUNCHED | assert_m08_dupdb_armed_descriptor_complete_9 |
| LAUNCHED | 2'b10 | `io_host_req_valid` deasserted on acceptance; await `io_host_rsp_valid` for this wg_id | dup `doorbell_commit_pulse` in LAUNCHED → return NOP OKAY + log `dup_in_launched`, NO new side effect; rsp within `WATCHDOG_CYCLES` → DONE; else watchdog (§6) | assert_m08_dupdb_launched_no_second_side_effect_10 (SYS-053) |
| DONE | 2'b11 | cache `{wg_id, completion_code, inst_cnt}` as idempotent result; surface to M05 `COMPLETION_*` | dup `doorbell_commit_pulse` with same sequence → return cached idempotent result OKAY, NO new side effect; rollback to IDLE after `DONE_HOLD_CYCLES` or new LAUNCH_SEQUENCE | assert_m08_dupdb_done_idempotent_11 |

- `ARMED_TIMEOUT` = 64 cycles (generatable param; if GPU never asserts `io_host_req_ready`,
  M08 returns SLVERR + first-fault and rolls back to IDLE — no permanent hang).
- `DONE_HOLD_CYCLES` = 1024 cycles (long enough for the host to poll the cached result; a
  new monotonic LAUNCH_SEQUENCE always forces IDLE→ARMED).

Rollback: any state → IDLE on `rst_ni==0` OR `m03_activity_state != OPERATIONAL` (with
  outstanding drain via M09 FIFO).

Assertion bind: every FSM transition is observable to formal via `assert_m08_dupdb_*`.
Round C3A additions: `assert_m08_doorbell_single_bresp_owner` (BRESP emitted by M08
only; no M05 path), `assert_m08_reject_no_descriptor_mutation` (SLVERR path leaves
active descriptor unchanged), `assert_m08_snapshot_atomic_not_torn` (all 19 bits latch
on the same cycle or none) — see M08 FSM §5.

## 6. Launch-watchdog FSM (F-item; closes C-13 implicit + SYS-013 no-silent-hang)

If a launched workgroup does not return `io_host_rsp_valid` for its `wg_id` within
`WATCHDOG_CYCLES`, the watchdog raises a first-fault + fence (NO silent permanent hang).

| State | Encoding | Entry action | Timeout | Assertion ID |
|---|---|---|---|---|
| DISARM | 2'b00 | watchdog inactive; counter=0 | — | assert_m08_wdgi_disarm_idle_12 |
| ARM | 2'b01 | on entry to M08-dupdb FSM LAUNCHED: load counter=`WATCHDOG_CYCLES`, record `wg_id` | if counter expires before rsp → TIMEOUT | assert_m08_wdgi_arm_loaded_13 |
| TIMEOUT | 2'b10 | raise `first_fault` (watchdog_code), set `watchdog_timeout_o=1` (level until acked), freeze new launches, drain outstanding via M09 | host ack via M05 first-fault-clear (authorized) → DISARM | assert_m08_wdgi_timeout_fenced_14 (SYS-013) |

- `WATCHDOG_CYCLES` = 1_000_000 (frozen 2026-07-11; 2 ms @ 500 MHz) — SYS-013.
- Watchdog timer only runs in ARM. DISARM and TIMEOUT do not decrement.
- The watchdog is re-ARMED only on a NEW (non-duplicate) accepted launch, not on
  duplicate doorbells (which do not start a new GPU side effect).
- The fence blocks new `accept_launch` until either the stuck wg retires late
  (orphan-rsp path drops the rsp) or reset.

## 7. Epoch stamping (C-09 share)

- The wrapper owns a 16-bit free-running `epoch_o[15:0]` counter on `clk_gpgpu`.
- On every AXI4 request M08 issues into M10 (via `gpgpu_tl_to_axi_mem_adapter`),
  it stamps `epoch_o` into the AXI user-side / scoreboard sideband.
- On every AXI4 B/R response, M08 checks the stamped epoch; a mismatch
  (response for a stale epoch, e.g., after a reset or fence) → drop the response,
  raise `epoch_fault_o=1` (fatal first-fault).
- `epoch_fault_o` is consumed by M05 as a `first_fault_valid` source.
- **C3I F-10 — active-launch snapshot for the M01 aggregator.** M08's dupdb FSM
  (§5) holds the active `LAUNCH_SEQUENCE[31:0]` while a launch is in flight (0
  otherwise). This value — decoded on M07's clk_sys AXI-Lite slave path and thus
  already clk_sys-stable — is exported as `m08_launch_sequence_snapshot_o[31:0]`
  (§1a) so the M01 first-fault aggregator can fill envelope `[151:120]` LIVE. It is
  the SAME value M08 surfaces to M05 via `m08_launch_accept_seq_i` (§10); no raw
  multibit CDC is introduced (the snapshot alias just fans the existing clk_sys
  value to M01 as well as M05).
- Datapath details in `datapath.md §6`.

## 8. Protocol / reset-epoch behavior
- AXI4 master: ARLEN=AWLEN=0, WLAST=1 (single-beat per SYS-230; FROZEN).
- source[15:0] → AXI ID via 16-entry scoreboard (SYS-046); no truncation/alias.
- Doorbell launch is atomic (§2 + §5).
- Watchdog bounded (§6).
- Reset: GPU reset scoped to clk_gpgpu; outstanding drain via M09 FIFO. On reset,
  dupdb FSM → IDLE, watchdog FSM → DISARM, scoreboard flushed.

## 9. Key parameters / dependencies
- `GPGPU_OS_BUDGET` = 16 (SYS-046).
- `RAW_SOURCE_WIDTH` = 16.
- `WATCHDOG_CYCLES` = 1_000_000 (frozen 2026-07-11; 2 ms @ 500 MHz).
- `ARMED_TIMEOUT` = 64 cycles.
- `DONE_HOLD_CYCLES` = 1024 cycles.
- source_id_remap_scoreboard = 16-entry, 16-bit raw source (cbb_credit_scoreboard MaxOutstanding=16, IdWidth=4).
- Dependencies: M02 (clk_gpgpu), M03 (activity_state for accept predicate), M04 (lifecycle for accept predicate), M05 (status/perf CSRs + clear_authorized consumer), M07 (control AXI-Lite slave), M09 (CDC).

## 10. M08->M05 event surfacing — clock split + single-launch-in-flight (C3C M-03)

M08 produces two event classes toward M05. Their clock domains differ, and only
one crosses CDC:

| Event class | Where surfaced | Crosses CDC to M05? | Notes |
|---|---|---|---|
| `launch_accept` | **clk_sys** | **NO — same-domain** | The doorbell/launch decode path is on M07's clk_sys AXI-Lite slave; M08's launch acceptance is surfaced to M05 in clk_sys. The `m08_launch_accept_*` trio is a clk_sys same-domain M08->M05 handshake — NO 2FF synchronizer. |
| `completion` | **clk_gpgpu** (GPU retire) | **YES — the only class that crosses** | The completion payload originates at the GPU retire in clk_gpgpu and crosses to M05 via the clk_gpgpu->clk_sys req/ack pulse-stretch mailbox (NO multi-bit 2FF). |

**Second-event / hold-until-ack / no-overwrite contract (producer side, both classes):**
- At most ONE un-ACKed event per class. M08 MUST NOT assert a second `*_req` with
  new payload until the prior `*_ack` is observed.
- Payload is held stable from req-assert until ack (hold-until-ack); a busy mailbox
  MUST NOT overwrite its pending payload.
- This is guaranteed by the M08 dupdb FSM (§5) single-active-launch property: only
  one launch is in flight at a time, so at most one launch_accept and one
  completion can be pending per launch. It is the producer-side of M05's
  BUFFER_OWNERSHIP single-launch-in-flight invariant (M05 MAS §11 / FSM §8).

**Bindable assertions (C3C M-03):**
- `assert_m08_single_launch_in_flight` — at most one launch in flight; M08 never
  emits a second launch_accept/completion for a NEW launch while a prior one is
  un-ACKed (mirrors M05 MAS §11.2).
- Cross-reference: M05's `assert_m05_mailbox_no_second_req_before_ack` and
  `assert_m05_mailbox_payload_hold_until_ack` (per class) observe the consumer side
  of this same contract.

## 11. REQ mapping

| REQ | SYS | Evidence |
|---|---|---|
| REQ-M08-F01 | SYS-021 | frozen GPU (287 modules) wrapped, not modified |
| REQ-M08-F02 | SYS-046 | source[15:0] preserved via 16-entry scoreboard, ID 0x00..0x0F |
| REQ-M08-F03 | SYS-022 | AXI4 master single-beat (ARLEN=AWLEN=0, WLAST=1) |
| REQ-M08-F04 | SYS-031 | no core rearchitecture for timing closure |
| REQ-M08-F05 | SYS-051 | AW owner lock through WLAST |
| REQ-M08-F06 | SYS-013 | watchdog + first-fault on stuck warp (§6) |
| REQ-M08-F07 | SYS-044 | perf counters (inst_cnt, cycle_cnt) feed M05 |
| REQ-M08-F08 | SYS-046 | ≤16 outstanding enforced by scoreboard |
| REQ-M08-F09 | SYS-053 | **C-15/B.3** atomic doorbell + duplicate-doorbell FSM (no second side effect) |
| REQ-M08-F10 | SYS-027/048 | **C-15** 19/19 descriptor fields mapped; full 46-port wiring; no `gpu_raw_*` wildcards |
| REQ-M08-F11 | SYS-009 | **C-09 share** epoch stamp on every request; mismatch → drop+fatal+first-fault |
| REQ-M08-F12 | SYS-014 | **C3F H-01 / C3H F-01/F-03/F-05** M08 first-fault producer leg: `first_fault_valid_o` + `{first_fault_code_o, first_fault_reqid_o, first_fault_addr_o, first_fault_syndrome_o}` payload bundle + `first_fault_event_epoch_o[15:0]` (stamped from `current_epoch_i` at fault time) + `first_fault_ack_i` (hold-until-ack), toward the M05 fault aggregator via LEG_GPGPU (clk_gpgpu→clk_sys req/ack mailbox). 168-bit envelope frozen atomically at fault detection, held until ack. Payload contribution, not a bare valid bit (§12). |

## 12. First-fault producer leg (C3F H-01)

M08 presents a first-fault EVENT (valid + payload bundle) to the M05 fault
aggregator, which forms the single 152-bit `first_fault_evt_payload_i[151:0]`
consumed by M05 (M05 MAS §11.3). M08 no longer exports a bare valid bit; it now
sources the fields it owns:

| Field | M08 source | Documented-0 case |
|---|---|---|
| `fault_code[7:0]` | M08-derived (encoding = M05 MAS §12). M08 owns: `0x22` PACKET_DECODE_ILLEGAL / out-of-profile TL-UL opcode (§3), `0x30` AXI_BURST_ILLEGAL, `0x31` AXI_ID_REUSE_BEFORE_TERMINAL, `0x33` AXI_UNEXPECTED_RESPONSE (epoch mismatch on B/R, §7), `0x62` WATCHDOG_TIMEOUT (§6). | never 0 on a real M08 fault (0x00 is reserved) |
| `requester_id[7:0]` | Transaction faults → real downstream AXI ID from the 16-entry `source_id_remap_scoreboard` (`0x00`–`0x0F`, SYS-046). Watchdog / non-transaction → reserved log code `0xF3` (M05 MAS §13). | — |
| `address[63:0]` | Faulting PA (the offending AXI request/response address). | `0` for non-address faults (watchdog timeout, epoch-only mismatch with no captured address) |
| `syndrome[31:0]` | For epoch mismatch: the stamped `epoch_o[15:0]` (zero-extended). For protocol faults: `{TL-UL opcode, AXI resp}` packed. | `0` when M08 cannot source a syndrome |
| `launch_sequence[31:0]` | The active launch's `LAUNCH_SEQUENCE` (correlates the fault to the in-flight launch); the aggregator places it into payload `[151:120]`. | `0` if no launch is in flight |
| `reset_cause[7:0]` | M08 does not own reset-cause; the aggregator fills reset_cause from the M02/M04 reset leg. | M08 contributes 0 for this field |

**Hold-until-ack toward the aggregator**: M08 holds `first_fault_valid_o` high
AND holds the payload bundle + `first_fault_event_epoch_o[15:0]` stable from assert
until the LEG_GPGPU sub-aggregator asserts `first_fault_ack_i` — same shape as the
§10 event mailboxes. At most one un-ACKed first-fault event; the M08 dupdb
single-launch-in-flight property (§5) bounds concurrent fault sources.
`epoch_fault_o` and `watchdog_timeout_o` remain as the level RAS-summary outputs;
the payload bundle is the record-carrying path.

**Atomic envelope freeze (C3H F-03)**: on the fault-detection cycle M08 latches the
full 168-bit envelope `{event_epoch[15:0]=current_epoch_i, launch_sequence[31:0]=the
active LAUNCH_SEQUENCE, fault_code, requester_id, address, syndrome, reset_cause=0}`
in ONE cycle; the event_epoch is the real per-producer epoch source
(`current_epoch_i`) sampled at capture, NOT back-filled at aggregation time.

**Bindable assertion (C3F H-01 / C3H)**: `assert_m08_first_fault_payload_hold_until_ack`
— while `first_fault_valid_o` is high, the four payload fields AND
`first_fault_event_epoch_o` are held stable until `first_fault_ack_i`.
