---
title: Chiplet MAS — Verification Plan Seed
design_name: chiplet
parent: ./mas.md
status: complete
created: 2026-07-07
---

# Verification Plan Seed — Chiplet

L0 单元级 → L4 系统级（PRD NFR-5, arch_doc §4.4, 附录 §9.5）。每层独立 checker。

## L0 — 单元级（per module）

### M01 control_plane_master
- L0-M01-001: boot_fsm 状态转移（S0→S1→...→S8 顺序）
- L0-M01-002: data plane gating assertion 在 S0..S6 期间 tl_a_ready==0
- L0-M01-003: irq_aggregator sticky + mask 行为
- L0-M01-004: io_cycle_cnt 在 core_clk 下计数正确（E-02）
- L0-M01-005: io_icache_invalidate CSR 触发位（E-03）

### M03 memory_d2d_bridge
- L0-M03-001: source_id_table alloc 满反压（M03b FSM FULL_BACKPRESSURE → tl_a_ready=0）
- L0-M03-002: addr_window_remap base+offset；越界 → BRIDGE_DECODE error
- L0-M03-003: width_adapter 1024b → 8×128b beat 拆分；mask 128b → 8×16b w_strb
- L0-M03-004: outstanding_tracker timeout → set `BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1` (sticky), `irq_bridge_error=1`, emit poison D beat (`tl_d_opcode=AccessAck, tl_d_param[0]=1`) to release source_id slot（Iter3 Fix 1，§5.7 取代 R-05）
- L0-M03-005: bridge 可处理 max outstanding = SRC_ID_TABLE_DEPTH = 32
- L0-M03-006: spike_info_pc/vaddr 透传到 debug trace（E-01）
- **L0-M03-007: axi_size_translation**（CON-03 fix）— 验证 bridge 组合函数 `tl_size_to_axi_size()`
  在 `tl_a_size = 0, 4, 7, >7` 边界下的输出（`axi_ar_size/aw_size = 0, 4, 7, saturate 7 + irq`）。
- **L0-M03-008: cap_invariant_hold**（CON-04 fix）— 32 个 entry 同时 outstanding（mixed read/write），
  发第 33 个请求时验证 `tl_a_ready=0` 在 1 cycle 内拉低、HIPI ARQ 不溢出（`ARQ_DEPTH=32`）。
  验证 invariant `SRC_ID_TABLE_DEPTH == OUTSTANDING_CAP <= ARQ_DEPTH`。
- **L0-M03-010: source_table_timing_breakup**（FEAS-02 fix）— 验证 M03b ALLOC_HASH (F2a) +
  ALLOC_MATCH (F2b) 两级 pipeline 行为正确；hash 碰撞严重时走 full 32-entry retry 慢路径。
- **L0-M03-011: frozen_gpu_d_param_ignored**（Iter3 Fix 1，COV-05 CLOSED）— 驱动 `tl_d_param[0]=1`
  作为正常 completion 的一部分；验证 frozen GPU **不**把它当作 error（应接受 data）。然后 set
  `BRIDGE_ERROR_STATUS` bit；验证 `irq_bridge_error` asserts。语义上 frozen GPU SinkD.sv 不消费
  `tl_d_param` 为 error flag，poison D 仅作为 source_id 释放通道。
- **L0-M03-012: bridge_fatal_error_policy**（Iter3 Fix 1）— 注入 `BRIDGE_DECODE` /
  `BRIDGE_TIMEOUT` / `HIPI_LINK_ERROR` / `MEM_ECC_FATAL` / `SECURITY_FAULT`（Fix 5b）；验证：
  (a) 对应 sticky bit set in `BRIDGE_ERROR_STATUS`；(b) `irq_*` asserts；(c) `tl_a_ready` 在
  ≤ 4 core_clk cycles 内拉低；(d) 新 `tl_a` 被阻塞直到 sticky bit 清除且 `LINK_STATE==READY`。
- **L3-007: no_silent_success_on_bridge_error**（Iter3 Fix 1）— 触发每个错误类别，验证 bridge
  **从不** 对失败事务 emit `tl_d_param=0` AccessAck-success；poison D（`tl_d_param[0]=1`）允许，
  但必须同时 set sticky bit。

### M04/M11 hipi_endpoint
- L0-M04-001: protocol_loopback（CSR-driven 内部 TX→RX）
- L0-M04-002: remote_loopback（memory 端 RX 后直接回 TX）
- L0-M04-003: CRC-9 单/双比特错误注入 → ARQ replay
- L0-M04-004: ECC-10 单/双比特错误注入 → 纠错/不可纠正
- L0-M04-005: ARQ replay buffer drop 后正确重传
- L0-M04-006: U0/U1/U2 low-power entry/exit
- L0-M04-007: LINK_STATE 在 DOWN/TRAINING/READY/DEGRADED/ERROR 间正确转移

### M05 hipi_elec_phy_model
- L0-M05-001: lane reversal / repair 行为正确
- L0-M05-002: scramble/descramble 与协议规范一致
- L0-M05-003: deskew 收敛

