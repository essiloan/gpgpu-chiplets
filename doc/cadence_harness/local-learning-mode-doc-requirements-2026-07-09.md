---
title: "GPGPU Chiplet Local Learning Mode Document Requirements"
type: agent-knowledge-note
status: reviewed
scope: "Babel/cadence_harness gpgpu_chiplets local learning expansion"
source_links:
  - "local:/home/s8/Babel/.claude/CLAUDE.md"
  - "local:/home/s8/Babel/.claude/references/local_learning_mode_architecture.md"
  - "local:/home/s8/Babel/.claude/references/knowledge_taxonomy.md"
  - "local:/home/s8/Babel/designs/gpgpu_chiplets/idea/gpgpu-chiplets.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [idea, architecture, mas, rtl, verification, synthesis, physical-design, signoff]
topic_tags: [area/chiplet, area/digital-ic-design, concept/agent-workflow, status/design-relevant]
confidence: high
---

# GPGPU Chiplet Local Learning Mode Document Requirements

## 1. 结论

当前 `cadence_harness` 的本地检索学习模式已经具备 policy、taxonomy、source registry、front matter validation、catalog build 和 keyword search。缺口不在检索脚本，而在 `wiki/**` 主题资料覆盖不足。`gpgpu_chiplets` 入口文档要求 harness 在生成 PRD、ARCH、MAS 和 RTL 任务之前严格保持以下边界：

- 单 GPGPU subsystem，冻结复用 `designs/gpgpu_chiplets/rtl/gpgpu`。
- HIPI-only D2D，不引入 UCIe、CXL、BoW、AIB、CHI C2C 或 PCIe host attach。
- 外部 host，software-managed non-coherent accelerator memory。
- 3D stacked DRAM 目标约 512 MiB，Phase A 只能把 `DRAM_AXI_VIP` 当功能模型。
- 允许改动范围仅限 wrapper、adapter、top-level connectivity、address/bank decoder、CSR/debug shell、reset/clock shell、security/DFx shell 和 verification harness。

因此新增文档应补足 system wrapper、AXI、non-coherent DMA、register single source、DRAM/TSV contract、boot/security/RAS/DFT、verification、clock/reset/CDC 和 physical signoff，而不是重复 HIPI 协议或 Ventus GPGPU 资料。

## 2. 新文档清单与上传目标

| 本地文档 | 远端目标 | 类型 | 主要用途 |
|---|---|---|---|
| `wiki/protocols/bus/axi4-interconnect-contract-for-gpgpu-chiplet.md` | `wiki/protocols/bus/` | protocol-note | AXI4/AXI4-Lite crossbar、ID、burst、response、QoS 与 2M x 3S 约束。 |
| `wiki/interfaces/chiplet-boundary/gpgpu-wrapper-tl-to-axi-adapter-contract.md` | `wiki/interfaces/chiplet-boundary/` | interface-note | raw `GPU` TL-like A/D 端口到 AXI4 master 的 wrapper 合同。 |
| `wiki/design-patterns/dma/non-coherent-dma-memory-contract.md` | `wiki/design-patterns/dma/` | design-pattern | host/device/DMA 地址、cache maintenance、fence、default-deny aperture。 |
| `wiki/interfaces/register-map/systemrdl-register-single-source-contract.md` | `wiki/interfaces/register-map/` | interface-note | SystemRDL 或等价 register spec 单一事实源。 |
| `wiki/protocols/memory/dram-stack-tsv-and-phase-a-vip-contract.md` | `wiki/protocols/memory/` | protocol-note | 3D DRAM TSV product contract 与 Phase A DRAM_AXI_VIP 区分。 |
| `wiki/design-patterns/chiplet/chiplet-boot-lifecycle-security-contract.md` | `wiki/design-patterns/chiplet/` | design-pattern | local controller、lifecycle、debug auth、secure boot stub。 |
| `wiki/design-patterns/chiplet/ras-debug-and-fault-containment-contract.md` | `wiki/design-patterns/chiplet/` | design-pattern | RAS、fault queue、poison、first-fault log、debug observability。 |
| `wiki/physical-design/signoff-checklists/multidie-dft-ieee1838-test-access.md` | `wiki/physical-design/signoff-checklists/` | pd-pattern | IEEE 1838-like die wrapper/test access planning。 |
| `wiki/verification/testbench-patterns/verification-plan-directed-assertion-scoreboard.md` | `wiki/verification/testbench-patterns/` | verification-pattern | Phase A directed tests、assertions、scoreboard、coverage floor。 |
| `wiki/interfaces/clock-reset-domain/clock-reset-cdc-wrapper-rules.md` | `wiki/interfaces/clock-reset-domain/` | interface-note | reset release、single-clock Phase A、CDC escalation rules。 |
| `wiki/physical-design/signoff-checklists/physical-flow-asap7-cadence-signoff-checklist.md` | `wiki/physical-design/signoff-checklists/` | pd-pattern | ASAP7/Cadence no-tapeout synthesis/P&R/report checklist。 |
| `wiki/source-digests/official/gpgpu-chiplet-authoritative-source-map-2026-07-09.md` | `wiki/source-digests/official/` | source-digest | 本轮外部权威资料索引和适用边界。 |

此外保留：

- `doc/cadence_harness/local-learning-mode-doc-requirements-2026-07-09.md`：人类可读规划说明。
- `.claude/run_artifacts/retrieval_logs/2026-07-09-gpgpu-chiplet-knowledge.md`：本轮检索 trail。

## 3. 资料质量策略

优先级：

1. 远端本地事实：`gpgpu-chiplets.md`、`rtl/gpgpu/filelist.f`、`rtl/dram/DRAM_AXI_VIP.sv`、harness `.claude/references`。
2. 官方标准或组织资料：Arm AMBA AXI、Accellera SystemRDL/UVM、IEEE 1838、JEDEC HBM。
3. 公司官方资料：Cadence 3D-IC/Innovus/Genus/Xcelium/JasperGold、TSMC 3DFabric/CoWoS。
4. 高质量开源工程资料：OpenTitan/lowRISC、Linux kernel DMA API、Verilator、Chipyard/TileLink。
5. 社区文章只作为解释性背景，不作为 signoff 或工具行为依据。

所有新增 wiki 条目均应标记为 `internal-derived`，因为它们是针对 Babel/gpgpu_chiplets 的工程综合，不是原始标准全文。

## 4. 对 harness 的设计含义

新增文档应服务 `bb-search-knowledge`，并能被 `bba-architect`、RTL、verification、synthesis 和 PD agent 读取。条目写法需遵守：

- 先给项目约束，再给来源证据，再给可执行合同。
- 每条建议都要说明是否属于 Phase A、Phase B 或 deferred。
- 严格区分 source fact、project inference 和 implementation rule。
- 不把外部资料引入核心 flow 的实时依赖；外部检索结果必须固化为本地 Markdown 后再被 harness 使用。

## 5. 上传后校验

上传完成后应运行：

```bash
cd ~/Babel
source .claude/scripts/cadence_env.sh
$BB_CAD_PYTHON .claude/scripts/knowledge/normalize_wiki_frontmatter.py --root . --apply
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_wiki_frontmatter.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/validate_source_registry.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/build_knowledge_catalog.py --root .
$BB_CAD_PYTHON .claude/scripts/knowledge/search_knowledge.py --root . --query "gpgpu wrapper axi non-coherent dram phase a"
```
