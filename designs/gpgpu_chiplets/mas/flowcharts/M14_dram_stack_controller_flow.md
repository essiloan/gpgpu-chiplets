---
title: "M14 DRAM Stack Controller Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M14"
module: "M14_dram_stack_controller"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M14_dram_stack_controller_flow.svg"
dot_source: "src/M14_dram_stack_controller_flow.dot"
---

# M14 DRAM Stack Controller Flow

呈现 24R/8W 调度、地址规范检查、64-bank open-row、8×128-bit SECDED、TSV 命令、8-entry write completion 和 thermal/BIST 控制。

## Architecture flowchart

![M14 DRAM Stack Controller Flow](svg/M14_dram_stack_controller_flow.svg)

[打开 SVG 矢量图](svg/M14_dram_stack_controller_flow.svg) | [查看 DOT 流程图源文件](src/M14_dram_stack_controller_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M14`。
- Scope：`M14_dram_stack_controller`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M14_dram_stack_controller/MAS.md`](../M14_dram_stack_controller/MAS.md)
- [`M14_dram_stack_controller/datapath.md`](../M14_dram_stack_controller/datapath.md)
- [`M14_dram_stack_controller/FSM.md`](../M14_dram_stack_controller/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
