---
title: "M09 GPGPU-to-Memory CDC Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M09"
module: "M09_gpgpu_mem_cdc_bridge"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M09_gpgpu_mem_cdc_bridge_flow.svg"
dot_source: "src/M09_gpgpu_mem_cdc_bridge_flow.dot"
---

# M09 GPGPU-to-Memory CDC Flow

呈现 AW/W/AR 正向与 B/R 反向五通道 CDC、25-bit sideband/epoch 检查、1088-cycle drain 和 EPOCH_FATAL。

## Architecture flowchart

![M09 GPGPU-to-Memory CDC Flow](svg/M09_gpgpu_mem_cdc_bridge_flow.svg)

[打开 SVG 矢量图](svg/M09_gpgpu_mem_cdc_bridge_flow.svg) | [查看 DOT 流程图源文件](src/M09_gpgpu_mem_cdc_bridge_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M09`。
- Scope：`M09_gpgpu_mem_cdc_bridge`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M09_gpgpu_mem_cdc_bridge/MAS.md`](../M09_gpgpu_mem_cdc_bridge/MAS.md)
- [`M09_gpgpu_mem_cdc_bridge/datapath.md`](../M09_gpgpu_mem_cdc_bridge/datapath.md)
- [`M09_gpgpu_mem_cdc_bridge/FSM.md`](../M09_gpgpu_mem_cdc_bridge/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
