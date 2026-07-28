---
title: "M11 HIPI Endpoint Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M11"
module: "M11_hipi_endpoint"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M11_hipi_endpoint_flow.svg"
dot_source: "src/M11_hipi_endpoint_flow.dot"
---

# M11 HIPI Endpoint Flow

呈现外部 PHY/gearbox、Packet/CN、PAIF/Flit、CRC9/ARQ/replay、RX dedup、4 TC queues，以及 bulk/control 双内部出口。

## Architecture flowchart

![M11 HIPI Endpoint Flow](svg/M11_hipi_endpoint_flow.svg)

[打开 SVG 矢量图](svg/M11_hipi_endpoint_flow.svg) | [查看 DOT 流程图源文件](src/M11_hipi_endpoint_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M11`。
- Scope：`M11_hipi_endpoint`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M11_hipi_endpoint/MAS.md`](../M11_hipi_endpoint/MAS.md)
- [`M11_hipi_endpoint/datapath.md`](../M11_hipi_endpoint/datapath.md)
- [`M11_hipi_endpoint/FSM.md`](../M11_hipi_endpoint/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
