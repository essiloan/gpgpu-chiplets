---
title: Chiplet AI 推理加速系统 — 工作流 (workflow)
design_name: chiplet
parent: ./arch_doc.md
status: draft-for-arch-gate
---

# Workflow — ARCH 阶段输出与下游衔接

## 1. ARCH 阶段交付物

| 文件 | 用途 | 下游消费者 |
|------|------|-----------|
| `designs/chiplet/spec/ARCH/arch_doc.md` | 主架构规格 | MAS（modules/clock_domains/io_ring/cdc_waivers）、verif_plan_seed |
| `designs/chiplet/spec/ARCH/data_flow.md` | 端到端数据流（read/write/CSR/boot/debug） | MAS datapath、verif_plan_seed |
| `designs/chiplet/spec/ARCH/workflow.md` | 本文件 | 项目流程衔接、Babel pipeline |

## 2. ARCH → MAS 派生契约

MAS（输出 `designs/chiplet/mas/`）必须从本 ARCH 直接派生以下结构：

| MAS 字段 | 来源 |
|----------|------|
| `design_name` | `chiplet` |
| `top_module` | `chiplet_top`（含 memory_chiplet_top 作为子顶层，MAS 显式说明） |
| `modules[]` | §2.2 + §9 IP list，每个 module 含 `interface.ports/parameters`、`reuse`（frozen IP 标 `none`）、`fsm_ref`、`datapath_ref` |
| `clock_domains[]` | §6.2（core_clk 1000 / hipi_logic_clk 2000 / hipi_sb_clk 100 / host_clk 行为） |
| `io_timing.inputs/outputs` | §3 全部端口 |
| `io_ring[]` | §8.2（N/S/E/W 分配） |
| `cdc_waivers[]` | §6.3 全部跨域对（必须由 sync-fifo / 2ff-sync CBB 保护） |
| `path_exceptions[]` | boot FSM reset/release 多周期路径、HIPI training 长路径（MAS 阶段细化） |
| `area_budget_um2` | 20 mm² = 20e6 um²（PRD KPI） |
| `power_budget_mw` | 30 W = 30000 mW（PRD KPI） |

## 3. 模块复用决策

| 模块 | reuse 字段（MAS） | 来源 |
|------|------------------|------|
| `sync-fifo` / `2ff-sync`（CDC） | `wiki/cbb/fifo-buffer/sync-fifo.md` 或 `wiki/cbb/sync/2ff-sync.md` | 已有 CBB wiki |
| `clock-gate` | `wiki/cbb/clock-reset/clock-gate.md`（若存在） | 待 MAS 阶段确认 wiki |
| HIPI PL/DL/PHY | `none`（新写，参考 `wiki/protocols/HIPI_protocol_summary.md` + GB/T 46280 PDF） | 新 IP |
| bridge / proxy / control / debug | `none`（新写） | 新 IP |
| GPGPU / DRAM VIP | `none`（frozen，黑盒集成；MAS `modules[]` 仍列出但 reuse 字段填 `"frozen-rtl"`） | frozen |

## 4. 与 PRD 附录章节的交叉引用

| ARCH 章节 | 附录章节（`initial-overall-architecture.md`） |
|-----------|-----------------------------------------------|
| §2 子系统 | §5.1 基线架构 |
| §3.3 bridge | §5.3 / §5.11 |
| §3.4 HIPI endpoint | §3.2 / §5.4 / §5.12 |
| §3.5 memory_proxy_model | §5.5 / §5.13 |
| §4 三平面 | §5.7 |
| §5 地址映射 | §5.6 |
| §6 复位/时钟 | §5.14 |
| §8 IO ring / 封装 | §5.4 |
| §9 IP list | §7 |
| §10 KPI | §5.9 |
| §11 ARCH 验收 | §9 / §10 |

## 5. 已识别风险（在 MAS risk register 中跟踪）

| ID | 风险 | 缓解 |
|----|------|------|
| R-01 | `memory_d2d_bridge` 是新 IP 中最复杂、风险最高（source/ID table、width adapter、ordering、outstanding、timeout 全集中） | MAS 阶段单独 datapath + FSM；L0 单元级验证优先 |
| R-02 | HIPI PL/DL/PHY 行为模型在 Phase 1 必须足以暴露 bridge 端 bug，但又不能成为本身 bug 源 | 引入 HIPI Packet/Flit checker（附录 §9.5），优先做 protocol loopback |
| R-04 | data plane gating 在 LINK_STATE != READY 时窗口若 > 16 cyc 可能漏发请求 | 架构断言 + L4 系统级 reset/link-down 注入测试 |
| ~~R-05~~ | ~~frozen GPGPU `io_out_a_0_bits_*` 没有 dedicated error response 字段~~ | `R-05` retired in Iter3 — see mas.md §5.7 bridge_error_policy（host-visible `BRIDGE_ERROR_STATUS` sticky CSR + poison D beat + `irq_bridge_error`/`irq_security_fault`，取代 D-like opcode 映射） |

## 6. ARCH 阶段开放问题（移交 MAS / 用户 gate）

见 `arch_doc.md` §13（Q1..Q4）。如用户在 ARCH gate 接受默认假设，MAS 将按以下处理：
- Q1 on-die PLL：MAS clock_plan 含 PLL 模块占位。
- Q2 48-bit global：MAS `io_timing` 全局地址位宽 = 48。
- Q3 NPU 占位：MAS `modules[]` 列 `compute_tile_contract` 但 reuse = "future"。
- Q4 AXI4-Lite host CSR fabric：MAS 显式拆分两条 fabric（data plane AXI5 / control plane AXI4-Lite）。

## 7. 下游 guru 衔接

- RTL guru (`bba-guru-rtl`) 将依据 MAS 编写 `memory_d2d_bridge` / `hipi_endpoint_*` / `memory_proxy_model` / `control_plane_master` / `debug_dfx_plane` / `chiplet_top` / `memory_chiplet_top` RTL，并按 frozen IP 黑盒实例化 `GPU` 与 `DRAM_AXI_VIP`。
- Verification guru 依据 MAS + ARCH data_flow 构建 L0..L4 验证（附录 §9.5）。
- Synthesis guru 依据 MAS `clock_domains` + `path_exceptions` 生成 SDC（policy SDC_OWNERSHIP）。
