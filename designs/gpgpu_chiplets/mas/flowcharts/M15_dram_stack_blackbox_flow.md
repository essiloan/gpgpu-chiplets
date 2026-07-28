---
title: "M15 MEM1G_4H DRAM Blackbox Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M15"
module: "M15_dram_stack_blackbox"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M15_dram_stack_blackbox_flow.svg"
dot_source: "src/M15_dram_stack_blackbox_flow.dot"
---

# M15 MEM1G_4H DRAM Blackbox Flow

呈现 per-bank behavioral FSM、四层并行存储、读返回、写 durability completion、refresh collision/illegal command 与 BIST 模型。

## Architecture flowchart

![M15 MEM1G_4H DRAM Blackbox Flow](svg/M15_dram_stack_blackbox_flow.svg)

[打开 SVG 矢量图](svg/M15_dram_stack_blackbox_flow.svg) | [查看 DOT 流程图源文件](src/M15_dram_stack_blackbox_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M15`。
- Scope：`M15_dram_stack_blackbox`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M15_dram_stack_blackbox/MAS.md`](../M15_dram_stack_blackbox/MAS.md)
- [`M15_dram_stack_blackbox/datapath.md`](../M15_dram_stack_blackbox/datapath.md)
- [`M15_dram_stack_blackbox/FSM.md`](../M15_dram_stack_blackbox/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
