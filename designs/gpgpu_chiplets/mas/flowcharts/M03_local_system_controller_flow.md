---
title: "M03 Local System Controller Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M03"
module: "M03_local_system_controller"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M03_local_system_controller_flow.svg"
dot_source: "src/M03_local_system_controller_flow.dot"
---

# M03 Local System Controller Flow

以 system_activity 七态模型呈现启动、降级、恢复 drain watchdog 和安全违规直达 LOCKED_FAIL_STOP 的控制闭环。

## Architecture flowchart

![M03 Local System Controller Flow](svg/M03_local_system_controller_flow.svg)

[打开 SVG 矢量图](svg/M03_local_system_controller_flow.svg) | [查看 DOT 流程图源文件](src/M03_local_system_controller_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M03`。
- Scope：`M03_local_system_controller`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M03_local_system_controller/MAS.md`](../M03_local_system_controller/MAS.md)
- [`M03_local_system_controller/datapath.md`](../M03_local_system_controller/datapath.md)
- [`M03_local_system_controller/FSM.md`](../M03_local_system_controller/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
