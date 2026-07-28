---
title: "M07 AXI-Lite Control Fabric Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M07"
module: "M07_axil_ctrl_fabric_1m2s"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M07_axil_ctrl_fabric_1m2s_flow.svg"
dot_source: "src/M07_axil_ctrl_fabric_1m2s_flow.dot"
---

# M07 AXI-Lite Control Fabric Flow

呈现 AW/W 关联、完整 prefix+window 解码、M08/M05 双从设备 register slice、256-cycle watchdog 与本地 DECERR。

## Architecture flowchart

![M07 AXI-Lite Control Fabric Flow](svg/M07_axil_ctrl_fabric_1m2s_flow.svg)

[打开 SVG 矢量图](svg/M07_axil_ctrl_fabric_1m2s_flow.svg) | [查看 DOT 流程图源文件](src/M07_axil_ctrl_fabric_1m2s_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M07`。
- Scope：`M07_axil_ctrl_fabric_1m2s`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M07_axil_ctrl_fabric_1m2s/MAS.md`](../M07_axil_ctrl_fabric_1m2s/MAS.md)
- [`M07_axil_ctrl_fabric_1m2s/datapath.md`](../M07_axil_ctrl_fabric_1m2s/datapath.md)
- [`M07_axil_ctrl_fabric_1m2s/FSM.md`](../M07_axil_ctrl_fabric_1m2s/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
