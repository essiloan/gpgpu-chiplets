---
title: "M10 AXI Memory Fabric Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M10"
module: "M10_axi_mem_fabric_2m1s"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M10_axi_mem_fabric_2m1s_flow.svg"
dot_source: "src/M10_axi_mem_fabric_2m1s_flow.dot"
---

# M10 AXI Memory Fabric Flow

呈现 M09/M12 双主输入、Q_HIGH=4 forced-grant、AW-before-W gate、24-slot scoreboard、真实/合成终结与错误隔离。

## Architecture flowchart

![M10 AXI Memory Fabric Flow](svg/M10_axi_mem_fabric_2m1s_flow.svg)

[打开 SVG 矢量图](svg/M10_axi_mem_fabric_2m1s_flow.svg) | [查看 DOT 流程图源文件](src/M10_axi_mem_fabric_2m1s_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M10`。
- Scope：`M10_axi_mem_fabric_2m1s`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M10_axi_mem_fabric_2m1s/MAS.md`](../M10_axi_mem_fabric_2m1s/MAS.md)
- [`M10_axi_mem_fabric_2m1s/datapath.md`](../M10_axi_mem_fabric_2m1s/datapath.md)
- [`M10_axi_mem_fabric_2m1s/FSM.md`](../M10_axi_mem_fabric_2m1s/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
