---
title: "M05 System CSR and Ownership Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M05"
module: "M05_system_csr"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M05_system_csr_flow.svg"
dot_source: "src/M05_system_csr_flow.dot"
---

# M05 System CSR and Ownership Flow

同时呈现 AXI-Lite read/write/SLVERR/DECERR、M04 授权清除、M08 launch/completion mailbox 与 HOST/DEVICE/RESULT ownership FSM。

## Architecture flowchart

![M05 System CSR and Ownership Flow](svg/M05_system_csr_flow.svg)

[打开 SVG 矢量图](svg/M05_system_csr_flow.svg) | [查看 DOT 流程图源文件](src/M05_system_csr_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M05`。
- Scope：`M05_system_csr`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M05_system_csr/MAS.md`](../M05_system_csr/MAS.md)
- [`M05_system_csr/datapath.md`](../M05_system_csr/datapath.md)
- [`M05_system_csr/FSM.md`](../M05_system_csr/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
