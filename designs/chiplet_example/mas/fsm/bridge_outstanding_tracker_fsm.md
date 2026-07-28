---
module: M03f
type: FSM
status: complete
parent: M03
module_type: interconnect
generated: 2026-07-07
---

# FSM — bridge_outstanding_tracker (M03f)

Source: arch_doc.md §3.3, data_flow.md §1, mas.md §6, mas.md §5.6 (CON-04 fix).

## Outstanding cap invariant（CON-04 fix）

```text
SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH (=32)
```

- 任一 source_id_table ALLOC 必须先 reserve 一个 outstanding_tracker entry：
  `M03b ALLOC → M03f reserve`（顺序固定，违例触发 `assert_alloc_reserve_order`）。
- 任一 release 必须同时 release 两表：`M03f release → M03b release`（顺序固定）。
- 当 outstanding_tracker 占用 ≥ `OUTSTANDING_CAP-1` 时，向 M03b 发 `alloc_block=1`，
  M03b 进入 `FULL_BACKPRESSURE`、`tl_a_ready=0`。
- 当 HIPI ARQ 接近满（M04b 反压 `axi_*_ready=0` 持续），bridge 主动 gate 一拍以避免
  HIPI 端 backpressure 传导到 GPU 引起 source_id_table 抖动。

`L0-M03-008: cap_invariant_hold` 验证：把 32 个 entry 全部 outstanding（mixed read/write），
发第 33 个请求时验证 `tl_a_ready=0` 在 1 cycle 内拉低；HIPI ARQ 不溢出（`ARQ_DEPTH=32` 守住）。

## 状态列表（per outstanding entry）

| 状态 | 描述 |
|------|------|
| IDLE       | 表项空闲，可分配 |
| TRACK      | 已分配；等待 B resp (write) 或 8×R beats (read) |
| TIMEOUT    | counter 超 `TIMEOUT_CYCLES` 阈值；触发 error response |
| ERR_WAIT   | 已发出 poison D beat (`tl_d_param[0]=1`，仅释放 source_id slot，详见 §5.7 bridge_error_policy)，等待 GPU 接 D.ready |

> 注：`TIMEOUT_CYCLES` counter 仅在该 entry 处于 TRACK 状态时累加（FEAS-06 备注，可延后）。

## 转移表

| 当前 | 条件 | 目标 | 副作用 |
|------|------|------|--------|
| IDLE | source_id_table ALLOC success (M03b alloc → M03f reserve) | TRACK | counter=0; outstanding_id allocated |
| TRACK | b_valid (write) OR r_last (read, after 8 beats × 128b; CON-02 burst contract) | IDLE | M03f release → M03b release（顺序）|
| TRACK | counter == TIMEOUT_CYCLES | TIMEOUT | set BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1; irq_bridge_error=1 |
| TIMEOUT | always (1 cyc) | ERR_WAIT | emit poison D beat (`tl_d_opcode=AccessAck, tl_d_param[0]=1`) — §5.7 bridge_error_policy; releases source_id slot only, NOT a GPU-decodable error |
| ERR_WAIT | tl_d_ready=1 (GPU accepted poison D) | IDLE | release entry; sticky bit remains until W1C clear |

## bridge_error_policy 对接（Iter3 Fix 1，取代旧 R-05 表）

旧版本（Iter2 之前）的 "D-like error opcode 映射 (R-05)" 表把 `tl_d_param[2:0]` 当作
"error category" 编码（`param[0]=1` = TIMEOUT 等）。**Iter3 起该表已废弃**，理由：经查
`designs/chiplet/rtl/gpgpu/L2cache/SinkD.sv`，frozen GPU 的 SinkD 不解码 `tl_d_param` 为
transaction-error flag。权威错误聚合改用 host-visible sticky CSR `BRIDGE_ERROR_STATUS`，
详见 mas.md §5.7 `bridge_error_policy`。

| 错误源 | sticky bit (BRIDGE_ERROR_STATUS) | irq | D-response | 备注 |
|--------|----------------------------------|-----|------------|------|
| BRIDGE_DECODE    | bit 0 | irq_bridge_error    | poison D (`param[0]=1`) only to release source_id slot | 地址 / window 越界 |
| BRIDGE_TIMEOUT   | bit 1 | irq_bridge_error    | poison D | counter 超 TIMEOUT_CYCLES |
| HIPI_LINK_ERROR  | bit 2 | irq_link_fatal     | poison D after link_recovery_timeout drain | LINK_STATE==ERROR 或 remote_presence=0 mid-tx |
| MEM_ECC_FATAL    | bit 3 | irq_mem_ecc        | poison D | proxy irq_mem_ecc_fatal raised |
| SECURITY_FAULT   | bit 4 | irq_security_fault | poison D | Fix 5b: addr outside WIN_BASE..+WIN_LIMIT |

`tl_d_param[0]=1` 的语义在所有错误类别下都是 "release source_id slot only"；**frozen GPU 不会**
decode 此 bit 为 error。权威错误记录是 sticky `BRIDGE_ERROR_STATUS`，host 通过 CSR W1C 清除。

> poison D beat 不允许在任何错误类别下省略 — 否则 source_id slot 永远卡住 outstanding_tracker
> 占用一个 entry，违反 CON-04 invariant。

## 关键架构断言

- `assert_no_outstanding_leak`: TRACK -> IDLE only via b_valid/r_last or ERR_WAIT
- `assert_tl_a_ready_drops_on_table_full`: outstanding_tracker full (== OUTSTANDING_CAP) implies tl_a_ready=0 within 1 cycle
- `assert_tl_a_ready_drops_within_4_cycles_on_link_down`: LINK_STATE != READY → tl_a_ready=0 within 4 core_clk cycles (FEAS-05 fix，详见 §5.8)
- `assert_sticky_bit_set_on_any_error`: 任一错误类别触发 → 对应 BRIDGE_ERROR_STATUS bit 必须在 1 cycle 内 set
- `assert_no_silent_success_on_error`: bridge 不允许对触发 sticky error 的事务 emit `tl_d_param=0` AccessAck-success（Iter3 Fix 1，L3-007）
- `assert_cap_invariant_hold` (CON-04 fix): SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH at all times

## Mermaid 状态图

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> TRACK: alloc_success (M03b alloc, M03f reserve)
    TRACK --> IDLE: b_valid | r_last (M03f release, M03b release)
    TRACK --> TIMEOUT: counter==THRESHOLD
    TIMEOUT --> ERR_WAIT: always
    ERR_WAIT --> IDLE: tl_d_ready
```
