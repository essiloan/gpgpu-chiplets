---
title: "M16 JTAG TAP and Debug Gateway Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M16"
module: "M16_jtag_tap_debug_gateway"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M16_jtag_tap_debug_gateway_flow.svg"
dot_source: "src/M16_jtag_tap_debug_gateway_flow.dot"
---

# M16 JTAG TAP and Debug Gateway Flow

呈现 TAP IR/DR 流、32-bit depth-4 CDC mailbox、LOCKED deny、AXI-Lite gateway、TRST/epoch 中途事务 drain 与 FATAL。

## Architecture flowchart

![M16 JTAG TAP and Debug Gateway Flow](svg/M16_jtag_tap_debug_gateway_flow.svg)

[打开 SVG 矢量图](svg/M16_jtag_tap_debug_gateway_flow.svg) | [查看 DOT 流程图源文件](src/M16_jtag_tap_debug_gateway_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M16`。
- Scope：`M16_jtag_tap_debug_gateway`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M16_jtag_tap_debug_gateway/MAS.md`](../M16_jtag_tap_debug_gateway/MAS.md)
- [`M16_jtag_tap_debug_gateway/datapath.md`](../M16_jtag_tap_debug_gateway/datapath.md)
- [`M16_jtag_tap_debug_gateway/FSM.md`](../M16_jtag_tap_debug_gateway/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
