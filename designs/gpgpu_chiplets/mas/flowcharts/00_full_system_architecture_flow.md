---
title: "GPGPU Chiplets Full-System Architecture Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "SYS"
module: "full-system"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/00_full_system_architecture_flow.svg"
dot_source: "src/00_full_system_architecture_flow.dot"
---

# GPGPU Chiplets Full-System Architecture Flow

呈现 Host/HIPI、控制面、冻结 GPGPU、双主存储 fabric、1 GiB 3D DRAM、JTAG/DFT 及四异步功能时钟域之间的完整数据与控制关系。

## Architecture flowchart

![GPGPU Chiplets Full-System Architecture Flow](svg/00_full_system_architecture_flow.svg)

[打开 SVG 矢量图](svg/00_full_system_architecture_flow.svg) | [查看 DOT 流程图源文件](src/00_full_system_architecture_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`SYS`。
- Scope：`full-system`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`mas.md`](../mas.md)
- [`module_tree.md`](../module_tree.md)
- [`datapath/top_level_datapath.md`](../datapath/top_level_datapath.md)
- [`fsm/top_level_coordination_fsm.md`](../fsm/top_level_coordination_fsm.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