### M12 memory_proxy_model
- **L0-M12-001: M12a axi_burst_reshape**（FEAS-01 fix，替代旧 AxSIZE fixup 测试）— bridge 端
  发 `len=7, size=4` 的 8 beat × 128b 写；验证 M12a 在 VIP 端发 `len=0, size=7` 单 beat 1024b；
  反向读路径同。VIP 的 `aw_size`/`ar_size` 字段被 VIP 忽略，但 M12a 仍按 AXI 规范驱动 `size=7`。
- **L0-M12-006: burst_contract_match**（CON-02 fix）— bridge 端发 `len=7, size=4` 的 cache line
  读/写，proxy 端必须向 VIP 呈现 `len=0, size=7`，`r_last`/`w_last` 在 bridge 侧第 8 个 beat
  或 VIP 侧第 1 个 beat 正确拉高。
- L0-M12-002: addr_decode_48to28 越界（超出 256 MB VIP 实际容量）→ 报 error（C-02）
- L0-M12-003: cfg_read_latency / cfg_write_latency 生效
- L0-M12-004: thermal throttle 按 cfg_thermal_throttle_pct 在每 100-cycle 窗口 gate
  `s_axi_r_ready`/`s_axi_aw_ready` 共 pct 个 cycle（AMB-03 fix 语义）
- L0-M12-005: ECC single-bit corrected / double-bit fatal 上报

### M13 DRAM_AXI_VIP（frozen — 仅复测）
- L0-M13-001: 100% byte-level read-after-write，含 partial write (mask)
- L0-M13-002: burst_max=256 行为
- L0-M13-003: error_inject ppm 行为（与 CONFIG 一致）
- **L0-M13-* formal-equivalence and microbench gate**（COV-02 fix）— 因 GPU 内部不可扫描，
  L0-M13-* 是 GPU 功能正确性的**唯一**保证。微基准覆盖 IFetch / data load/store / atomic 主要
  操作码；与 Ventus GPGPU software emulator (ventus-llvm simulator) 输出做指令级对比。

## L1 — 子系统级（intra-chiplet）

- L1-001: GPU + bridge 集成：A channel 发出后 bridge 正确分配 source/ID
- L1-002: bridge + hipi_endpoint_compute：AXI5 → HIPI Packet → PAIF 正确
- L1-003: hipi_endpoint_memory + memory_proxy_model：HIPI → AXI4 → DRAM_AXI_VIP
- L1-004: control_plane_master 驱动 boot FSM 完整序列

## L2 — 跨 chiplet（D2D 链路）

- L2-001: protocol loopback（compute 内部 TX→RX）
- L2-002: remote loopback（memory 端 RX→TX）
- L2-003: full link training + READY
- L2-004: link down 注入（kill remote_presence）→ DEGRADED/ERROR 转移 + data plane gating

## L3 — 端到端功能

- L3-001: aligned 128B read stream 带宽 ≥ 128 GB/s（PRD KPI）
- L3-002: aligned 128B write stream 带宽
- L3-003: mixed IFetch + data stream bridge utilization ≥ 60% peak（沿用 L3-006 的精确定义，AMB-01 fix）
- L3-004: DRAM read/write 100% byte-level correctness（scoreboard L0-L3）
- L3-005: bridge TIMEOUT 触发后 `BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT]=1` set + poison D beat 返回 GPU（Iter3 Fix 1，§5.7）
- **L3-006: bridge_utilization_mixed**（AMB-01 fix）— 精确定义：
  ```
  Bridge utilization = (sustained GPU.io_out_a_0_valid==1 cycles where tl_a_ready==1)
                       / total cycles in 10k-cycle window
  ```
  排除 boot/idle（`boot_fsm_state != S8`）。Traffic generator：
  - 50% IFetch：`tl_a_size=5`（32B），地址在 `[0x0, 0x1000_0000)` 随机顺序读
  - 50% data load/store：`tl_a_size=7`（128B），地址在 `[0x1000_0000, 0x2000_0000)` 随机；
    70% load (Get), 30% store (PutPartialData)
  - 随机 `tl_a_source[15:0]`，覆盖整个 16-bit source ID 空间
  - 背压：`cfg_thermal_throttle_pct=0`，VIP latency=default
  - PASS 准则：≥ 60% utilization 持续 3 个独立随机 seed

## L4 — 系统级（含 reset / power）

- L4-001: full boot sequence S0..S8（含 boot_fsm_state CSR visibility）
- L4-002: reset injection at random points (boot_fsm, link_state, in-flight AXI)
- L4-003: data plane gating assertion under link down（**≤4 core_clk 反压**，FEAS-05 fix / §5.8；原 16 cycle 已废弃）
- L4-004: irq_link_fatal / irq_bridge_error / irq_mem_ecc / **irq_security_fault** 上报到 host（Fix 5b）
- **L4-005: post-synth STA across PVT corners**（COV-01 fix）— WNS ≥ 0 at all corners listed in §7 PVT matrix
- **L4-007: link_down_quiesce**（Iter3 Fix 6）— 驱动 `LINK_STATE != READY` mid-flight；验证：
  (a) source_id alloc 在 ≤ 1 cycle 内冻结；(b) `tl_a_ready` 在 ≤ 4 cycles 内拉低；(c) in-flight
  outstanding 按 §5.8 per-category disposition 处理（BRIDGE_DECODE/SECURITY_FAULT → poison D + fatal-halt；
  BRIDGE_TIMEOUT → retry up to MAX_RETRY=2；HIPI_LINK_ERROR → drain or wait link_recovery_timeout=1024；
  MEM_ECC_FATAL → poison D + fatal-halt）。
