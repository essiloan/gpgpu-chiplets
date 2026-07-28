---
title: "M17 Scan, OCC and MBIST Controller Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M17"
module: "M17_dft_scan_mbist_controller"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M17_dft_scan_mbist_controller_flow.svg"
dot_source: "src/M17_dft_scan_mbist_controller_flow.dot"
---

# M17 Scan, OCC and MBIST Controller Flow

明确区分 scan-abort 的正常 ABORT_EXIT 与 MBIST mismatch 的 MBIST_FAIL_FATAL，并呈现 OCC capture 和 first-fault 地址保留。

## Architecture flowchart

![M17 Scan, OCC and MBIST Controller Flow](svg/M17_dft_scan_mbist_controller_flow.svg)

[打开 SVG 矢量图](svg/M17_dft_scan_mbist_controller_flow.svg) | [查看 DOT 流程图源文件](src/M17_dft_scan_mbist_controller_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M17`。
- Scope：`M17_dft_scan_mbist_controller`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M17_dft_scan_mbist_controller/MAS.md`](../M17_dft_scan_mbist_controller/MAS.md)
- [`M17_dft_scan_mbist_controller/datapath.md`](../M17_dft_scan_mbist_controller/datapath.md)
- [`M17_dft_scan_mbist_controller/FSM.md`](../M17_dft_scan_mbist_controller/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
