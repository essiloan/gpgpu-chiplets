---
title: "RTL-C-0027 Architecture Defect Audit Bundle"
type: index
status: reviewed
rtl_candidate_id: "RTL-C-0027"
rtl_candidate_digest: "d-f83a3cec669e693a9784e74f"
architecture_authority: false
document_role: "candidate-scoped implementation evidence"
updated: 2026-07-23
---

# RTL-C-0027 Architecture Defect Audit Bundle

## Read First

1. [GPGPU Chiplets architecture authority](../../../../idea/gpgpu-chiplets.md)
2. [RTL-C-0027 manifest](../../../candidates/RTL-C-0027/manifest.json)
3. [Architecture defect audit](architecture-defect-audit.md)
4. [RTL static report](../../rtl_static_report.json)
5. [Current ready-for-verification handoff](../../../../.handoff/ready-for-verification.md)

## Authority Boundary

本目录是只读审计归档，不改变 `RTL-C-0027`、`ARCH-R-0004`、MAS、`rtl_flow_state.json` 或 `verification_flow_state.json`。审计 finding 只能由后继 candidate 的 sealed diff 与 candidate-bound verification evidence 关闭。

## Archived Independent Lint Evidence

| 文件 | SHA-256 | 说明 |
|---|---|---|
| `evidence/verilator-full304.stdout.log` | `28105142b5633a4c5177c9da6d49b6a8e921361125740c0d58cd2830dc2bc1a9` | Verilator 5.050 summary；317 modules |
| `evidence/verilator-full304.stderr.log` | `891d08686164935e36d5a53faea982a8d0eb9eb4bd82fc26a5866f0dc70be9e6` | 3,881 warnings，0 errors |
| `evidence/verilator-full304.time` | `9bc00a3b74bd46921b687224873e5cd354aa60478db6a3939f201032ad1babe5` | `real 69.51` |
| `evidence/lint-full304.f` | `1d9be7e5490a21684f5dfcea6c2592371158d92f352ba9770c5a175d483dc747` | sealed C27 304-file candidate-local input |

这些文件固定本次独立复核的 provenance，但不是 RTL flow 产生的 immutable candidate artifact，不能用于关闭 `RTLDEF-VER-004`。
