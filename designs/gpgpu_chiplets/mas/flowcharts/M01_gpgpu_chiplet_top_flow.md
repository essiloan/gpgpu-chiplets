---
title: "M01 gpgpu_chiplet_top Integration Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M01"
module: "M01_gpgpu_chiplet_top"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M01_gpgpu_chiplet_top_flow.svg"
dot_source: "src/M01_gpgpu_chiplet_top_flow.dot"
---

# M01 gpgpu_chiplet_top Integration Flow

区分顶层数据、控制、测试、时钟复位与 IRQ 汇聚路径；M01 只做结构连接和组合使能，不拥有内部流水状态。

## Architecture flowchart

![M01 gpgpu_chiplet_top Integration Flow](svg/M01_gpgpu_chiplet_top_flow.svg)

[打开 SVG 矢量图](svg/M01_gpgpu_chiplet_top_flow.svg) | [查看 DOT 流程图源文件](src/M01_gpgpu_chiplet_top_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M01`。
- Scope：`M01_gpgpu_chiplet_top`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M01_gpgpu_chiplet_top/MAS.md`](../M01_gpgpu_chiplet_top/MAS.md)
- [`M01_gpgpu_chiplet_top/datapath.md`](../M01_gpgpu_chiplet_top/datapath.md)
- [`M01_gpgpu_chiplet_top/FSM.md`](../M01_gpgpu_chiplet_top/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