- **L4-008: security_fault_on_window_violation**（Iter3 Fix 5b，CON-06 CLOSED）— 驱动
  `tl_a_address` 落在 `WIN_BASE..WIN_BASE+WIN_LIMIT` 之外且 `tl_a_opcode ∈ {Get, PutFull,
  PutPartial, Arithmetic, Logical}`；验证 `irq_security_fault` asserts 且 `BRIDGE_ERROR_STATUS[4]`
  (SECURITY_FAULT) set；新 `tl_a` 被 fatal-halt。

## 覆盖率目标

| 类型 | 目标 |
|------|------|
| 功能覆盖（上述所有 L0-L4 checkpoint）| 100% |
| 代码覆盖率（line/branch/toggle）| ≥ 95% (new IP); frozen IP 不强制 |
| AXI 协议覆盖（bridge/master/slave）| 100% 协议规则（用 AXI checker VIP） |
| HIPI 协议覆盖（PL/DL）| Packet/Flit/CRC/ECC/ARQ 各 100% |

## 工具链

- 仿真：Verilator 5.012（`bb-invoke-verilator`）+ UVM-like SV testbench
- Coverage：Verilator coverage.dat + `bb-collect-coverage`
- 形式：CDC `bb-check-cdc`、AST `bb-parse-ast`、信号路径 `bb-trace-signal-path`
- Spec review：`bb-spec-review` 对本 MAS 做对抗评审（Step 11）

## 错误注入矩阵

| 注入点 | 工具 | 检查 |
|--------|------|------|
| HIPI CRC single/double | M06c err_inject_mux | ARQ replay / LINK_STATE=DEGRADED |
| HIPI ECC single/double | 同 | corrected / fatal |
| HIPI ARQ drop | 同 | replay success |
| Mem ECC single/double | M12 cfg | corrected / fatal |
| Bridge timeout | M03h TIMEOUT_CYCLES 调小 | Sticky BRIDGE_ERROR_STATUS[BRIDGE_TIMEOUT] + poison D beat (Iter3 Fix 1，§5.7) |
| Link loss | sideband remote_presence=0 | LINK_STATE 转移 + data gating；新 L4-007 验证 quiesce 时序 |
| Window violation | tl_a_address outside WIN_BASE..WIN_BASE+WIN_LIMIT | **irq_security_fault** asserts + BRIDGE_ERROR_STATUS[4] set（Fix 5b，L4-008） |

## §7 PVT matrix（COV-01 fix）

> PRD NFR-1/NFR-2 原仅说"typical corner"，但实际 chiplet 必须在多 PVT 角闭时序。下列 corner
> 列表引用 `.claude/references/asap7_corners.md` 的 ASAP7 7nm 标准角。所有 post-synth STA
> 与 L4-005 验证必须覆盖下列全部 corner。

| Corner | Process | Voltage | Temp | 用途 | 验证内容 |
|--------|---------|---------|------|------|----------|
| TT 0.7 V 25 °C | Typical-Typical | 0.7 V | 25 °C | 标称典型（baseline）| post-synth STA WNS ≥ 0；功能仿真 baseline |
| SS 0.63 V -40 °C | Slow-Slow | 0.63 V | -40 °C | low-Vdd cold corner（最坏 setup）| post-synth STA WNS ≥ 0；boot FSM cold start |
| SS 0.7 V 125 °C | Slow-Slow | 0.7 V | 125 °C | hot corner（leakage/heat）| post-synth STA WNS ≥ 0；thermal throttle 验证 |
| FF 0.77 V 0 °C | Fast-Fast | 0.77 V | 0 °C | high-Vdd cool corner（最坏 hold）| post-synth STA WHS ≥ 0；hold violation check |

**验证手段**：
- `bb-invoke-yosys` 在每个 corner 跑独立综合（用对应 ASAP7 liberty `.lib`）。
- `bb-invoke-opensta` 在每个 corner 跑 STA，导出 WNS/TNS/WHS 报告。
- 功能仿真（Verilator）至少覆盖 TT 0.7 V 25 °C 一个 corner；其余 corner 仅 STA。
- 链接到 `L4-005`：所有 4 个 corner 必须 WNS ≥ 0，否则 synthesis guru 触发 R-06 风险缓解。

**引用**：`.claude/references/asap7_corners.md` 提供完整 ASAP7 corner 列表（含更极端的 SS 0.55 V、
FF 0.9 V 等）；Phase-1 仅强制上表 4 个，其余 corner 视项目需要追加。
