---
title: "M06 Control Ingress Ownership Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M06"
module: "M06_ctrl_ingress_mux"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M06_ctrl_ingress_mux_flow.svg"
dot_source: "src/M06_ctrl_ingress_mux_flow.dot"
---

# M06 Control Ingress Ownership Flow

呈现 HIPI/JTAG 双入口、64→32 唯一窄化边界、单 owner FSM、quiescent switch 和 drain timeout 的硬故障出口。

## Architecture flowchart

![M06 Control Ingress Ownership Flow](svg/M06_ctrl_ingress_mux_flow.svg)

[打开 SVG 矢量图](svg/M06_ctrl_ingress_mux_flow.svg) | [查看 DOT 流程图源文件](src/M06_ctrl_ingress_mux_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M06`。
- Scope：`M06_ctrl_ingress_mux`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M06_ctrl_ingress_mux/MAS.md`](../M06_ctrl_ingress_mux/MAS.md)
- [`M06_ctrl_ingress_mux/datapath.md`](../M06_ctrl_ingress_mux/datapath.md)
- [`M06_ctrl_ingress_mux/FSM.md`](../M06_ctrl_ingress_mux/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
