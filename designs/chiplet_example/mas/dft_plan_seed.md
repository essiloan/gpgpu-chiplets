---
title: Chiplet MAS — DFT Plan Seed
design_name: chiplet
parent: ./mas.md
status: complete
created: 2026-07-07
---

# DFT Plan Seed — Chiplet

## 1. JTAG TAP（M06a）

- IEEE 1149.1 兼容（Phase 1 行为模型）
- 端口：`jtag_tck` (= `hipi_sb_clk` 复用), `jtag_tms`, `jtag_tdi`, `jtag_tdo`, `jtag_trst_n`
- 指令寄存器宽度：8 bit
- 支持 TAP 指令：
  - `EXTEST` (0x00) — boundary scan（pad-level）
  - `SAMPLE` (0x01) — 静态采样
  - `IDCODE` (0x02) — 返回 32-bit chip ID
  - `BYPASS` (0xFF)
  - `MBIST_EN` (0x10) — 启动 memory BIST
  - `LBIST_EN` (0x11) — 启动 logic BIST
  - `DEBUG_LOCK` (0x20) — 锁定 debug plane（量产安全模式）
  - `DEBUG_UNLOCK` (0x21) — 解锁（需 token）

## 2. 扫描链

| 链号 | 名称 | 长度（估）| 覆盖 |
|------|------|-----------|------|
| 0 | `core_chain` | ~6K FF | bridge、control_plane、tl_a_d_slave/source_id_table/width_adapter 等 M03 内部 FF（**M02 GPU 内部不扫描**，COV-02 fix）|
| 1 | `hipi_chain` | ~5K FF | M04、M11 PL/DL/logic PHY |
| 2 | `mem_chain`  | ~2K FF | M12 memory_proxy（不含 frozen M13 DRAM_AXI_VIP 内部 FF）|
| 3 | `dbg_chain`  | ~1K FF | M06 debug plane |

> **COV-02 fix**：M02 GPU 内部 **不**扫描——frozen `GPU.sv:82-131` 黑盒无 `test_mode`/`scan_en`
> 端口（已与 RTL 评审确认）。Phase 1 GPU 功能正确性的唯一保证是：
> 1. `L0-M13-*` 端到端 scoreboard（详见 `verif_plan_seed.md`）
> 2. 微基准（microbench）覆盖 IFetch / data load/store / atomic 主要操作码
> 3. 与 Ventus GPGPU software emulator (ventus-llvm simulator) 输出做指令级 formal-equivalence 对比
>
> 原"wrapper 必须支持 `test_mode` 旁路 GPU 内部 flip-flop"的描述已删除——不可实现。
> 如项目要求 GPU scan 覆盖，需解冻 GPU RTL 重新跑 Chisel 生成 + scan insertion；此项作为
> `Q-MAS-04`（详见 mas.md §15）留待 Phase 2 评估。

## 3. BIST

### 3.1 MBIST（memory BIST）
- 覆盖：`DRAM_AXI_VIP`（frozen VIP — BIST 仅外部 wrap，不修改内部）
- 算法：March C-（默认）；可选 checkerboard
- 启动：JTAG `MBIST_EN` 或 CSR `proxy_csr.MBIST_START`
- 结果：`proxy_csr.MBIST_STATUS[7:0]` (bit0: done, bit1: pass, bit[7:2]: error count)

### 3.2 LBIST（logic BIST）
- 覆盖：所有 new IP（M01、M03、M04、M05、M06、M11、M12）
- 算法：STUMPS channel
- 启动：JTAG `LBIST_EN`
- 结果：signature register `lbist_signature[31:0]`，与 golden 比对

## 4. HIPI link self-test（DFx专属）

- protocol loopback：CSR `LINK_CTRL.bit2=1` 触发；M04 TX 接 RX，data 不出 chiplet
- remote loopback：CSR `LINK_CTRL.bit3=1`；M11 RX 后直接回 TX
- error injection：M06c `err_inject_crc/ecc_single/ecc_double/arq_drop/mem_ecc`
- training state capture：`hipi_csr.TRAINING_STATUS` 实时显示 per-lane pass/fail

## 5. Debug plane 安全

- `debug_lock` CSR：量产安全模式默认锁定
- `debug_unlock_token` CSR：32-bit token，需与 NVM 中 programmed 比对（Phase 2 完整规格）
- 安全模式锁定时：JTAG `DEBUG_LOCK`、`DEBUG_UNLOCK`、`MBIST_EN`、`LBIST_EN`、error injection 全部拒绝

## 6. 测试 pads

- `test_mode` (in)：扫描 / 功能切换
- `scan_en`、`scan_in`、`scan_out` (in/out)：扫描链入口
- `bist_start`、`bist_done`、`bist_pass` (in/out)：BIST 控制
- `lbist_signature[31:0]` (out)：logic BIST signature
- 上述 pads 在 IO ring §8 中归到 W 边 / test pads 区域

## 7. 与 PD 阶段衔接

- 扫描链插入：`bba-guru-pd` 阶段通过工具链（open-source: 待定）插入扫描 FF
- ATPG：暂不在 Babel pipeline 内自动化（Phase 2+ 候选）
- MBIST/LBIST controller RTL：M06 debug_dfx_plane 内置最小化版本
