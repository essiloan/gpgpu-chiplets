---
title: "M13 HIPI Control CDC Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M13"
module: "M13_hipi_ctrl_cdc_bridge"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M13_hipi_ctrl_cdc_bridge_flow.svg"
dot_source: "src/M13_hipi_ctrl_cdc_bridge_flow.dot"
---

# M13 HIPI Control CDC Flow

呈现 clk_hipi 侧 AW/W join、120-bit request mailbox、clk_sys 执行、51-bit response mailbox和双端 epoch correlation。

## Architecture flowchart

![M13 HIPI Control CDC Flow](svg/M13_hipi_ctrl_cdc_bridge_flow.svg)

[打开 SVG 矢量图](svg/M13_hipi_ctrl_cdc_bridge_flow.svg) | [查看 DOT 流程图源文件](src/M13_hipi_ctrl_cdc_bridge_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M13`。
- Scope：`M13_hipi_ctrl_cdc_bridge`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M13_hipi_ctrl_cdc_bridge/MAS.md`](../M13_hipi_ctrl_cdc_bridge/MAS.md)
- [`M13_hipi_ctrl_cdc_bridge/datapath.md`](../M13_hipi_ctrl_cdc_bridge/datapath.md)
- [`M13_hipi_ctrl_cdc_bridge/FSM.md`](../M13_hipi_ctrl_cdc_bridge/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
