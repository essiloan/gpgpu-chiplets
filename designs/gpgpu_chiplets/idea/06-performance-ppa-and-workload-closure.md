---
title: "性能、PPA 与工作负载闭合"
type: architecture-specification
status: reviewed
created: 2026-07-11
updated: 2026-07-15
revision: "2026-07-15-full-system-parameter-rtl-consistency-corrected"
document_role: normative-detail
parent_authority: "gpgpu-chiplets.md"
read_order: 7
claude_code_load_id: CC-LOAD-07
claude_code_load_class: required-normative-detail
claude_code_previous: 05-clock-reset-power-and-physical-closure.md
claude_code_next: 07-requirements-artifacts-gates-and-risks.md
---

# 性能、PPA 与工作负载闭合

> **Claude Code load marker | CC-LOAD-07 | REQUIRED-NORMATIVE-DETAIL。** [CC-ENTRY-ARCH 与完整清单](gpgpu-chiplets.md#12-文档集与阅读顺序) · previous: [CC-LOAD-06 | Clock/Reset/Physical](05-clock-reset-power-and-physical-closure.md) · next: [CC-LOAD-08 | Requirements/Gates/Risks](07-requirements-artifacts-gates-and-risks.md)。读取动作：全文装载 workload、KPI、traffic、hierarchical PPA 和 measurement contract；所有 target-not-demonstrated 数值不得改写为已达成结果。

> 本文属于 `gpgpu_chiplets` idea 规范文档集；主文档冻结系统级决策，本文展开对应领域的可执行合同、边界与验证要求。

## Performance and sizing model

### First-order equations

定义：

```text
B_gpgpu_req = sustained_GPGPU_OPS / operational_intensity
B_dram_sust = B_wide_tsv_model_peak * eta_dram_controller * eta_protocol * eta_thermal
B_axi_sust  = B_axi_peak * eta_adapter * eta_data_fabric * eta_backpressure
B_hipi_sust = min(B_paif, B_cpif, B_phy_raw) * eta_phy * eta_link * eta_protocol * eta_scheduler
```

架构约束：

```text
B_dram_sust >= B_gpgpu_req_for_local_cache_misses
B_axi_sust >= B_gpgpu_req_for_local_cache_misses
B_hipi_sust >= model_load_and_result_readback_requirement
latency_tail <= workload_deadline or scheduler_hides_latency
```

对当前双 profile，首要问题不是追求数据中心 TB/s 级 HBM，而是保证 P1 W8 image、FP32 KV、workspace 和系统缓冲在 1 GiB 3D DRAM 内闭合，并分别验证 P0 functional correctness 与 P1 architecture target。外部 HIPI 主要承担模型 provisioning、command、结果读回和 debug，不应成为每 token 主数据通路。

所选1024-bit `clk_mem=500 MHz` 的`64 GB/s`只表示每周期完成一个128-byte **user-data beat** 的单向逻辑上界，不含ECC check bits，也不是physical DDR pin rate或achieved bandwidth。`>=38.4 GB/s`仅是`MEM-SEQ-RD`中aligned/full-line/INCR、无fault/throttle且完成init的60% target-not-demonstrated，不可外推到write、mixed、random、partial-RMW或LLM trace。HIPI不是GPGPU-to-DRAM主路径，不能要求其覆盖该目标。当前PAIF/Flit/CPIF/Lane/rate未冻结，因此不得宣称48 GB/s数字峰值或128 GB/s PHY raw rate。P0/P1 provision-only payload下界为`0.608/0.385 GB/s`，最终width/rate必须加入协议开销和裕量。一阶compute下界为：P1每token约`0.7236 GFLOP`，10 token/s需要`7.24 GFLOP/s`；256-token prefill约`185.25 GFLOP`，5 s需要至少`37.1 GFLOP/s`effective。当前SV只证明2 SM与每SM 32 FP lane；`64 GFLOP/s`是“每lane每cycle一个FP32 FMA”的条件性issue-width ceiling，TensorCore/指令组合/stall/kernel mapping均未计入。raw `io_inst_cnt_0/1`绑零且`io_cycle_cnt`为输入，性能evidence必须来自wrapper-owned 64-bit counters和trace，而不是这些raw端口。

需要补齐的性能模型：

| 模型项 | 必须记录 |
|---|---|
| Model footprint | P1 384,618,240-byte W8 image、83,886,080-byte FP32 KV、workspace peak；禁止完整 FP32 mirror。 |
| DRAM traffic per token | decode 阶段每 token 权重读取、KV 读写、激活读写。 |
| Prefill traffic | P0 128-token、P1 256-token prompt 的 burst pattern、operator trace 与 TTFT 预算。 |
| Ventus occupancy | 2 SM 下 warp/wave occupancy、memory stall、SIMT divergence。 |
| AXI utilization | GPGPU memory adapter AXI master、HIPI host AXI master、`dram_stack_controller` slave 的带宽和 backpressure。 |
| ECC/RMW amplification | partial `WSTRB`触发的read-modify-write次数、old-data UE abort、line hazard等待与额外read/write bytes。 |
| Maintenance interference | refresh debt/forced/overdue、scrub bytes/deadline、BIST/fault-injection与thermal throttle对service latency的影响。 |
| HIPI traffic | 模型加载、host_req/host_rsp、结果读回、debug trace，不作为主权重读取路径。 |

### Sizing rules

- HIPI target must be derived from model-load、command、result-readback、debug/RAS traffic；它不是 GPGPU-to-DRAM 主数据通路。
- wide-TSV/DRAM model target must be derived from GPGPU local-cache-miss traffic and workload bytes/token, not from a convenient RTL width。
- Sustained bandwidth target must be lower than peak by explicit efficiency factors。
- Read latency budget must include GPGPU L2 miss、TL-like/AXI adapter buffering、AXI4 data-fabric arbitration、DRAM stack-controller row/refresh behavioral latency 和 response return path。
- Write path must account for HIPI 8:1 width packing、one-active-W serialization、write response、all-zero/partial strobe、ECC RMW；baseline不做跨独立AXI transaction的write combining。
- QoS must guarantee management/security/debug progress even under saturated GPGPU memory traffic。
- Tail latency must be measured, not only average GB/s。
- 当前 GPGPU raw memory port、AXI data fabric 与 DRAM stack controller 都固定为 1024-bit / 128-byte beat；baseline 应优先保持这一宽度，先闭合协议转换、source/ID scoreboard、burst 合法化和 backpressure。Logical TSV payload 同为 1024 bit，physical lane realization 仍由 package gate 关闭。

### Traffic matrix template

```yaml
traffic_matrix:
  - source: gpgpu_subsystem_wrapper
    target: dram_stack_controller
    type: read_write_data
    coherency: non_coherent
    sustained_gbs: "TBD-blocking: OI-PERF-001"
    peak_gbs: "TBD-blocking: OI-PERF-002"
    max_outstanding: 16
    burst_bytes: 128
    ordering_domain: per_allocated_axi_id
    qos_class: bulk
    security_domain: device_local_static_aperture
    system_watchdog_budget_ns: "TBD-blocking: OI-PERF-003; not an AXI protocol timeout"
    verification:
      - random_burst
      - backpressure
      - axi_error_to_gpgpu_wrapper_fail_stop
      - reset_during_outstanding
  - source: external_host_via_hipi_bulk
    target: dram_stack_controller
    type: model_load_and_result_data
    coherency: non_coherent
    sustained_gbs: "TBD-blocking: OI-PERF-004"
    peak_gbs: "TBD-blocking: OI-PERF-005"
    max_outstanding: 8
    standard_side_beat_bytes: 16
    standard_side_beats_per_transaction: "8..128 in multiples of 8; final HIPI clause evidence required"
    internal_beat_bytes: 128
    internal_beats_per_transaction: "1..16"
    ordering_domain: axi_id_and_channel_ordering_plus_abi_operation_sequence
    qos_class: host_bulk
    security_domain: static_aperture
    system_watchdog_budget_ns: "TBD-blocking: OI-PERF-006; not an AXI protocol timeout"
    verification:
      - compatibility_fail_closed
      - address_firewall_negative
      - width_pack_serialize_strobe_last_resp
      - complete_error_burst
  - source: external_host_via_hipi_control_or_authorized_jtag
    target: gpgpu_command_csr_or_system_csr
    type: axi4_lite_command_status_debug
    max_outstanding_global: 1
    simultaneous_read_write_outstanding: false
    ordering_domain: single_owner_single_operation_plus_abi_sequence
    qos_class: control_management
    security_domain: lifecycle_authorized_static_aperture
    verification:
      - aw_w_half_transaction_and_quiescent_handover
      - doorbell_full_strobe_atomicity
      - decerr_vs_slverr_mapping
  - source: primary_system_controller
    target: local_logic_die_blocks
    type: management
    qos_class: management_high
    must_progress_under_data_saturation: true
```

`AxQOS`在full data fabric固定为0；上表`qos_class`是project scheduler/accounting分类，不是AXI wire priority。AR/AW fairness按eligible grant opportunity计量，不能把downstream stall或W owner未完成的周期计入等待上限。所有watchdog值属于system policy，必须分别报告detect、quiesce、legal error-completion或fail-stop/reset阶段；性能模型不得假设watchdog可以early-B或short-R。

### Workload metric boundary 与 performance budget closure

所有性能门限状态统一为 `target-not-demonstrated`。为避免把模型 provisioning、warm inference、P0/P1 和数值精度混成一个 KPI，`kpi_qualification.yaml` 必须冻结以下 profile：

| Profile | 边界 | 当前 target 与状态 |
|---|---|---|
| `P0-FUNCTIONAL` | stories15M FP32；prompts 1/16/64/128；output<=128；对 CPU reference | greedy token 全等；operator `atol<=1e-5, rtol<=1e-4` |
| `P0-WARM-PERF` | 128-token prompt / 128-token output；权重预驻留 | warm TTFT `<=200 ms`；decode `>=100 token/s` |
| `P1-CORRECTNESS` | SmolLM2-360M group-64 W8-storage/FP32-execute；prompts 1/32/128/256；output<=256 | 对同 W8 format CPU reference greedy token 全等；quantized perplexity 增幅 `<=1.00%` |
| `P1-WARM-PERF` | 256-token prompt / 256-token output；context cap=1024；权重预驻留 | warm TTFT `<=5000 ms`；decode `>=10 token/s`；median/p95 ITL `<=100/150 ms` |
| `PROVISION-ONLY` | 从首个 model byte 提交到完整 image load、size/revision/integrity status 与 load fence 完成；不含 launch/prefill/first output | P0/P1 分别 `<=100/1000 ms`；对应最低 payload `0.608/0.385 GB/s`，实际带宽另加协议开销与裕量 |
| `COLD-E2E` | 非驻留模型状态下，从 host submit 到 first output；等于 provision + command + warm compute + completion + margin | `target-not-demonstrated`；目标值 `TBD-blocking: OI-PERF-007`，且不得小于相应 `PROVISION-ONLY + WARM-TTFT` 组成项 |
| `MEM-SEQ-RD` | 128-byte aligned、full-line、INCR、覆盖8个layer/group gangs及64个bank slices、init complete、无fault/thermal throttle | sustained user payload `>=38.4 GB/s`；报告refresh开销；不得按64 GB/s peak判pass |
| `MEM-SEQ-WR` | 同等aligned/full-line sequential write；B只在commit后返回 | target由G3 trace冻结；报告write commit、turnaround与B tail，不继承read target |
| `MEM-MIXED` | 固定read/write ratio与direction-switch burst distribution | 报告per-direction payload、turnaround cycles、p50/p95/p99 latency和starvation |
| `MEM-RANDOM` | deterministic seed；full 1 GiB、8-gang/64-bank-slice与row-hit/miss分布可复现 | 报告gang conflict、row hit/miss、queue/return-buffer high-water与fairness |
| `MEM-PARTIAL-RMW` | byte/slice mask classes、同line并发、injected old-data UE | 验证原子RMW、无lost update、UE不commit；报告read/write amplification |
| `MEM-RAS-THERMAL` | refresh debt、scrub、CE/UE、invalid-read、temp_warn/temp_crit | deadline/containment正确；性能只作degraded evidence，不与clean target混算 |

Warm TTFT 不包含首次 model provisioning，但包含 HIPI command、descriptor acceptance、prefill、first decode 和 completion visibility。每个 profile 先执行 5 次 warmup，再执行 30 次 measured runs；报告必须给出 profile ID、model revision/size、prompt/output、sampling、clock、DRAM profile、simulator/build ID。只写“TTFT 通过”而缺少这些边界视为无效证据。

```text
TTFT_e2e = t(first_output_visible_to_host) - t(host_submit)
ITL_i    = t(output_token_i) - t(output_token_(i-1)), i >= 2
TPS_decode = (N_output - 1) / (t(last_output) - t(first_output))
T_e2e = TTFT_e2e + sum(ITL_i)

TTFT_e2e = T_host_submit + T_HIPI_command + T_command_accept + T_prefill
           + T_first_decode + T_completion_visibility

TPS_bound <= min(
  sustained_compute_ops / operations_per_output_token,
  sustained_memory_Bps / DRAM_bytes_per_output_token,
  control_and_launch_service_rate
)
```

每次 benchmark 必须固定并记录：model repository revision、source/image size、quantization mode、prompt token count、output token count、batch/concurrency=`1`、sampling/decoding policy、cold/warm cache、preloaded/non-preloaded weights、clock frequency、DRAM model、HIPI model、simulator/build ID。统计口径至少同时报告 min/median/p95/max；不得只选择平均值宣称满足。

`workload_performance_budget.yaml` 必须把 TTFT 拆成 host/HIPI、command acceptance、prefill、memory、compute、completion 六段，把 decode 拆成 operations/token、bytes/token、memory stall、adapter/data-fabric stall 和 control overhead。Memory counter最少覆盖accepted/completed user bytes、AXI transaction/beat、read/write/maintenance queue occupancy与high-water、return-buffer occupancy、row hit/miss、bank conflict、turnaround、refresh debt/forced/overdue、scrub bytes/pass/deadline、ECC CE/UE/invalid-read、RMW count/stall/abort、thermal throttle和per-requester latency histogram。所有`TBD`都应由trace counter、cycle-accurate simulation或post-synthesis timing/power evidence关闭。只有model footprint、KV/activation peak、bytes/token、各memory profile与2-SM utilization同时闭合，才允许提升prefetch、outstanding、IRQ或QoS等B级优化。

### Hierarchical PPA evidence budget

总 PPA envelope 不能平均分配，也不能把 frozen GPGPU 或 black-box block 记为零。`ppa_budget.yaml` 必须先记录 frozen IP 的 measured/estimated evidence，再把 `72 mm² / 18 W` implementation target 的剩余量分配给 top-level integration：

```yaml
ppa_budget:
  hard_envelope: {area_mm2: 80, power_w: 20}
  implementation_target: {area_mm2: 72, power_w: 18}
  analysis_context:
    pdk: asap7
    owner_role: physical_design_owner
    close_by_gate: synthesis_entry
    open_item_ledger_ref: "open_item_ledger.yaml#OI-PPA-001..OI-PPA-003"
    corner: "TBD-blocking: OI-PPA-001"
    voltage: "TBD-blocking: OI-PPA-002"
    clock_plan_id: CLKPLAN_F0_500
    clock_domains_mhz: {clk_sys: 500, clk_gpgpu: 500, clk_mem: 500, clk_hipi: 500}
    ancillary_clock_profile: {ref_clk_mhz: 25, ref_clk_role: ancillary_reference_monitor_input, clk_hipi_sideband: "TBD-blocking: OI-HIPI-004", hipi_phy_forwarded_recovered: "TBD-blocking: OI-HIPI-004", jtag_tck_profile: "JTAG_TCK_S0 target-not-demonstrated 25 MHz nominal/50 MHz planning ceiling", scan_shift_profile: "SCANPLAN_S0 target-not-demonstrated 50 MHz planning ceiling; final value post-insertion sized"}
    clock_source_model: four_top_level_500mhz_primary_inputs_no_synthesizable_ref_clock_multiplier
    clock_gating_activity: {roots: running, required_control_leaves: running, bulk_leaf_state: reported_per_benchmark}
    evaluated_not_selected_clock_plans: [CLKPLAN_F1_1000, CLKPLAN_F2_2000]
    activity_source: "TBD-blocking: OI-PPA-003"
  blocks:
    - name: frozen_gpgpu
      status: unknown_until_hierarchical_synthesis
      provenance: report_path_or_estimation_method
    - name: gpgpu_wrapper_and_id_scoreboard
      status: unknown
    - name: axi4_data_fabric_2m1s
      status: unknown
    - name: axil_control_fabric_1m2s
      status: unknown
    - name: hipi_endpoint_behavioral_logic
      status: unknown
    - name: dram_stack_controller
      status: unknown
    - name: csr_controller_security_ras_dfx
      status: unknown
  reconciliation:
    sum_area_le_implementation_target: unchecked
    sum_power_le_implementation_target: unchecked
    residual_margin_to_hard_envelope: unchecked
```

每个 block 必须标记 `measured / estimated / modeled / unknown` 和 report/provenance。只有 hierarchical synthesis、P&R 和 named-activity power report 能把 `unknown` 晋级；missing block、black box 或 unannotated activity 不得按零计算。
