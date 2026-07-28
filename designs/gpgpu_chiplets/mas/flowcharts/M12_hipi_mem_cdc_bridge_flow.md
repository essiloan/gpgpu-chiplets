---
title: "M12 HIPI-to-Memory CDC Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M12"
module: "M12_hipi_mem_cdc_bridge"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M12_hipi_mem_cdc_bridge_flow.svg"
dot_source: "src/M12_hipi_mem_cdc_bridge_flow.dot"
---

# M12 HIPI-to-Memory CDC Flow

呈现 AW/B/AR depth 16、W/R depth 128 的五通道异步 FIFO、burst owner 保持、epoch 检查与有界 drain。

## Architecture flowchart

![M12 HIPI-to-Memory CDC Flow](svg/M12_hipi_mem_cdc_bridge_flow.svg)

[打开 SVG 矢量图](svg/M12_hipi_mem_cdc_bridge_flow.svg) | [查看 DOT 流程图源文件](src/M12_hipi_mem_cdc_bridge_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M12`。
- Scope：`M12_hipi_mem_cdc_bridge`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M12_hipi_mem_cdc_bridge/MAS.md`](../M12_hipi_mem_cdc_bridge/MAS.md)
- [`M12_hipi_mem_cdc_bridge/datapath.md`](../M12_hipi_mem_cdc_bridge/datapath.md)
- [`M12_hipi_mem_cdc_bridge/FSM.md`](../M12_hipi_mem_cdc_bridge/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
