---
title: "M08 gpgpu_subsystem_wrapper — Verification"
module_id: M08
status: complete
revision: "mas-v3-g3-critical-round-a"
---

# M08 gpgpu_subsystem_wrapper — Verification

## 1. Assertion IDs

| ID | Assertion | REQ |
|---|---|---|
| assert_m08_single_beat_axi_1 | every AWLEN/ARLEN==0; WLAST/RLAST on the one beat | REQ-M08-F03 (SYS-230) |
| assert_m08_source_id_preserved_2 | source[15:0] preserved through scoreboard; no truncation | REQ-M08-F02 (SYS-046) |
| assert_m08_os_le_16_3 | outstanding count ≤16 at all times | REQ-M08-F08 (SYS-046) |
| assert_m08_no_core_modification_4 | rtl/gpgpu/** not modified (file-level + structural check) | REQ-M08-F01/F04 (SYS-021/031) |
| assert_m08_aw_owner_lock_through_wlast_5 | AW-accepted master is owner until WLAST | REQ-M08-F05 (SYS-051) |
| assert_m08_watchdog_bounded_6 | watchdog timeout within 1M cycles raises first-fault | REQ-M08-F06 (SYS-013) |
| assert_m08_perf_counters_increment_7 | inst_cnt + cycle_cnt increment while GPU active | REQ-M08-F07 (SYS-044) |
| assert_m08_dupdb_idle_stable_8 | dup-doorbell FSM resets to IDLE on rst_ni or non-OPERATIONAL | REQ-M08-F09 (SYS-053) |
| assert_m08_dupdb_armed_descriptor_complete_9 | ARMED entry requires descriptor_complete; ARMED_TIMEOUT→SLVERR+rollback | REQ-M08-F09 (B.3) |
| assert_m08_dupdb_launched_no_second_side_effect_10 | duplicate doorbell in LAUNCHED NEVER re-asserts io_host_req_valid | REQ-M08-F09 (SYS-053) |
| assert_m08_dupdb_done_idempotent_11 | duplicate doorbell in DONE returns cached result; NO new side effect | REQ-M08-F09 (SYS-053) |
| assert_m08_wdgi_disarm_idle_12 | watchdog DISARM at rst; counter=0 | REQ-M08-F06 (SYS-013) |
| assert_m08_wdgi_arm_loaded_13 | watchdog ARM loads counter=WATCHDOG_CYCLES on LAUNCHED entry | REQ-M08-F06 (SYS-013) |
| assert_m08_wdgi_timeout_fenced_14 | watchdog TIMEOUT raises first-fault + freezes new launches + drains | REQ-M08-F06 (SYS-013) |
| assert_m08_descriptor_atomic_snapshot_15 | all 19 io_host_req_bits_* latched on the SAME cycle from doorbell_commit_pulse (M08-internal write-decode of DOORBELL.commit; RB-01 Round C3A) | REQ-M08-F09/F10 (B.3/C-15) |
| assert_m08_all_46_gpu_ports_wired_16 | every GPU named port (lines 83-128) is connected by exact name; no `gpu_raw_*` wildcard | REQ-M08-F10 (C-15) |
| assert_m08_cycle_cnt_is_input_17 | io_cycle_cnt is an INPUT to GPU (driven by M08 free-run counter) | REQ-M08-F10 (C-15/2f) |
| assert_m08_icache_invalidate_is_input_18 | io_icache_invalidate is an INPUT to GPU | REQ-M08-F10 (C-15/2f) |
| assert_m08_inst_cnt_is_output_19 | io_inst_cnt_0/1 are OUTPUTS of GPU (surfaced to M05) | REQ-M08-F10 (C-15/2f) |
| assert_m08_epoch_stamped_20 | every AXI4 request into M10 carries a stamped epoch matching scoreboard entry | REQ-M08-F11 (C-09) |
| assert_m08_epoch_mismatch_fatal_21 | epoch mismatch on B/R → response dropped + epoch_fault_o=1 + first-fault | REQ-M08-F11 (C-09) |
| assert_m08_first_fault_payload_hold_until_ack_22 | C3G H-01.A / **C3H F-01/F-03/F-05**: while `first_fault_valid_o` is high toward the aggregator, the payload bundle `{first_fault_code_o, first_fault_reqid_o, first_fault_addr_o, first_fault_syndrome_o}` AND `first_fault_event_epoch_o[15:0]` are held STABLE until `first_fault_ack_i` (LEG_GPGPU req/ack CDC clk_gpgpu→clk_sys); no change/withdraw before ack | REQ-M08-F12 |
| assert_m08_first_fault_event_epoch_stamped_at_capture | **C3H F-03**: on the fault-detection cycle `first_fault_event_epoch_o` == `current_epoch_i` sampled that cycle, and is not updated while `first_fault_valid_o` is high (atomic capture, no back-fill) | REQ-M08-F12 |

## 2. Coverage points
- FSM coverage on duplicate-doorbell (IDLE/ARMED/LAUNCHED/DONE) + launch-watchdog (DISARM/ARM/TIMEOUT) + tl_to_axi.
- Toggle on AXI master ports.
- Scoreboard alloc/free coverage (16-entry).
- Toggle on each of the 19 descriptor pins + io_host_req_valid/ready.
- Toggle on io_host_rsp_valid + io_host_rsp_bits_inflight_wg_buffer_host_wf_done_wg_id.
- Toggle on io_inst_cnt_0/1 + io_cycle_cnt + io_icache_invalidate.
- **GPU core interior excluded from denominator (frozen)**.

## 3. Directed tests
- `m08_single_beat_writes`: random source → verify AWLEN=0, WLAST=1, WSTRB mapping.
- `m08_source_id_scoreboard`: stress 16-outstanding → verify no alias.
- `m08_watchdog_timeout`: stuck warp → expect first-fault at 1M cycles (assert_m08_wdgi_timeout_fenced_14).
- `m08_doorbell_atomic_snapshot`: rapid CSR writes during ARMED → verify all 19 fields latched together (assert_m08_descriptor_atomic_snapshot_15).
- `m08_dup_doorbell_in_launched`: re-write doorbell mid-launch → verify io_host_req_valid is NOT re-asserted (assert_m08_dupdb_launched_no_second_side_effect_10).
- `m08_dup_doorbell_in_done`: re-write doorbell after completion → verify cached idempotent result returned (assert_m08_dupdb_done_idempotent_11).
- `m08_cycle_cnt_input_only`: confirm io_cycle_cnt is driven by M08 free-run counter into the GPU (never tri-stated / never read from GPU).
- `m08_epoch_mismatch`: inject a stale-epoch B response → verify drop + epoch_fault_o=1 + first-fault (assert_m08_epoch_mismatch_fatal_21).
- `m08_port_count_46`: structural assertion — every one of the 46 named GPU ports is wired by exact name; NO `gpu_raw_*` wildcard in the wrapper (assert_m08_all_46_gpu_ports_wired_16).

## 4. Formal targets
- Prove AWLEN=ARLEN=0 invariant.
- Prove ≤16 outstanding.
- Prove source-id preservation (no alias before terminal response).
- Prove a duplicate doorbell NEVER asserts io_host_req_valid twice for the same sequence (SYS-053).
- Prove the watchdog ALWAYS fires within WATCHDOG_CYCLES+1 (no permanent hang).
- Prove all 19 descriptor pins are latched on the same cycle (atomic snapshot).
- Prove epoch_mismatch ALWAYS raises epoch_fault_o (no silent stale response delivered to GPU).
