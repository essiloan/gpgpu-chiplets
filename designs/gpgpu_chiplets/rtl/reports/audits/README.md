---
title: "GPGPU Chiplets Candidate-Scoped RTL Architecture Audits"
type: index
status: reviewed
architecture_authority: false
document_role: "implementation-evidence index"
updated: 2026-07-23
---

# Candidate-Scoped RTL Architecture Audits

本目录保存按 immutable RTL candidate 分区的人类可读架构/RTL审计证据。它不属于 `idea/*.md` 强制架构输入链，不修改 ARCH/MAS/RTL flow state，也不能替代 machine reports、sealed source、formal、coverage、CDC/RDC、synthesis 或 physical signoff。

| Candidate | 审计入口 | 状态 | 权威边界 |
|---|---|---|---|
| `RTL-C-0027` | [架构缺陷审计](RTL-C-0027/architecture-defect-audit.md) | reviewed；159 historical / 157 active | evidence-only；以 C27 manifest/source 和 machine reports 为准 |

Claude Code 必须先读取 [`idea/gpgpu-chiplets.md`](../../../idea/gpgpu-chiplets.md) 建立架构权威，再把本目录作为 candidate-specific implementation evidence 使用。
