---
title: "M04 Security Policy Agent Flow"
type: microarchitecture-flowchart
status: generated-validated
diagram_id: "M04"
module: "M04_security_policy_agent"
created: 2026-07-13
updated: 2026-07-13
svg: "svg/M04_security_policy_agent_flow.svg"
dot_source: "src/M04_security_policy_agent_flow.dot"
---

# M04 Security Policy Agent Flow

呈现 strap/fuse 采样、非法 2'b11 强制映射 LOCKED、单向生命周期、firewall decision 与 first-fault clear 授权。

## Architecture flowchart

![M04 Security Policy Agent Flow](svg/M04_security_policy_agent_flow.svg)

[打开 SVG 矢量图](svg/M04_security_policy_agent_flow.svg) | [查看 DOT 流程图源文件](src/M04_security_policy_agent_flow.dot) | [返回图谱索引](README.md)

## Diagram scope

- Diagram ID：`M04`。
- Scope：`M04_security_policy_agent`。
- 图中蓝色路径表示主数据流，绿色表示控制，紫色虚线表示 CDC，橙色表示测试，红色虚线表示故障或 terminal path，青色表示返回数据/状态。
- 本图是现有 MAS/datapath/FSM 的只读可视化，不改变接口、参数、状态机、冻结权限或设计结论。

## Source authority

- [`M04_security_policy_agent/MAS.md`](../M04_security_policy_agent/MAS.md)
- [`M04_security_policy_agent/datapath.md`](../M04_security_policy_agent/datapath.md)
- [`M04_security_policy_agent/FSM.md`](../M04_security_policy_agent/FSM.md)

若本图与上述文件不一致，以上述已有规格文件为准；只修改对应 DOT 源并重新渲染 SVG，严禁由图反向覆盖既有规格。
