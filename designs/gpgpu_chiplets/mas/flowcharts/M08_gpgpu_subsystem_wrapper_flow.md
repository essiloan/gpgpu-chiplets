---
title: "M08 GPGPU Subsystem Wrapper Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M08"
module: "M08_gpgpu_subsystem_wrapper"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M08_gpgpu_subsystem_wrapper_flow.svg"
dot_source: "src/M08_gpgpu_subsystem_wrapper_flow.dot"
---

# M08 GPGPU Subsystem Wrapper Flow

呈现 19-field atomic snapshot、duplicate-doorbell exactly-once FSM、冻结 GPU、16-entry source scoreboard、memory adapter 与 completion CDC。

## Architecture flowchart

![M08 GPGPU Subsystem Wrapper Flow](svg/M08_gpgpu_subsystem_wrapper_flow.svg)

[打开 SVG 矢量图](svg/M08_gpgpu_subsystem_wrapper_flow.svg) | [查看 DOT 流程图源文件](src/M08_gpgpu_subsystem_wrapper_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M08`。
- Scope：`M08_gpgpu_subsystem_wrapper`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M08_gpgpu_subsystem_wrapper/MAS.md`](../M08_gpgpu_subsystem_wrapper/MAS.md)
- [`M08_gpgpu_subsystem_wrapper/datapath.md`](../M08_gpgpu_subsystem_wrapper/datapath.md)
- [`M08_gpgpu_subsystem_wrapper/FSM.md`](../M08_gpgpu_subsystem_wrapper/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
