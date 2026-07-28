---
module: M04b
type: FSM
status: complete
parent: M04
module_type: io
generated: 2026-07-07
---

# FSM — hipi_link_fsm (M04b hipi_link_layer)

Source: arch_doc.md §3.4, mas.md §6, GB/T 46280.3.

## 状态列表

| 状态 | LINK_STATE[2:0] | 描述 |
|------|----------------|------|
| DOWN      | 3'b000 | 链路未上电 / 远端缺失 |
| TRAINING  | 3'b001 | sideband 协商完成，进入 deskew / lane repair / loopback self-test |
| READY     | 3'b010 | 全部 lane 可用，data flit 可双向流动 |
| DEGRADED  | 3'b011 | 部分 lane 不可用，可用子集继续传 flit（降带宽） |
| ERROR     | 3'b100 | link 不可用；irq_link_fatal sticky |
| (reserved)| 3'b101..3'b111 | reserved |

## 转移表

| 当前 | 条件 | 目标 | 副作用 |
|------|------|------|--------|
| DOWN | sideband_remote_presence=1 AND boot_fsm>=S3 | TRAINING | training_start=1 |
| DOWN | otherwise | DOWN | — |
| TRAINING | training_done=1 AND all_lanes_ok | READY | irq_link_degraded clear |
| TRAINING | training_done=1 AND some_lanes_failed | DEGRADED | irq_link_degraded=1 |
| TRAINING | training_timeout (4096 hipi_sb_clk) AND retry<3 | TRAINING | retry++ |
| TRAINING | training_timeout AND retry>=3 | ERROR | irq_link_fatal=1 |
| READY | sideband_remote_loss OR crc_error_rate > threshold | DEGRADED | bandwidth drop |
| READY | fatal_crc OR electrical_fault | ERROR | irq_link_fatal=1 |
| DEGRADED | additional_lane_fail OR retry_exhausted | ERROR | irq_link_fatal=1 |
| DEGRADED | retrain_req (CSR) AND training_ok | READY | — |
| ERROR | csr_reset_link=1 AND boot_fsm in S3 | TRAINING | irq_link_fatal clear after retrain |
| any | U0/U1/U2 low-power entry (link idle > threshold) | READY (with reduced rate) | clock gating permitted |

## 关键架构断言

- `assert_data_plane_quiesced_when_link_not_ready`:
  LINK_STATE != READY implies `memory_d2d_bridge.tl_a_ready == 0` within 16 core_clk cycles
- `assert_no_data_flit_in_DOWN`: LINK_STATE == DOWN implies PAIF valid=0
- `assert_irq_link_fatal_sticky`: irq_link_fatal set in ERROR stays until CSR clear

## 2 GHz 时序预算（FEAS-03 fix，R-06 risk）

Phase-1 行为模型按 2 GHz 单 cycle 实现 PAIF/CRC pipeline；实际综合 signoff 由 `bba-guru-synthesis`
阶段决定。R-06 risk register（mas.md §16）记录：若 2 GHz 不闭时序，三选一 fallback：
(1) PAIF/CRC pipeline 拆 4 级，每级 ≤ 0.125 ns；(2) 降至 1 GHz logic-PHY + DDR 同周期双沿；
(3) lane count 加倍至 144 维持带宽。Phase-1 行为模型不限制该选择，由 synthesis guru 决定。

## Mermaid 状态图

```mermaid
stateDiagram-v2
    [*] --> DOWN
    DOWN --> TRAINING: remote_presence & boot>=S3
    TRAINING --> READY: training_done & all_lanes_ok
    TRAINING --> DEGRADED: training_done & partial_fail
    TRAINING --> TRAINING: timeout & retry<3
    TRAINING --> ERROR: timeout & retry>=3
    READY --> DEGRADED: lane_fail / crc_rate_high
    READY --> ERROR: fatal_crc / elec_fault
    DEGRADED --> ERROR: more_lane_fail
    DEGRADED --> READY: retrain_ok
    ERROR --> TRAINING: csr_reset_link & boot=S3
```
