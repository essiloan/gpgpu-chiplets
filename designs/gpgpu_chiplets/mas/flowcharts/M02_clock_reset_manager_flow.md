---
title: "M02 Clock and Reset Management Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M02"
module: "M02_clock_reset_manager"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M02_clock_reset_manager_flow.svg"
dot_source: "src/M02_clock_reset_manager_flow.dot"
---

# M02 Clock and Reset Management Flow

呈现 PLL lock deadline、四域固定释放顺序、reset drain、epoch 一次递增与独立 ref-domain clock-loss 故障出口。

## Architecture flowchart

![M02 Clock and Reset Management Flow](svg/M02_clock_reset_manager_flow.svg)

[打开 SVG 矢量图](svg/M02_clock_reset_manager_flow.svg) | [查看 DOT 流程图源文件](src/M02_clock_reset_manager_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M02`。
- Scope：`M02_clock_reset_manager`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M02_clock_reset_manager/MAS.md`](../M02_clock_reset_manager/MAS.md)
- [`M02_clock_reset_manager/datapath.md`](../M02_clock_reset_manager/datapath.md)
- [`M02_clock_reset_manager/FSM.md`](../M02_clock_reset_manager/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
